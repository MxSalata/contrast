#!/usr/bin/env bash
# The check of the host preflight's own branches (scripts/preflight.sh) with stand-ins, on any machine with bash and
# python3, Docker or not:
#   bash scripts/checks/lib/skeleton/preflight-cases.sh
# A stand-in docker answers the one docker info call the preflight makes (memory, CPUs, architecture, system, data folder),
# the version calls and the gateway's port, and a stand-in df answers for the data folder, so every band can be set
# exactly. Each case runs a copy of the script alone, as a judge types it (./scripts/preflight.sh from the copy's
# folder, beside a copy of .env.example), and asserts the exit code, the number of lines on stdout and on stderr, and
# every line. A free port and a port held by a python3 listener are found on 127.0.0.1 at the start.
#  (3) Memory: refused under 2 GiB, a warning under 3.5 GiB, quiet from 3.5 GiB, at each edge to the byte.
#  (4) Disk where Docker keeps its data: refused under 8 GB, a warning under 12 GB (GB of 10^9 bytes), at each edge;
#      not checked on Docker Desktop or where the folder is not on this machine.
#  (6) Architecture: a warning on aarch64.
#  (8) CPUs: quiet at 20; above 20 refused with one line that names docker-compose.cores.yml, its command and
#      COMPOSE_FILE in both forms, before the architecture is read; quiet above 20 when COMPOSE_FILE in the environment
#      or in .env names the file beside docker-compose.yml, joined by ":" or ";"; refused when it names the file alone;
#      not read while our gateway holds the port and its instance is healthy, read while the instance keeps restarting
#      or is still starting, and passed over when Docker gives no number.
#  (7) The names in .env: a misspelt name warns once however often it is set, a setting's value never appears on any
#      output (also under bash -x), names uncommented or indented in .env.example still count, a missing .env.example
#      is said, and with neither file nothing is checked.
#  (5) The port and the order: a port set in .env and held by another program refuses with its one line before the
#      memory is read; our gateway on it skips memory and disk but not architecture and .env; our gateway on it with
#      an instance that keeps restarting or has stopped is refused with one line that names the instance's log, never
#      "already running"; a port that is no number and an address not of this machine are refused.
#  (1) and (2) Docker and Compose: not installed, not running, no permission, Compose missing or older than 2.24.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
FAILS=0 STEPS=0
WORK=$(mktemp -d)
LISTENER=""
cleanup() { [ -z "$LISTENER" ] || kill "$LISTENER" 2>/dev/null; rm -rf -- "${WORK:?}"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

command -v python3 >/dev/null 2>&1 || { echo "FAIL  python3 is needed for the port cases"; echo "0 of 1 steps passed"; exit 1; }
mkdir -p "$WORK/copy/scripts" "$WORK/data" "$WORK/fake"
cp -p "$ROOT/scripts/preflight.sh" "$WORK/copy/scripts/preflight.sh"
cp "$ROOT/.env.example" "$WORK/copy/.env.example"

# The stand-in docker: docker info with the preflight's one format answers the FAKE_* values; the version calls, the
# Compose version, the gateway's port and the instance's state and health (FAKE_INSTANCE, "running|healthy" unless set)
# answer as FAKE_* say; any other call exits 99, so a changed call shows.
cat >"$WORK/fake/docker" <<'SH'
#!/usr/bin/env bash
INFO_FORMAT='{{.MemTotal}}|{{.NCPU}}|{{.Architecture}}|{{.OperatingSystem}}|{{.DockerRootDir}}'
if [ "${1:-}" = info ]; then
  if [ "$#" -ne 3 ] || [ "$2" != --format ] || [ "$3" != "$INFO_FORMAT" ]; then echo "stand-in docker: unexpected call: docker $*" >&2; exit 99; fi
  [ -z "${FAKE_INFO_FAIL:-}" ] || { echo "error during connect" >&2; exit 1; }
  printf '%s|%s|%s|%s|%s\n' "$FAKE_MEM" "$FAKE_NCPU" "$FAKE_ARCH" "$FAKE_OS" "$FAKE_ROOT"; exit 0
fi
case $* in
  "version --format {{.Server.Version}}") [ -z "${FAKE_DOWN:-}" ] || exit 1; echo "$FAKE_DOCKER_VERSION" ;;
  version)
    case ${FAKE_DOWN:-} in
      perm) echo "permission denied while trying to connect to the Docker daemon socket at unix:///var/run/docker.sock" >&2; exit 1 ;;
      1) echo "Cannot connect to the Docker daemon at unix:///nonexistent.sock. Is the docker daemon running?" >&2; exit 1 ;;
    esac
    echo "Server: $FAKE_DOCKER_VERSION" ;;
  "compose version --short") [ -n "${FAKE_COMPOSE:-}" ] || { echo "docker: 'compose' is not a docker command." >&2; exit 1; }; echo "$FAKE_COMPOSE" ;;
  "compose port gateway 80") [ -n "${FAKE_PUBLISHED:-}" ] || exit 1; echo "$FAKE_PUBLISHED" ;;
  "compose ps --all --format {{.State}}|{{.Health}} contrast") echo "${FAKE_INSTANCE-running|healthy}" ;;
  *) echo "stand-in docker: unexpected call: docker $*" >&2; exit 99 ;;
esac
exit 0
SH
# The stand-in df: df -Pk on the data folder answers FAKE_DF_KIB KiB available; every other call goes to the real df.
cat >"$WORK/fake/df" <<'SH'
#!/usr/bin/env bash
if [ "$#" -eq 2 ] && [ "$1" = -Pk ] && [ "$2" = "${FAKE_ROOT:-}" ] && [ -n "${FAKE_DF_KIB:-}" ]; then
  echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
  echo "/dev/standin 250000000 1000 $FAKE_DF_KIB 1% /standin"; exit 0
fi
exec "$REAL_DF" "$@"
SH
chmod +x "$WORK/fake/docker" "$WORK/fake/df"

# A port nothing listens on, and one a python3 listener holds, both on 127.0.0.1. The listener accepts nothing, so its
# queue of 64 waiting connections holds every probe of the cases (each probe leaves one waiting).
FREE=$(python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
python3 -I -c '
import socket, sys, time
s = socket.socket(); s.bind(("127.0.0.1", 0)); s.listen(64)
open(sys.argv[1], "w").write(str(s.getsockname()[1])); time.sleep(600)' "$WORK/held-port" &
LISTENER=$!
for _ in $(seq 50); do [ -s "$WORK/held-port" ] && break; sleep 0.1; done
HELD=$(cat "$WORK/held-port" 2>/dev/null)
[ -n "$HELD" ] || { echo "FAIL  the listener on 127.0.0.1 did not start"; echo "0 of 1 steps passed"; exit 1; }

DV=29.1.3 CV=2.40.3
SECRET="s3cr3t-$$-value" SECRET2="other-$$-value"
DEFAULTS=(PATH="$WORK/fake:$PATH" REAL_DF="$(command -v df)" FAKE_DOCKER_VERSION=$DV FAKE_COMPOSE=$CV FAKE_MEM=8589934592
  FAKE_NCPU=16 FAKE_ARCH=x86_64 "FAKE_OS=Ubuntu 26.04 LTS" FAKE_ROOT="$WORK/data" FAKE_DF_KIB=50000000 CONTRAST_WEB_PORT="$FREE")
PASS="preflight passed: Docker $DV, Compose $CV, port $FREE on 127.0.0.1 is free"
FIG="8.0 GiB of memory, 51.2 GB free, x86_64"

run() {  # [-x] NAME=VALUE...: the copy alone; leaves out, err and rc in $WORK
  local shell=""
  if [ "${1:-}" = -x ]; then shell="bash -x"; shift; fi
  (cd "$WORK/copy" && env -u CONTRAST_WEB_PORT -u CONTRAST_BIND_ADDRESS -u DOCKER_HOST -u COMPOSE_FILE "${DEFAULTS[@]}" "$@" $shell ./scripts/preflight.sh) \
    >"$WORK/out" 2>"$WORK/err"
  echo $? >"$WORK/rc"
}
check() {  # NAME RC NOUT NERR EXPECTED -- NAME=VALUE...: EXPECTED is stdout's lines, then stderr's, joined by " / "
  local name=$1 rc=$2 nout=$3 nerr=$4 want=$5 got_rc got_n got; shift 6
  run "$@"
  got_rc=$(cat "$WORK/rc")
  got_n="$(grep -c '' "$WORK/out") $(grep -c '' "$WORK/err")"
  got=$(cat "$WORK/out" "$WORK/err" | awk 'NR > 1 { printf " / " } { printf "%s", $0 }')
  STEPS=$((STEPS + 1))
  if [ "$got_rc" = "$rc" ] && [ "$got_n" = "$nout $nerr" ] && [ "$got" = "$want" ]; then
    printf 'ok    %s: exit %s, lines %s: %s\n' "$name" "$got_rc" "$got_n" "$got"
  else
    FAILS=$((FAILS + 1))
    printf 'FAIL  %s\n      got  exit %s, lines %s: %s\n      want exit %s, lines %s %s: %s\n' "$name" "$got_rc" "$got_n" "$got" "$rc" "$nout" "$nerr" "$want"
  fi
}
absent() {  # NAME WORD: WORD is on neither stream of the last run
  STEPS=$((STEPS + 1))
  if grep -q -- "$2" "$WORK/out" "$WORK/err"; then FAILS=$((FAILS + 1)); echo "FAIL  $1: the value appears"; else echo "ok    $1: the value appears in no output"; fi
}

echo "-- $(bash --version | head -1); stand-in Docker $DV and Compose $CV; port $FREE free, port $HELD held"

# (3)
MEMFAIL="preflight: Docker has 1.9 GiB of memory, under the 2 GiB Contrast needs: give Docker 4 GB of memory or more (Docker Desktop: Settings, Resources), then run this again"
memwarn() { echo "preflight: warning: Docker has $1 GiB of memory; 4 GB of memory for Docker is recommended, and the first start may be slow"; }
check "(3) memory 2147483647 bytes" 1 0 1 "$MEMFAIL" -- FAKE_MEM=2147483647
check "(3) memory 2147483648 bytes" 0 1 1 "$PASS, 2.0 GiB of memory, 51.2 GB free, x86_64 / $(memwarn 2.0)" -- FAKE_MEM=2147483648
check "(3) memory 3758096383 bytes" 0 1 1 "$PASS, 3.4 GiB of memory, 51.2 GB free, x86_64 / $(memwarn 3.4)" -- FAKE_MEM=3758096383
check "(3) memory 3758096384 bytes" 0 1 0 "$PASS, 3.5 GiB of memory, 51.2 GB free, x86_64" -- FAKE_MEM=3758096384
check "(3) memory 4102889472 bytes (Docker Desktop set to 4 GB)" 0 1 0 "$PASS, 3.8 GiB of memory, 51.2 GB free, x86_64" -- FAKE_MEM=4102889472
check "(3) memory 4294967296 bytes" 0 1 0 "$PASS, 4.0 GiB of memory, 51.2 GB free, x86_64" -- FAKE_MEM=4294967296
check "(3) docker info gives no figures" 1 0 1 "preflight: Docker did not say how much memory it has (docker info): restart Docker Desktop or the Docker service, then run this again" -- FAKE_INFO_FAIL=1

# (4)
check "(4) disk 7812499 KiB" 1 0 1 "preflight: 7.9 GB free where Docker keeps its data ($WORK/data), under the 8 GB needed: free some space, then run this again" -- FAKE_DF_KIB=7812499
check "(4) disk 7812500 KiB" 0 1 1 "$PASS, 8.0 GiB of memory, 8.0 GB free, x86_64 / preflight: warning: 8.0 GB free where Docker keeps its data; 12 GB or more is recommended" -- FAKE_DF_KIB=7812500
check "(4) disk 11718749 KiB" 0 1 1 "$PASS, 8.0 GiB of memory, 11.9 GB free, x86_64 / preflight: warning: 11.9 GB free where Docker keeps its data; 12 GB or more is recommended" -- FAKE_DF_KIB=11718749
check "(4) disk 11718750 KiB" 0 1 0 "$PASS, 8.0 GiB of memory, 12.0 GB free, x86_64" -- FAKE_DF_KIB=11718750
check "(4) Docker Desktop: not checked" 0 1 0 "$PASS, 8.0 GiB of memory, disk not checked, x86_64" -- "FAKE_OS=Docker Desktop" FAKE_DF_KIB=1
check "(4) data folder not on this machine: not checked" 0 1 0 "$PASS, 8.0 GiB of memory, disk not checked, x86_64" -- FAKE_ROOT=/nonexistent/docker FAKE_DF_KIB=1

# (6)
check "(6) aarch64" 0 1 1 "$PASS, 8.0 GiB of memory, 51.2 GB free, aarch64 / preflight: warning: this machine is aarch64: starts are tested natively on x86-64; on arm64 a whole start has run only under emulation" -- FAKE_ARCH=aarch64

# (8)
CORESFAIL="preflight: Docker has 21 CPUs and the Community Edition's licence allows 20, so the instance would stop at its start: start with docker compose -f docker-compose.yml -f docker-compose.cores.yml up -d --wait, which gives the instance 20 of them, or put COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml in .env (on Windows, COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml), then run this again"
ALONEFAIL="preflight: COMPOSE_FILE names docker-compose.cores.yml alone, and both files are needed: put COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml in .env (on Windows, COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml), then run this again"
check "(8) 20 CPUs" 0 1 0 "$PASS, $FIG" -- FAKE_NCPU=20
check "(8) 21 CPUs: refused" 1 0 1 "$CORESFAIL" -- FAKE_NCPU=21
check "(8) 64 CPUs and aarch64: the CPUs' line alone" 1 0 1 "${CORESFAIL/21 CPUs/64 CPUs}" -- FAKE_NCPU=64 FAKE_ARCH=aarch64
check "(8) 21 CPUs, COMPOSE_FILE in the environment names the file" 0 1 0 "$PASS, $FIG" -- FAKE_NCPU=21 COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml
check "(8) 21 CPUs, COMPOSE_FILE in the environment names the file, with Windows' separator" 0 1 0 "$PASS, $FIG" -- FAKE_NCPU=21 "COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml"
check "(8) 21 CPUs, COMPOSE_FILE in the environment names the file alone: refused" 1 0 1 "$ALONEFAIL" -- FAKE_NCPU=21 COMPOSE_FILE=docker-compose.cores.yml
printf '%s\n' "COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml" >"$WORK/copy/.env"
check "(8) 21 CPUs, COMPOSE_FILE in .env names the file" 0 1 0 "$PASS, $FIG" -- FAKE_NCPU=21
printf '%s\n' "COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml" >"$WORK/copy/.env"
check "(8) 21 CPUs, COMPOSE_FILE in .env names the file, with Windows' separator" 0 1 0 "$PASS, $FIG" -- FAKE_NCPU=21
printf '%s\n' "COMPOSE_FILE=docker-compose.cores.yml" >"$WORK/copy/.env"
check "(8) 21 CPUs, COMPOSE_FILE in .env names the file alone: refused" 1 0 1 "$ALONEFAIL" -- FAKE_NCPU=21
printf '%s\n' "COMPOSE_FILE=docker-compose.yml" >"$WORK/copy/.env"
check "(8) 21 CPUs, COMPOSE_FILE in .env without the file: refused" 1 0 1 "$CORESFAIL" -- FAKE_NCPU=21
rm -f "$WORK/copy/.env"
check "(8) Docker gives no number of CPUs" 0 1 0 "$PASS, $FIG" -- FAKE_NCPU=
STEPS=$((STEPS + 1))
if [ -f "$ROOT/docker-compose.cores.yml" ] && grep -q '^    cpuset: "0-19"$' "$ROOT/docker-compose.cores.yml"; then
  echo "ok    (8) the file the line names is in the tree and holds the instance to CPUs 0 to 19"
else FAILS=$((FAILS + 1)); echo "FAIL  (8) docker-compose.cores.yml is missing or does not hold the instance to CPUs 0 to 19"; fi

# (7)
printf '%s\n' "# a comment" "CONTRAST_LOAD_DAT=bom" "CONTRAST_AI_KEY=$SECRET" "export CONTRAST_DEMO=1" \
  "PATH_EXTRA=1" "  CONTRAST_AI_KYE = $SECRET2" "CONTRAST_LOAD_DAT=1" "CONTRAST_TIME_ZONE=Europe/London" >"$WORK/copy/.env"
W7="preflight: warning: .env sets CONTRAST_LOAD_DAT, which is not a Contrast setting: check its spelling against .env.example / preflight: warning: .env sets CONTRAST_AI_KYE, which is not a Contrast setting: check its spelling against .env.example"
check "(7) a misspelt name set twice, a misspelt secret, a secret, a name not ours" 0 1 2 "$PASS, $FIG / $W7" --
absent "(7) the secret's value" "$SECRET"
absent "(7) the misspelt secret's value" "$SECRET2"
run -x
absent "(7) the secret's value, under bash -x" "$SECRET"
absent "(7) the misspelt secret's value, under bash -x" "$SECRET2"
cp "$WORK/copy/.env.example" "$WORK/example.orig"
sed -e 's/^# CONTRAST_TIME_ZONE=/CONTRAST_TIME_ZONE=/' -e 's/^# CONTRAST_SHELF_LIFE_DAYS=/  CONTRAST_SHELF_LIFE_DAYS=/' \
  -e 's/^# CONTRAST_LOCATION_ID=/   # CONTRAST_LOCATION_ID=/' "$WORK/example.orig" >"$WORK/copy/.env.example"
STEPS=$((STEPS + 1))
if [ "$(grep -c -E '^(CONTRAST_TIME_ZONE=|  CONTRAST_SHELF_LIFE_DAYS=|   # CONTRAST_LOCATION_ID=)' "$WORK/copy/.env.example")" = 3 ]; then
  echo "ok    (7) the edited .env.example holds the three edited lines"
else FAILS=$((FAILS + 1)); echo "FAIL  (7) the edited .env.example lacks an edited line: .env.example changed, so this case must too"; fi
printf '%s\n' "CONTRAST_TIME_ZONE=Europe/London" "CONTRAST_SHELF_LIFE_DAYS=14" "CONTRAST_LOCATION_ID=LOC-1" "CONTRAST_LOAD_DAT=1" >"$WORK/copy/.env"
check "(7) names uncommented or indented in .env.example are still settings" 0 1 1 "$PASS, $FIG / preflight: warning: .env sets CONTRAST_LOAD_DAT, which is not a Contrast setting: check its spelling against .env.example" --
mv "$WORK/example.orig" "$WORK/copy/.env.example"
mv "$WORK/copy/.env.example" "$WORK/example.away"
check "(7) .env.example missing" 0 1 1 "$PASS, $FIG / preflight: warning: .env.example is missing, so the names in .env were not checked" --
rm -f "$WORK/copy/.env"
check "(7) neither .env nor .env.example: nothing to check" 0 1 0 "$PASS, $FIG" --
mv "$WORK/example.away" "$WORK/copy/.env.example"

# (5)
HELDLINE="preflight: port $HELD on 127.0.0.1 is in use by another program: set CONTRAST_WEB_PORT in .env to a free port, or stop that program"
printf '%s\n' "CONTRAST_WEB_PORT=$HELD" "CONTRAST_AI_KEY=$SECRET" >"$WORK/copy/.env"
check "(5) the port from .env, held by another program" 1 0 1 "$HELDLINE" -- CONTRAST_WEB_PORT=
run -x CONTRAST_WEB_PORT=
absent "(5) the secret's value, under bash -x, while the port is read from .env" "$SECRET"
rm -f "$WORK/copy/.env"
check "(5) the port free" 0 1 0 "$PASS, $FIG" --
check "(5) the port held, and too little memory: the port's line alone" 1 0 1 "$HELDLINE" -- CONTRAST_WEB_PORT="$HELD" FAKE_MEM=1
check "(5) our gateway on the port: memory, disk and CPUs not read" 0 1 0 "Contrast is already running on 127.0.0.1:$HELD" -- CONTRAST_WEB_PORT="$HELD" FAKE_PUBLISHED="127.0.0.1:$HELD" FAKE_MEM=1 FAKE_DF_KIB=1 FAKE_NCPU=64
printf '%s\n' "CONTRAST_WEB_PROT=1" >"$WORK/copy/.env"
check "(5) our gateway on the port: architecture and .env still read" 0 1 2 "Contrast is already running on 127.0.0.1:$HELD / preflight: warning: this machine is aarch64: starts are tested natively on x86-64; on arm64 a whole start has run only under emulation / preflight: warning: .env sets CONTRAST_WEB_PROT, which is not a Contrast setting: check its spelling against .env.example" -- CONTRAST_WEB_PORT="$HELD" FAKE_PUBLISHED="0.0.0.0:$HELD" FAKE_ARCH=aarch64
rm -f "$WORK/copy/.env"
OURS=(CONTRAST_WEB_PORT="$HELD" FAKE_PUBLISHED="127.0.0.1:$HELD")
RESTARTING="preflight: Contrast's gateway holds port $HELD on 127.0.0.1, but its instance keeps restarting: read why with docker compose logs contrast, then start again with docker compose up -d --wait"
check "(5) our gateway, its instance restarting, 24 CPUs: the CPUs' line, never already running" 1 0 1 "${CORESFAIL/21 CPUs/24 CPUs}" -- "${OURS[@]}" "FAKE_INSTANCE=restarting|starting" FAKE_NCPU=24
check "(5) our gateway, its instance restarting, 24 CPUs held by the override: the restarting line" 1 0 1 "$RESTARTING" -- "${OURS[@]}" "FAKE_INSTANCE=restarting|starting" FAKE_NCPU=24 COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml
check "(5) our gateway, its instance restarting, 16 CPUs: the restarting line" 1 0 1 "$RESTARTING" -- "${OURS[@]}" "FAKE_INSTANCE=restarting|" FAKE_NCPU=16
check "(5) our gateway, its instance exited" 1 0 1 "${RESTARTING/keeps restarting/has stopped}" -- "${OURS[@]}" "FAKE_INSTANCE=exited|" FAKE_MEM=1
check "(5) our gateway, its instance still starting, 16 CPUs: already running" 0 1 0 "Contrast is already running on 127.0.0.1:$HELD" -- "${OURS[@]}" "FAKE_INSTANCE=running|starting"
check "(5) our gateway, its instance still starting, 64 CPUs: the CPUs' line" 1 0 1 "${CORESFAIL/21 CPUs/64 CPUs}" -- "${OURS[@]}" "FAKE_INSTANCE=running|starting" FAKE_NCPU=64
check "(5) our gateway, Compose says nothing of the instance, 16 CPUs: already running" 0 1 0 "Contrast is already running on 127.0.0.1:$HELD" -- "${OURS[@]}" FAKE_INSTANCE=
check "(5) not a port number" 1 0 1 "preflight: CONTRAST_WEB_PORT is 80a, not a port number: set it in .env to a free port such as 8080" -- CONTRAST_WEB_PORT=80a
check "(5) an address not of this machine" 1 0 1 "preflight: CONTRAST_BIND_ADDRESS 192.0.2.1 is not an address of this machine: set it in .env to 127.0.0.1 or 0.0.0.0" -- CONTRAST_BIND_ADDRESS=192.0.2.1

# (1) and (2)
check "(1) Docker not running" 1 0 1 "preflight: Docker is not running: start Docker Desktop or the Docker service, then run this again; in WSL, with Docker Desktop running, switch on its WSL integration for this distribution (Settings, Resources, WSL integration)" -- FAKE_DOWN=1
check "(1) no permission to use Docker" 1 0 1 "preflight: Docker is running but this user may not use it: add the user to the docker group (sudo usermod -aG docker \$USER), sign out and in again, then run this again" -- FAKE_DOWN=perm
check "(2) Compose missing" 1 0 1 "preflight: Docker Compose v2 is not installed: install Docker Compose v2.24 or later (docker compose version)" -- FAKE_COMPOSE=
check "(2) Compose 2.23.0" 1 0 1 "preflight: Docker Compose 2.23.0 is too old: install v2.24 or later" -- FAKE_COMPOSE=2.23.0
check "(2) Compose v2.24.0" 0 1 0 "preflight passed: Docker $DV, Compose 2.24.0, port $FREE on 127.0.0.1 is free, $FIG" -- FAKE_COMPOSE=v2.24.0
# A PATH with every tool the script uses but docker.
mkdir -p "$WORK/nodocker"
for tool in bash env dirname df awk sed grep tr tail timeout cat; do
  p=$(command -v "$tool") && ln -s "$p" "$WORK/nodocker/$tool"
done
check "(1) Docker not installed" 1 0 1 "preflight: Docker is not installed: install Docker Desktop or Docker Engine, then run this again" -- PATH="$WORK/nodocker"

echo "$((STEPS - FAILS)) of $STEPS steps passed"
[ "$FAILS" -eq 0 ]
