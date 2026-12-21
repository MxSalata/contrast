#!/usr/bin/env bash
# The check of the host preflight's port probe and Docker check (scripts/preflight.sh). Run from a checkout on a
# machine with Docker, Compose and python3:
#   bash scripts/checks/lib/skeleton/preflight-port.sh
# Every case runs the script alone, as a judge types it (./scripts/preflight.sh from the checkout's folder), from a
# copy of it that keeps its mode, beside a stand-in docker-compose.yml: its one service, gateway, is python3's web
# server published with the gateway's own ports line from docker-compose.yml. A script that has lost its executable
# bit fails case (a). Each asserts the exit code, the number of lines on stdout and on stderr, and the line itself.
#  (a) The port free: exit 0 and the pass line. Then docker compose up -d --wait starts the stand-in gateway on it.
#  (b) That gateway on the port: exit 0 and "Contrast is already running on 127.0.0.1:<port>".
#  (b2) The gateway started again with CONTRAST_BIND_ADDRESS=0.0.0.0: the preflight with the same setting says
#      "Contrast is already running on 0.0.0.0:<port>", and without it "... on 127.0.0.1:<port>", both exit 0.
#  (c) A python3 listener on the next port: exit 1 and one line on stderr naming CONTRAST_WEB_PORT.
#  (c2) The same listener, its port set only by a line "export CONTRAST_WEB_PORT=<port>" of .env beside the stand-in:
#      the preflight reads that line, so the same exit and line.
#  (d) DOCKER_HOST=unix:///nonexistent.sock: exit 1 and the one line saying Docker is not running.
# The ports are CONTRAST_CHECKS_PORT (18080) and the next one; the stand-in is a Compose project named
# CONTRAST_CHECKS_PREFIX (contrast-checks) followed by -preflight. The project and the listener are removed when the
# check ends, also on a failure or an interrupt. CONTRAST_WEB_PORT and CONTRAST_BIND_ADDRESS of the caller are not used.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
PORT=${CONTRAST_CHECKS_PORT:-18080}
OTHER=$((PORT + 1))
PROJECT=${CONTRAST_CHECKS_PREFIX:-contrast-checks}-preflight
FAILS=0 STEPS=0
ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

command -v python3 >/dev/null 2>&1 || { echo "python3 is needed"; exit 2; }
docker info >/dev/null 2>&1 || { bad "Docker is not running"; finish; }

WORK=$(mktemp -d)
LISTENER=""
cleanup() {
  [ -z "$LISTENER" ] || kill "$LISTENER" 2>/dev/null
  [ ! -f "$WORK/docker-compose.yml" ] || (cd "$WORK" && docker compose down -v >/dev/null 2>&1)
  rm -rf -- "${WORK:?}"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The copy: scripts/preflight.sh as the tree has it, and the stand-in Compose file with the gateway's ports line.
mkdir -p "$WORK/scripts"
cp -p "$ROOT/scripts/preflight.sh" "$WORK/scripts/preflight.sh"
ports=$(awk '
  /^  [A-Za-z0-9_-]+:$/ { svc = $1 }
  svc == "gateway:" && /^    ports:$/ { take = 1; next }
  take && /^      - / { sub(/^      - /, ""); print; exit }
  take && !/^      / { exit }
' "$ROOT/docker-compose.yml")
case "$ports" in
  *CONTRAST_WEB_PORT*:80*) ok "the gateway's ports line is read from docker-compose.yml: $ports" ;;
  *) bad "the gateway's ports line is not in docker-compose.yml: [$ports]"; finish ;;
esac
cat >"$WORK/docker-compose.yml" <<YML
name: $PROJECT
services:
  gateway:
    image: python:3.12.3-slim
    command: ["python", "-m", "http.server", "80"]
    ports:
      - $ports
YML

# preflight NAME=VALUE...: runs the copy alone with those settings, the way the README prints it; prints the exit
# code, the line counts of stdout and stderr, and the line that was printed (stdout's when there is one, else stderr's).
preflight() {
  (cd "$WORK" && env -u CONTRAST_WEB_PORT -u CONTRAST_BIND_ADDRESS "$@" ./scripts/preflight.sh) \
    >"$WORK/out" 2>"$WORK/err"
  echo "$?"
  grep -c '' "$WORK/out"
  grep -c '' "$WORK/err"
  if [ -s "$WORK/out" ]; then head -1 "$WORK/out"; else head -1 "$WORK/err"; fi
}

docker_version=$(docker version --format '{{.Server.Version}}')
compose_version=$(docker compose version --short)
compose_version=${compose_version#v}
# The figures the pass line ends with, read the way the preflight reads them: memory in GiB and the free space where
# Docker keeps its data in GB of 10^9 bytes, each cut to one decimal, then the architecture.
IFS='|' read -r memory arch data_root <<<"$(docker info --format '{{.MemTotal}}|{{.Architecture}}|{{.DockerRootDir}}')"
free_kib=$(df -Pk "$data_root" | awk 'NR == 2 { print $4 }')
figures="$((memory * 10 / 1073741824 / 10)).$((memory * 10 / 1073741824 % 10)) GiB of memory"
figures="$figures, $((free_kib * 1024 / 1000000000)).$((free_kib * 1024 / 100000000 % 10)) GB free, $arch"

# ---------------------------------------------------------------- (a)
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight CONTRAST_WEB_PORT="$PORT")
expect "(a) the port free: exit code" "$rc" 0
expect "(a) the port free: lines on stdout and stderr" "$nout $nerr" "1 0"
expect "(a) the port free: the line" "$line" \
  "preflight passed: Docker $docker_version, Compose $compose_version, port $PORT on 127.0.0.1 is free, $figures"
(cd "$WORK" && env -u CONTRAST_BIND_ADDRESS CONTRAST_WEB_PORT="$PORT" docker compose up -d --wait --quiet-pull >"$WORK/up.log" 2>&1)
expect "(a) then docker compose up -d --wait" "$?" 0

# ---------------------------------------------------------------- (b)
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight CONTRAST_WEB_PORT="$PORT")
expect "(b) our gateway on the port: exit code" "$rc" 0
expect "(b) our gateway on the port: lines on stdout and stderr" "$nout $nerr" "1 0"
expect "(b) our gateway on the port: the line" "$line" "Contrast is already running on 127.0.0.1:$PORT"

# ---------------------------------------------------------------- (b2)
(cd "$WORK" && docker compose down >"$WORK/down.log" 2>&1 &&
  env CONTRAST_BIND_ADDRESS=0.0.0.0 CONTRAST_WEB_PORT="$PORT" docker compose up -d --wait --quiet-pull >"$WORK/up.log" 2>&1)
expect "(b2) the gateway started again on 0.0.0.0" "$?" 0
expect "(b2) the gateway's published address" "$(cd "$WORK" && docker compose port gateway 80 2>/dev/null | tail -1)" "0.0.0.0:$PORT"
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight CONTRAST_BIND_ADDRESS=0.0.0.0 CONTRAST_WEB_PORT="$PORT")
expect "(b2) on 0.0.0.0, the same setting: exit code" "$rc" 0
expect "(b2) on 0.0.0.0, the same setting: lines on stdout and stderr" "$nout $nerr" "1 0"
expect "(b2) on 0.0.0.0, the same setting: the line" "$line" "Contrast is already running on 0.0.0.0:$PORT"
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight CONTRAST_WEB_PORT="$PORT")
expect "(b2) on 0.0.0.0, the default address: exit code" "$rc" 0
expect "(b2) on 0.0.0.0, the default address: lines on stdout and stderr" "$nout $nerr" "1 0"
expect "(b2) on 0.0.0.0, the default address: the line" "$line" "Contrast is already running on 127.0.0.1:$PORT"

# ---------------------------------------------------------------- (c)
python3 -m http.server --bind 127.0.0.1 "$OTHER" >/dev/null 2>&1 &
LISTENER=$!
listening=0
for _ in $(seq 1 50); do
  if (exec 3<>"/dev/tcp/127.0.0.1/$OTHER") 2>/dev/null; then listening=1; break; fi
  sleep 0.2
done
expect "(c) the python3 listener on port $OTHER" "$listening" 1
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight CONTRAST_WEB_PORT="$OTHER")
expect "(c) another program on the port: exit code" "$rc" 1
expect "(c) another program on the port: lines on stdout and stderr" "$nout $nerr" "0 1"
expect "(c) another program on the port: the line" "$line" \
  "preflight: port $OTHER on 127.0.0.1 is in use by another program: set CONTRAST_WEB_PORT in .env to a free port, or stop that program"
printf 'export CONTRAST_WEB_PORT=%s\n' "$OTHER" >"$WORK/.env"
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight)
rm -f "$WORK/.env"
expect "(c2) the port from an export line of .env: exit code" "$rc" 1
expect "(c2) the port from an export line of .env: lines on stdout and stderr" "$nout $nerr" "0 1"
expect "(c2) the port from an export line of .env: the line" "$line" \
  "preflight: port $OTHER on 127.0.0.1 is in use by another program: set CONTRAST_WEB_PORT in .env to a free port, or stop that program"
kill "$LISTENER" 2>/dev/null; wait "$LISTENER" 2>/dev/null; LISTENER=""

# ---------------------------------------------------------------- (d)
{ read -r rc; read -r nout; read -r nerr; read -r line; } < <(preflight DOCKER_HOST=unix:///nonexistent.sock CONTRAST_WEB_PORT="$OTHER")
expect "(d) no Docker daemon: exit code" "$rc" 1
expect "(d) no Docker daemon: lines on stdout and stderr" "$nout $nerr" "0 1"
expect "(d) no Docker daemon: the line" "$line" \
  "preflight: Docker is not running: start Docker Desktop or the Docker service, then run this again; in WSL, with Docker Desktop running, switch on its WSL integration for this distribution (Settings, Resources, WSL integration)"

finish
