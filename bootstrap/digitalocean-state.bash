#!/usr/bin/env bash
#
# Creates and manages the private DigitalOcean Spaces bucket used as the Terraform
# remote state backend for digitalocean/autobutler/ (and optionally migrates the
# existing state blob from Azure's stautobutlertfstate container).
#
# Uses curl --aws-sigv4 so no awscli installation is required. Credentials are passed
# through a 0600 curl config file inside a temporary directory deleted on exit, so
# SPACES_SECRET_ACCESS_KEY never appears in process arguments or terminal output.
#
# Safe to re-run: create is idempotent, migrate refuses to overwrite an existing Spaces
# state object unless --force is passed, and doctor is strictly read-only.

set -euo pipefail

BUCKET="autobutler-tfstate"
REGION="nyc3"
STATE_KEY="digitalocean/autobutler.tfstate"
AZURE_ACCOUNT="stautobutlertfstate"
AZURE_CONTAINER="tfstate"
FORCE="false"

usage() {
	cat <<USAGE
Manage the private DigitalOcean Spaces bucket for DigitalOcean Terraform state.

Usage:
  ${0##*/} create [options]    Create the private Space, enable versioning, and probe locking
  ${0##*/} migrate [options]   Copy the state blob from Azure into the Space and verify SHA-256
  ${0##*/} doctor [options]    Read-only check of bucket ACL, versioning, and state object
  ${0##*/} -h | --help         Show this help

Options:
  --bucket <name>              DigitalOcean Spaces bucket      (default: ${BUCKET})
  --region <slug>              DigitalOcean Spaces region      (default: ${REGION})
  --state-key <path>           State object key in bucket/blob (default: ${STATE_KEY})
  --azure-account <name>       Source Azure storage account    (default: ${AZURE_ACCOUNT})
  --azure-container <name>     Source Azure blob container     (default: ${AZURE_CONTAINER})
  --force                      Allow migrate to overwrite an existing Spaces state object

Prerequisites:
  SPACES_ACCESS_KEY_ID         Full Access DigitalOcean Spaces access key
  SPACES_SECRET_ACCESS_KEY     Matching DigitalOcean Spaces secret key
  curl (with --aws-sigv4), openssl, jq
  az login                     (migrate only, to read the source Azure state blob)
USAGE
}

die() {
	echo "Error: $1" >&2
	shift
	for line in "$@"; do
		echo "  $line" >&2
	done
	exit 1
}

require_cmd() {
	command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"
}

trim_ws() {
	local s="$1"
	s="${s//$'\r'/}"
	s="${s//$'\n'/}"
	s="${s#"${s%%[![:space:]]*}"}"
	s="${s%"${s##*[![:space:]]}"}"
	printf '%s' "$s"
}

curl_escape() {
	local s="$1"
	s="${s//\\/\\\\}"
	s="${s//\"/\\\"}"
	printf '%s' "$s"
}

sha256_file() {
	local file="$1"
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$file" | awk '{print $1}'
	elif command -v shasum >/dev/null 2>&1; then
		shasum -a 256 "$file" | awk '{print $1}'
	else
		openssl dgst -sha256 "$file" | awk '{print $NF}'
	fi
}

print_state_summary() {
	local label="$1"
	local file="$2"
	local serial lineage count
	serial="$(jq -r '.serial' "$file")"
	lineage="$(jq -r '.lineage' "$file")"
	count="$(jq -r '.resources | length' "$file")"
	echo "${label}: serial=${serial} lineage=${lineage} resources=${count}"
}

validate_state_json() {
	local label="$1"
	local file="$2"
	jq -e '(.serial | type == "number") and (.lineage | type == "string" and length > 0) and (.resources | type == "array")' \
		"$file" >/dev/null 2>&1 || die "${label} is not a valid Terraform state JSON document"
}

tmp_dir=""
cleanup() {
	if [[ -n "${tmp_dir}" && -d "${tmp_dir}" ]]; then
		rm -rf "${tmp_dir}"
	fi
}
trap cleanup EXIT

init_auth() {
	require_cmd curl
	require_cmd openssl
	require_cmd jq

	if ! curl --help all 2>/dev/null | grep -q -- '--aws-sigv4'; then
		die "curl does not support --aws-sigv4; upgrade curl before running this script"
	fi

	local key="${SPACES_ACCESS_KEY_ID:-}"
	local secret="${SPACES_SECRET_ACCESS_KEY:-}"
	[[ -n "$key" && -n "$secret" ]] || die \
		"export SPACES_ACCESS_KEY_ID and SPACES_SECRET_ACCESS_KEY first" \
		"use a Full Access Spaces key so bucket creation, versioning, and state access succeed"

	local trimmed_key trimmed_secret
	trimmed_key="$(trim_ws "$key")"
	if [[ "$trimmed_key" != "$key" ]]; then
		echo "Warning: stripped whitespace/newlines from SPACES_ACCESS_KEY_ID." >&2
		key="$trimmed_key"
	fi

	trimmed_secret="$(trim_ws "$secret")"
	if [[ "$trimmed_secret" != "$secret" ]]; then
		echo "Warning: stripped whitespace/newlines from SPACES_SECRET_ACCESS_KEY." >&2
		secret="$trimmed_secret"
	fi

	if [[ "$key" == dop_v1_* ]]; then
		die "SPACES_ACCESS_KEY_ID looks like a DigitalOcean API token (dop_v1_*), not a Spaces Access Key"
	fi

	umask 077
	tmp_dir="$(mktemp -d)"
	chmod 700 "$tmp_dir"

	CURL_CFG="${tmp_dir}/curl.cfg"
	printf 'user = "%s:%s"\n' "$(curl_escape "$key")" "$(curl_escape "$secret")" >"$CURL_CFG"
	chmod 600 "$CURL_CFG"

	SPACES_URL="https://${BUCKET}.${REGION}.digitaloceanspaces.com"
}

s3_request() {
	local method="$1"
	local path="$2"
	local out_file="$3"
	shift 3

	curl -sS -o "$out_file" -w '%{http_code}' \
		-K "$CURL_CFG" \
		--aws-sigv4 "aws:amz:${REGION}:s3" \
		-X "$method" \
		"$@" \
		"${SPACES_URL}${path}"
}

check_private_acl() {
	local acl_file="${tmp_dir}/acl.xml"
	local code
	code="$(s3_request GET "/?acl" "$acl_file")"
	if [[ "$code" != "200" ]]; then
		echo "Error: failed to read bucket ACL (HTTP ${code}):" >&2
		cat "$acl_file" >&2
		echo >&2
		return 1
	fi
	if grep -qE 'AllUsers|AuthenticatedUsers' "$acl_file"; then
		die "bucket ${BUCKET} is NOT private (found AllUsers or AuthenticatedUsers in ACL)"
	fi
	echo "OK: bucket ${BUCKET} ACL is private"
}

check_versioning() {
	local ver_file="${tmp_dir}/versioning.xml"
	local code
	code="$(s3_request GET "/?versioning" "$ver_file")"
	if [[ "$code" != "200" ]]; then
		echo "Error: failed to read bucket versioning (HTTP ${code}):" >&2
		cat "$ver_file" >&2
		echo >&2
		return 1
	fi
	if ! grep -q '<Status>Enabled</Status>' "$ver_file"; then
		echo "Error: bucket ${BUCKET} versioning is not Enabled" >&2
		return 1
	fi
	echo "OK: bucket ${BUCKET} versioning is Enabled"
}

cmd_create() {
	init_auth

	echo "Creating private Space ${BUCKET} in ${REGION}..."
	local resp="${tmp_dir}/create.xml"
	local code
	code="$(s3_request PUT "/" "$resp" -H "x-amz-acl: private" --data-binary "")"
	case "$code" in
	200)
		echo "OK: created private bucket ${BUCKET}"
		;;
	409)
		if grep -q 'BucketAlreadyOwnedByYou' "$resp"; then
			echo "OK: bucket ${BUCKET} already exists and is owned by you"
		elif grep -q 'BucketAlreadyExists' "$resp"; then
			die "bucket name ${BUCKET} is already taken by another account; pass --bucket <name>"
		else
			echo "Error: bucket creation returned HTTP 409:" >&2
			cat "$resp" >&2
			echo >&2
			exit 1
		fi
		;;
	*)
		echo "Error: bucket creation failed (HTTP ${code}):" >&2
		cat "$resp" >&2
		echo >&2
		exit 1
		;;
	esac

	echo "Enabling versioning on ${BUCKET}..."
	local ver_body='<VersioningConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Status>Enabled</Status></VersioningConfiguration>'
	local content_md5
	content_md5="$(printf '%s' "$ver_body" | openssl md5 -binary | openssl base64 | tr -d '\n')"
	local ver_resp="${tmp_dir}/set-versioning.xml"
	code="$(s3_request PUT "/?versioning" "$ver_resp" \
		-H "Content-Type: application/xml" \
		-H "Content-MD5: ${content_md5}" \
		--data-binary "$ver_body")"
	if [[ "$code" != "200" ]]; then
		echo "Error: enabling versioning failed (HTTP ${code}):" >&2
		cat "$ver_resp" >&2
		echo >&2
		exit 1
	fi

	check_private_acl
	check_versioning

	echo "Probing conditional-write lock support (If-None-Match: *)..."
	local probe_path="/_bootstrap_lock_probe"
	local probe1="${tmp_dir}/probe1.txt"
	local probe2="${tmp_dir}/probe2.txt"
	local probe_del="${tmp_dir}/probe-del.txt"
	local code1 code2 del_code
	code1="$(s3_request PUT "$probe_path" "$probe1" -H "If-None-Match: *" --data-binary "lock-probe")"
	code2="$(s3_request PUT "$probe_path" "$probe2" -H "If-None-Match: *" --data-binary "lock-probe")"
	del_code="$(s3_request DELETE "$probe_path" "$probe_del" || true)"

	if [[ "$del_code" != "204" && "$del_code" != "200" && "$del_code" != "404" ]]; then
		echo "Warning: deleting ${probe_path} returned HTTP ${del_code}; remove it manually if present." >&2
	fi

	if [[ "$code1" == "200" && "$code2" == "412" ]]; then
		echo "OK: conditional-write locking probe passed (first PUT=200, second PUT=412)"
	else
		echo "Warning: conditional-write locking probe returned first PUT=${code1}, second PUT=${code2} (expected 200 then 412)." >&2
		echo "Warning: Terraform S3 use_lockfile relies on If-None-Match conditional writes." >&2
	fi

	echo
	echo "Bootstrap complete for s3://${BUCKET} (${REGION})."
	echo "Next: ./bootstrap/digitalocean-state.bash migrate"
}

cmd_migrate() {
	init_auth
	require_cmd az

	if ! az account show >/dev/null 2>&1; then
		die "not logged in to Azure" "Run: az login"
	fi

	local azure_state="${tmp_dir}/azure.tfstate"
	echo "Downloading ${AZURE_ACCOUNT}/${AZURE_CONTAINER}/${STATE_KEY}..."
	az storage blob download \
		--account-name "$AZURE_ACCOUNT" \
		--container-name "$AZURE_CONTAINER" \
		--name "$STATE_KEY" \
		--file "$azure_state" \
		--auth-mode login \
		--no-progress \
		>/dev/null
	chmod 600 "$azure_state"

	validate_state_json "Azure state blob" "$azure_state"
	print_state_summary "Azure source" "$azure_state"

	local existing_state="${tmp_dir}/existing.tfstate"
	local code
	code="$(s3_request GET "/${STATE_KEY}" "$existing_state")"
	if [[ "$code" == "200" ]]; then
		if jq -e '(.serial | type == "number") and (.lineage | type == "string" and length > 0) and (.resources | type == "array")' \
			"$existing_state" >/dev/null 2>&1; then
			print_state_summary "Spaces target (existing)" "$existing_state"
		else
			echo "Spaces target (existing): object present (non-JSON or unrecognized state format)"
		fi
		if [[ "$FORCE" != "true" ]]; then
			die "Spaces already contains ${STATE_KEY}; refusing to overwrite" \
				"Re-run with --force only if you intend to replace the existing Spaces state object."
		fi
		echo "Overwriting existing Spaces state object because --force was passed."
	elif [[ "$code" != "404" ]]; then
		echo "Error: checking existing Spaces state returned HTTP ${code}:" >&2
		cat "$existing_state" >&2
		echo >&2
		exit 1
	fi

	echo "Uploading state to s3://${BUCKET}/${STATE_KEY} (private)..."
	local put_resp="${tmp_dir}/put.xml"
	code="$(s3_request PUT "/${STATE_KEY}" "$put_resp" \
		-H "x-amz-acl: private" \
		-H "Content-Type: application/json" \
		--data-binary "@${azure_state}")"
	if [[ "$code" != "200" ]]; then
		echo "Error: uploading state failed (HTTP ${code}):" >&2
		cat "$put_resp" >&2
		echo >&2
		exit 1
	fi

	local verify_state="${tmp_dir}/verify.tfstate"
	code="$(s3_request GET "/${STATE_KEY}" "$verify_state")"
	if [[ "$code" != "200" ]]; then
		die "failed to download uploaded state back for verification (HTTP ${code})"
	fi

	local src_sha dst_sha
	src_sha="$(sha256_file "$azure_state")"
	dst_sha="$(sha256_file "$verify_state")"
	if [[ "$src_sha" != "$dst_sha" ]]; then
		die "SHA-256 mismatch after upload" \
			"source: ${src_sha}" \
			"target: ${dst_sha}"
	fi

	echo "OK: uploaded and verified SHA-256 (${src_sha})"
	echo "OK: Azure blob ${AZURE_ACCOUNT}/${AZURE_CONTAINER}/${STATE_KEY} was left untouched as backup."
}

cmd_doctor() {
	init_auth

	check_private_acl
	check_versioning

	local state_file="${tmp_dir}/state.tfstate"
	local code
	code="$(s3_request GET "/${STATE_KEY}" "$state_file")"
	case "$code" in
	200)
		validate_state_json "Spaces state object" "$state_file"
		print_state_summary "OK: state object s3://${BUCKET}/${STATE_KEY}" "$state_file"
		;;
	404)
		echo "MISSING: state object s3://${BUCKET}/${STATE_KEY} (run 'migrate' to copy from Azure)"
		;;
	*)
		echo "Error: failed to read s3://${BUCKET}/${STATE_KEY} (HTTP ${code}):" >&2
		cat "$state_file" >&2
		echo >&2
		exit 1
		;;
	esac
}

if (($# == 0)); then
	usage
	exit 1
fi

COMMAND="$1"
shift

while (($# > 0)); do
	case "$1" in
	--bucket)
		[[ $# -ge 2 ]] || die "--bucket requires a value"
		BUCKET="$2"
		shift 2
		;;
	--region)
		[[ $# -ge 2 ]] || die "--region requires a value"
		REGION="$2"
		shift 2
		;;
	--state-key)
		[[ $# -ge 2 ]] || die "--state-key requires a value"
		STATE_KEY="$2"
		shift 2
		;;
	--azure-account)
		[[ $# -ge 2 ]] || die "--azure-account requires a value"
		AZURE_ACCOUNT="$2"
		shift 2
		;;
	--azure-container)
		[[ $# -ge 2 ]] || die "--azure-container requires a value"
		AZURE_CONTAINER="$2"
		shift 2
		;;
	--force)
		FORCE="true"
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		die "unknown option: $1" "Run '${0##*/} --help' for usage."
		;;
	esac
done

case "$COMMAND" in
create) cmd_create ;;
migrate) cmd_migrate ;;
doctor) cmd_doctor ;;
-h | --help) usage ;;
*) die "unknown command: ${COMMAND}" "Run '${0##*/} --help' for usage." ;;
esac
