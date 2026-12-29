#!/bin/bash
# watch-live-update.bash URL VERSION: send requests to a live Quark until it serves VERSION, and
# for a minute after. Fails if a request failed or VERSION never arrived.
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "usage: $0 https://quark.example.org 1.2.3" >&2
  exit 2
fi
readonly URL="$1" VERSION="$2"
readonly LIMIT="${LIMIT:-1200}" # seconds to wait for VERSION. GitHub caches the pin for 5 minutes.
readonly AFTER="${AFTER:-60}"   # seconds to keep going once VERSION is live
readonly PAUSE="${PAUSE:-0.1}"

total=0 failed=0 served="" live=""
end="$LIMIT"
while [ "$SECONDS" -lt "$end" ]; do
  total=$((total + 1))
  # The reply is the body, then the status on its own line. No connection gives status 000.
  reply="$(curl -s -m 10 -w '\n%{http_code}' "$URL/version.json")" || true
  if [ "${reply##*$'\n'}" != 200 ]; then
    failed=$((failed + 1))
    echo "$(date -u +%T) request $total failed with status ${reply##*$'\n'}"
  else
    now="$(sed -n 's/.*"version":"\([^"]*\)".*/\1/p' <<< "$reply")"
    if [ "$now" != "$served" ]; then
      echo "$(date -u +%T) serving $now"
      if [ "$now" = "$VERSION" ] && [ -z "$live" ]; then
        if [ -z "$served" ]; then
          echo "::warning::$VERSION was live before the first request, so this run proves nothing about the update"
          exit 0
        fi
        live=yes
        end=$((SECONDS + AFTER))
      fi
      served="$now"
    fi
  fi
  sleep "$PAUSE"
done

echo "$total requests, $failed failed"
if [ -z "$live" ]; then
  echo "::error::$URL never served $VERSION"
  exit 1
fi
[ "$failed" -eq 0 ] || { echo "::error::$failed of $total requests failed during the update"; exit 1; }
