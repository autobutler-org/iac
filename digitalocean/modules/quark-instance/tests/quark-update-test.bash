#!/bin/bash
# Tests for files/quark-update.bash. systemctl, docker and curl are stand-ins that keep their
# state in a temporary directory, so this needs no Docker, systemd, network or root.
set -euo pipefail

UPDATER="$(cd "$(dirname "$0")/.." && pwd)/files/quark-update.bash"
readonly UPDATER
export T # the stand-ins read it
FAILED=0

setup() {
  T="$(mktemp -d)"
  mkdir -p "$T/bin" "$T/config" "$T/active"
  : > "$T/calls"
  : > "$T/unready" # versions that never become ready
  : > "$T/unpullable"
  echo postgres > "$T/backend"
  cat > "$T/bin/systemctl" <<'S'
#!/bin/bash
unit="${!#}"; port="${unit//[!0-9]/}"
case "$1" in
  start) [ -e "$T/active/$port" ] || { echo "start $port" >> "$T/calls"; touch "$T/active/$port"; } ;;
  stop) [ ! -e "$T/active/$port" ] || { echo "stop $port" >> "$T/calls"; rm -f "$T/active/$port"; } ;;
  show) echo 0 ;;
esac
S
  cat > "$T/bin/docker" <<'S'
#!/bin/bash
case "$1" in
  pull) echo "pull ${3##*:}" >> "$T/calls"; ! grep -qx "${3##*:}" "$T/unpullable" ;;
  run) if [ "${!#}" = "-u" ]; then id -u; else id -g; fi ;;
  images) printf 'ghcr.io/autobutler-org/quark:%s\n' 1.0.0 1.1.0 1.2.0 ;;
  rmi) echo "rmi ${2##*:}" >> "$T/calls" ;;
esac
S
  cat > "$T/bin/curl" <<'S'
#!/bin/bash
url="${!#}"
case "$url" in
  *health/ready)
    port="${url#*127.0.0.1:}"; port="${port%%/*}"
    [ -e "$T/active/$port" ] || exit 7
    version="$(sed -n 's/^QUARK_VERSION=//p' "$T/config/quark-$port.version")"
    ! grep -qx "$version" "$T/unready" ;;
  *) [ -s "$T/target" ] || exit 22; echo "QUARK_VERSION=$(cat "$T/target")" ;;
esac
S
  printf '#!/bin/bash\n' > "$T/bin/sleep"
  printf '#!/bin/bash\n' > "$T/bin/flock"
  printf '#!/bin/bash\n' > "$T/bin/chown"
  chmod +x "$T"/bin/*
}

# run EXPECTED_EXIT
run() {
  local status=0
  : > "$T/calls"
  cat > "$T/conf" <<C
MOUNT_PATH="$T"
QUARK_VERSION_URL="https://example.test/quark.version"
DB_BACKEND="$(cat "$T/backend")"
LOCK_FILE="$T/lock"
READY_TIMEOUT=5
C
  PATH="$T/bin:$PATH" QUARK_UPDATE_CONF="$T/conf" bash "$UPDATER" > "$T/log" 2>&1 || status=$?
  check "exit status" "$1" "$status"
}

check() {
  [ "$2" = "$3" ] && return 0
  echo "FAIL: $NAME: $1: want '$2', got '$3'" >&2
  sed 's/^/    /' "$T/log" >&2 || true
  FAILED=1
}

calls() { tr '\n' ',' < "$T/calls" | sed 's/,$//'; }
active() { (cd "$T/active" && echo *); }
live() { cat "$T/config/live-slot"; }

live_on() { # PORT VERSION
  echo "$1" > "$T/config/live-slot"
  echo "QUARK_VERSION=$2" > "$T/config/quark-$1.version"
  touch "$T/active/$1"
}

NAME="first boot of an empty volume"
setup; echo 1.1.0 > "$T/target"; run 0
check live 8080 "$(live)"; check active 8080 "$(active)"

NAME="same version changes nothing"
run 0
check calls "" "$(calls)"

NAME="update starts the new slot before it stops the old one"
echo 1.2.0 > "$T/target"; run 0
check calls "pull 1.2.0,start 8081,stop 8080,rmi 1.0.0" "$(calls)"
check live 8081 "$(live)"; check active 8081 "$(active)"

NAME="the next update goes back to the first slot"
echo 1.3.0 > "$T/target"; run 0
check live 8080 "$(live)"; check active 8080 "$(active)"

NAME="a version that never gets ready leaves the old one serving"
setup; live_on 8080 1.1.0; echo 1.2.0 > "$T/target"; echo 1.2.0 > "$T/unready"; run 1
check calls "pull 1.2.0,start 8081,stop 8081" "$(calls)"
check live 8080 "$(live)"; check active 8080 "$(active)"

NAME="a failed version is not tried again every minute"
run 0
check calls "" "$(calls)"

NAME="a newer version is tried after a failed one"
echo 1.3.0 > "$T/target"; run 0
check live 8081 "$(live)"

NAME="a failed version is tried again after an hour"
setup; live_on 8080 1.1.0; echo 1.2.0 > "$T/target"
echo 1.2.0 > "$T/config/failed-version"; touch -t 202001010000 "$T/config/failed-version"; run 0
check live 8081 "$(live)"

NAME="a failed pull touches nothing"
setup; live_on 8080 1.1.0; echo 1.2.0 > "$T/target"; echo 1.2.0 > "$T/unpullable"; run 1
check calls "pull 1.2.0" "$(calls)"; check active 8080 "$(active)"

NAME="boot starts the live slot even when the version cannot be read"
setup; live_on 8081 1.1.0; rm "$T/active/8081"; run 22
check calls "start 8081" "$(calls)"

NAME="an updater that died before the switch leaves the old slot live"
setup; live_on 8080 1.1.0; echo 1.1.0 > "$T/target"
echo "QUARK_VERSION=1.2.0" > "$T/config/quark-8081.version"; touch "$T/active/8081"; run 0
check calls "stop 8081" "$(calls)"; check active 8080 "$(active)"

NAME="an updater that died after the switch leaves the new slot live"
setup; live_on 8080 1.1.0; live_on 8081 1.2.0; echo 1.2.0 > "$T/target"; run 0
check calls "stop 8080" "$(calls)"; check active 8081 "$(active)"

NAME="a volume from the single-service setup keeps its version, then updates"
setup; echo "QUARK_VERSION=1.1.0" > "$T/config/quark.version"; echo 1.2.0 > "$T/target"; run 0
check calls "start 8080,pull 1.2.0,start 8081,stop 8080,rmi 1.0.0" "$(calls)"
check live 8081 "$(live)"

NAME="sqlite never has two servers on one database"
setup; echo sqlite > "$T/backend"; live_on 8080 1.1.0; echo 1.2.0 > "$T/target"; run 0
check calls "pull 1.2.0,stop 8080,start 8081,rmi 1.0.0" "$(calls)"

NAME="sqlite goes back to the old version when the new one fails"
setup; echo sqlite > "$T/backend"; live_on 8080 1.1.0; echo 1.2.0 > "$T/target"; echo 1.2.0 > "$T/unready"; run 1
check calls "pull 1.2.0,stop 8080,start 8081,stop 8081,start 8080" "$(calls)"
check live 8080 "$(live)"

NAME="a version file that is not a plain version is refused"
setup; live_on 8080 1.1.0; echo '1.2.0;reboot' > "$T/target"; run 1
check calls "" "$(calls)"

[ "$FAILED" = 0 ] && echo "quark-update: all tests passed"
exit "$FAILED"
