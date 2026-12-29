#!/bin/bash
# Keeps the hosted Quark on the version pinned at QUARK_VERSION_URL, without failed requests.
#
# Quark runs in one of two slots, quark@8080 and quark@8081, named after their local ports.
# Caddy sends requests to whichever one answers its readiness check. An update starts the
# new version in the idle slot, waits until it is ready, records it as live, and stops the
# old slot. A version that never becomes ready is stopped and the old one keeps serving.
#
# config/live-slot is the only record of which slot is live. Every run first makes systemd
# match it, so a reboot, or a run that died halfway, repairs itself. That is why the slots
# are not enabled in systemd: this script starts them, at boot too.
#
# SQLite allows one server at a time, so there the old slot stops before the new one starts.
set -euo pipefail

# Sets MOUNT_PATH, QUARK_VERSION_URL and DB_BACKEND.
# shellcheck source=/dev/null
. "${QUARK_UPDATE_CONF:-/etc/quark-update.conf}"

readonly IMAGE="ghcr.io/autobutler-org/quark"
readonly CONFIG_DIR="${MOUNT_PATH}/config"
readonly LIVE_FILE="${CONFIG_DIR}/live-slot"
readonly FAILED_FILE="${CONFIG_DIR}/failed-version"
readonly LEGACY_VERSION_FILE="${CONFIG_DIR}/quark.version"
# Long, because the old version serves while the new one migrates the database.
readonly READY_TIMEOUT="${READY_TIMEOUT:-300}"

exec 9>"${LOCK_FILE:-/run/quark-update.lock}"
flock -n 9 || exit 0

log() { echo "[quark-update] $*"; }

# Reads QUARK_VERSION=X.Y.Z from stdin and prints X.Y.Z, or nothing.
parse_version() {
  sed -n 's/^QUARK_VERSION=\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$/\1/p' | head -n 1
}

# Replaces a file in one step, so a crash leaves the old or the new content.
write_file() {
  local tmp
  tmp="$(mktemp "$1.XXXXXX")"
  printf '%s\n' "$2" > "${tmp}"
  chmod 0644 "${tmp}"
  mv -f "${tmp}" "$1"
}

version_file() { echo "${CONFIG_DIR}/quark-$1.version"; }

# Three good answers in a row, a second apart. That also gives Caddy, which checks four
# times a second, time to see the new slot before the old one goes away.
wait_ready() {
  local passes=0 deadline=$((SECONDS + READY_TIMEOUT)) tries=0
  while [ "${SECONDS}" -lt "${deadline}" ] && [ "${tries}" -lt "${READY_TIMEOUT}" ]; do
    tries=$((tries + 1))
    if curl -fsS -m 5 "http://127.0.0.1:$1/api/v1/health/ready" >/dev/null 2>&1; then
      passes=$((passes + 1))
      [ "${passes}" -ge 3 ] && return 0
    else
      passes=0
      # It keeps crashing, so do not wait for the whole timeout.
      [ "$(systemctl show -p NRestarts --value "quark@$1.service")" -ge 3 ] && return 1
    fi
    sleep 1
  done
  return 1
}

LIVE=""
if [ -f "${LIVE_FILE}" ]; then
  LIVE="$(cat "${LIVE_FILE}")"
elif [ -f "${LEGACY_VERSION_FILE}" ] && [ -n "$(parse_version < "${LEGACY_VERSION_FILE}")" ]; then
  # A volume last used by the single quark.service: carry on from its version.
  write_file "$(version_file 8080)" "QUARK_VERSION=$(parse_version < "${LEGACY_VERSION_FILE}")"
  write_file "${LIVE_FILE}" 8080
  LIVE=8080
fi

case "${LIVE}" in
  8080) IDLE=8081 ;;
  8081 | "") IDLE=8080 ;;
  *)
    echo "[quark-update] ERROR: ${LIVE_FILE} must hold 8080 or 8081, not '${LIVE}'" >&2
    exit 1
    ;;
esac

CURRENT_VERSION=""
if [ -n "${LIVE}" ]; then
  systemctl stop "quark@${IDLE}.service"
  systemctl start "quark@${LIVE}.service"
  CURRENT_VERSION="$(parse_version < "$(version_file "${LIVE}")")"
fi

RAW="$(curl -fsSL --retry 3 --retry-delay 2 --max-time 15 -H "Cache-Control: no-cache" "${QUARK_VERSION_URL}")"
TARGET_VERSION="$(printf '%s\n' "${RAW}" | parse_version)"
if [ -z "${TARGET_VERSION}" ]; then
  echo "[quark-update] ERROR: could not parse semver QUARK_VERSION from ${QUARK_VERSION_URL}" >&2
  exit 1
fi
[ "${CURRENT_VERSION}" = "${TARGET_VERSION}" ] && exit 0

# A version that failed is left alone for an hour, instead of being started every minute.
if [ -n "${LIVE}" ] && [ -n "$(find "${FAILED_FILE}" -mmin -60 2>/dev/null)" ] &&
  [ "$(cat "${FAILED_FILE}")" = "${TARGET_VERSION}" ]; then
  exit 0
fi

TARGET_IMAGE="${IMAGE}:${TARGET_VERSION}"
log "Pulling ${TARGET_IMAGE} (current: ${CURRENT_VERSION:-none})..."
docker pull -q "${TARGET_IMAGE}"

QUARK_UID="$(docker run --rm --entrypoint id "${TARGET_IMAGE}" -u)"
QUARK_GID="$(docker run --rm --entrypoint id "${TARGET_IMAGE}" -g)"
mkdir -p "${MOUNT_PATH}/quark"
chmod 0750 "${MOUNT_PATH}/quark"
if [ -z "$(find "${MOUNT_PATH}/quark" -maxdepth 0 -uid "${QUARK_UID}" -gid "${QUARK_GID}")" ]; then
  chown -R "${QUARK_UID}:${QUARK_GID}" "${MOUNT_PATH}/quark"
fi

write_file "$(version_file "${IDLE}")" "QUARK_VERSION=${TARGET_VERSION}"
if [ "${DB_BACKEND}" != "postgres" ] && [ -n "${LIVE}" ]; then
  systemctl stop "quark@${LIVE}.service"
fi
log "Starting Quark ${TARGET_VERSION} on port ${IDLE}..."
systemctl start "quark@${IDLE}.service"

if ! wait_ready "${IDLE}"; then
  echo "[quark-update] ERROR: Quark ${TARGET_VERSION} did not become ready." >&2
  systemctl stop "quark@${IDLE}.service"
  write_file "${FAILED_FILE}" "${TARGET_VERSION}"
  if [ -n "${LIVE}" ]; then
    systemctl start "quark@${LIVE}.service"
    log "Still on Quark ${CURRENT_VERSION}, port ${LIVE}."
  fi
  exit 1
fi

write_file "${LIVE_FILE}" "${IDLE}"
if [ -n "${LIVE}" ]; then
  systemctl stop "quark@${LIVE}.service"
fi
rm -f "${FAILED_FILE}"
log "Live on Quark ${TARGET_VERSION}, port ${IDLE}."

docker images --format '{{.Repository}}:{{.Tag}}' "${IMAGE}" | while IFS= read -r img; do
  if [ "${img}" != "${TARGET_IMAGE}" ] && [ "${img}" != "${IMAGE}:${CURRENT_VERSION}" ]; then
    docker rmi "${img}" >/dev/null 2>&1 || true
  fi
done
