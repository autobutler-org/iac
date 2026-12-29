#!/bin/bash
# Tests for watch-live-update.bash. A stand-in curl answers from a script of replies, one line
# per check: "<status> <version>". The last line repeats.
set -euo pipefail

WATCH="$(cd "$(dirname "$0")" && pwd)/watch-live-update.bash"
readonly WATCH
FAILED=0

# expect NAME EXIT TEXT REPLY...
expect() {
  local name="$1" want="$2" text="$3" status=0 out
  shift 3
  T="$(mktemp -d)"
  export T
  printf '%s\n' "$@" > "$T/replies"
  cat > "$T/curl" <<'S'
#!/bin/bash
read -r status version < "$T/replies"
[ "$(wc -l < "$T/replies")" -le 1 ] || { tail -n +2 "$T/replies" > "$T/rest"; mv "$T/rest" "$T/replies"; }
[ "$status" != 000 ] || { printf '\n000'; exit 7; }
printf '{"app_name":"quark","version":"%s"}\n%s' "$version" "$status"
S
  chmod +x "$T/curl"
  out="$(PATH="$T:$PATH" LIMIT=3 AFTER=1 PAUSE=0.05 "$BASH" "$WATCH" https://example.test 1.1.0 2>&1)" || status=$?
  if [ "$status" = "$want" ] && [[ "$out" == *"$text"* ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $status, wanted $want and '$text'"
    echo "$out"
    FAILED=1
  fi
}

expect "an update with no failed requests passes" 0 "0 failed" "200 1.0.0" "200 1.0.0" "200 1.1.0"
expect "a refused connection fails" 1 "1 failed" "200 1.0.0" "000 -" "200 1.1.0"
expect "an error page fails" 1 "1 failed" "200 1.0.0" "502 -" "200 1.1.0"
expect "a failure just after the switch fails" 1 "1 failed" "200 1.0.0" "200 1.1.0" "502 -" "200 1.1.0"
expect "a version that never arrives fails" 1 "never served 1.1.0" "200 1.0.0"
expect "an update that finished first proves nothing" 0 "::warning::" "200 1.1.0"
exit "$FAILED"
