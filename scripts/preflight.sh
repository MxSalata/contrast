#!/usr/bin/env bash
# Checks the machine before the first start, so a failure is explained before it happens. Run it alone, then start:
#   ./scripts/preflight.sh
#   docker compose up -d --wait
# A check that fails prints one line saying what is wrong and the one thing to do, and the script exits 1. A check
# that warns prints one line and the script goes on. When nothing fails it prints one line and exits 0. It reads no
# secret: from .env it reads the values of CONTRAST_WEB_PORT, CONTRAST_BIND_ADDRESS and COMPOSE_FILE alone, and of every
# other line only the name before the "=".
#
# The checks:
#   1. Docker is installed, running, and this user may use it.
#   2. Docker Compose is v2.24 or later.
#   3. Docker has the 4 GB of memory recommended (a warning under 3.5 GiB, a failure under 2 GiB).
#   4. The disk that holds Docker's data has 12 GB free or more (a warning from 8 GB, a failure under 8 GB). It is not
#      checked when that disk is inside Docker Desktop's own virtual machine or on another machine.
#   5. The web port is free, or held by this project's own gateway (Contrast is already running, unless Compose reports
#      its instance as restarting or stopped).
#   6. The machine is x86-64 (anything else is a warning).
#   7. Every CONTRAST_ name in .env is a setting that .env.example lists, commented out or not (a warning for one that
#      is not).
#   8. Docker has no more CPUs than the Community Edition's licence allows (20), or COMPOSE_FILE (the environment or
#      .env) names the override docker-compose.cores.yml beside another file, joined by ":" or, on Windows, ";", which
#      holds the instance to the first 20 CPUs. Above 20 without it the check fails and names the override, because the
#      instance stops at its start: on a host where Docker had 24 CPUs it logged "Too many Cores (24) for InterSystems
#      IRIS License." and shut down, and held to 20 it started. The override named alone fails too.
# They run in the order 1, 2, 5, 3, 4, 8, 6, 7: the port check asks Compose, and when Contrast is already running the
# memory, disk and CPUs it already holds are not counted again, so 3, 4 and 8 are skipped. While our gateway holds the
# port but the instance is not healthy, 8 still runs: an instance refused for its CPUs keeps restarting behind a
# gateway that answers, and is not running. An instance that Compose reports as restarting, or as stopped, fails with
# one line that names its log (between two restarts Compose may report it as starting, which is not caught).
set -u

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

fail() {
  echo "preflight: $1" >&2
  exit 1
}

warn() {
  echo "preflight: warning: $1" >&2
}

# The CPUs the Community Edition's licence allows: its key reads "Licensed Cores=20".
CORES=20

# The value of a setting as Compose sees it: the environment when it is set and not empty, else that one name from .env
# beside docker-compose.yml, else the default. A line may start with "export ", as Compose allows. Only the lines that
# set that name are read, so no other value of .env (a secret's above all) ever enters the script.
setting() {
  local name=$1 default=$2 value=${!1:-} line
  if [ -z "$value" ] && [ -f "$ROOT/.env" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      line=${line%$'\r'}
      [[ $line =~ ^[[:space:]]*(export[[:space:]]+)?${name}[[:space:]]*=(.*)$ ]] || continue
      value=${BASH_REMATCH[2]}
      value=${value#"${value%%[![:space:]]*}"}
      if [[ $value =~ ^\"(.*)\"[[:space:]]*(#.*)?$ ]] || [[ $value =~ ^\'(.*)\'[[:space:]]*(#.*)?$ ]]; then
        value=${BASH_REMATCH[1]}
      else
        value=${value%%[[:space:]]#*}
        value=${value%"${value##*[![:space:]]}"}
      fi
    done < <(grep -E "^[[:space:]]*(export[[:space:]]+)?${name}[[:space:]]*=" "$ROOT/.env")
  fi
  printf '%s' "${value:-$default}"
}

# A whole number of tenths written with one decimal: 39 is 3.9.
tenths() {
  printf '%s.%s' "$(($1 / 10))" "$(($1 % 10))"
}

# 1. Docker answers. When it does not, the client's own error tells a daemon that is not running from one this user may
# not reach.
command -v docker >/dev/null 2>&1 ||
  fail "Docker is not installed: install Docker Desktop or Docker Engine, then run this again"
docker_version=$(docker version --format '{{.Server.Version}}' 2>/dev/null) || docker_version=""
if [ -z "$docker_version" ]; then
  docker_error=$(docker version 2>&1 >/dev/null)
  case $docker_error in
    *"permission denied"* | *"Permission denied"*)
      fail "Docker is running but this user may not use it: add the user to the docker group (sudo usermod -aG docker \$USER), sign out and in again, then run this again"
      ;;
  esac
  fail "Docker is not running: start Docker Desktop or the Docker service, then run this again; in WSL, with Docker Desktop running, switch on its WSL integration for this distribution (Settings, Resources, WSL integration)"
fi

# 2. Docker Compose v2.24 or later.
compose_version=$(docker compose version --short 2>/dev/null) || compose_version=""
compose_version=${compose_version#v}
[ -n "$compose_version" ] || fail "Docker Compose v2 is not installed: install Docker Compose v2.24 or later (docker compose version)"
IFS=. read -r major minor _ <<<"$compose_version"
if ! [[ $major =~ ^[0-9]+$ && $minor =~ ^[0-9]+$ ]] || [ "$major" -lt 2 ] || { [ "$major" -eq 2 ] && [ "$minor" -lt 24 ]; }; then
  fail "Docker Compose $compose_version is too old: install v2.24 or later"
fi

# 5. The web port.
port=$(setting CONTRAST_WEB_PORT 8080)
address=$(setting CONTRAST_BIND_ADDRESS 127.0.0.1)
[[ $port =~ ^[0-9]+$ ]] && [ "$port" -ge 1 ] && [ "$port" -le 65535 ] ||
  fail "CONTRAST_WEB_PORT is $port, not a port number: set it in .env to a free port such as 8080"
probe=$address
case $probe in 0.0.0.0 | "" | "*") probe=127.0.0.1 ;; "::" | "[::]") probe=::1 ;; esac
# A connection that is accepted means the port is taken, and one that is refused means it is free. It is given five
# seconds where `timeout` exists, so an address that does not answer cannot hold the check for the system's connect
# timeout; an address of this machine always answers, so no answer at all means the address is not one. Windows takes
# about two seconds to refuse a connection to a closed port of its own, so a shorter limit there reads a free port as
# an address that is not this machine's. GNU timeout
# reports that as 124 and BusyBox's as 143 (its command ended by a signal); the braces keep the shell's own notice of
# that signal off the screen.
in_use() {
  if command -v timeout >/dev/null 2>&1; then
    { timeout 5 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$1" "$2"; } 2>/dev/null
  else
    (exec 3<>"/dev/tcp/$1/$2") 2>/dev/null
  fi
}
in_use "$probe" "$port"
probed=$?
[ "$probed" -ne 124 ] && [ "$probed" -ne 143 ] ||
  fail "CONTRAST_BIND_ADDRESS $address is not an address of this machine: set it in .env to 127.0.0.1 or 0.0.0.0"
running=0
if [ "$probed" -eq 0 ]; then
  published=$(cd "$ROOT" && docker compose port gateway 80 2>/dev/null | tail -1)
  case $published in
    "$address:$port" | "0.0.0.0:$port" | "[::]:$port" | ":::$port") running=1 ;;
    *) fail "port $port on $address is in use by another program: set CONTRAST_WEB_PORT in .env to a free port, or stop that program" ;;
  esac
fi
# While our gateway holds the port, the instance's own state and health as Compose sees them, such as "running|healthy"
# or "restarting|starting"; empty when Compose does not say.
instance="" health=""
if [ "$running" -eq 1 ]; then
  state=$(cd "$ROOT" && docker compose ps --all --format '{{.State}}|{{.Health}}' contrast 2>/dev/null | tail -1)
  IFS='|' read -r instance health <<<"$state"
fi

# What Docker says of itself, in one call: its memory in bytes, its CPUs, the machine's architecture, its operating
# system (to tell Docker Desktop) and where it keeps its data. The data directory comes last, as it is the one that may
# hold a "|".
info=$(docker info --format '{{.MemTotal}}|{{.NCPU}}|{{.Architecture}}|{{.OperatingSystem}}|{{.DockerRootDir}}' 2>/dev/null) || info=""
IFS='|' read -r memory cpus arch system data_root <<<"$info"
[[ ${memory:-} =~ ^[0-9]+$ ]] && [ -n "${arch:-}" ] ||
  fail "Docker did not say how much memory it has (docker info): restart Docker Desktop or the Docker service, then run this again"

if [ "$running" -eq 0 ]; then
  # 3. Memory. Amounts are cut, never rounded up, to one decimal, so a figure under a limit never reads as the limit.
  # Docker Desktop set to 4 GB reports about 3.8 GiB, so the warning starts under 3.5 GiB.
  gib=$(tenths $((memory * 10 / 1073741824)))
  [ "$memory" -ge 2147483648 ] ||
    fail "Docker has $gib GiB of memory, under the 2 GiB Contrast needs: give Docker 4 GB of memory or more (Docker Desktop: Settings, Resources), then run this again"
  [ "$memory" -ge 3758096384 ] ||
    warn "Docker has $gib GiB of memory; 4 GB of memory for Docker is recommended, and the first start may be slow"

  # 4. Disk, in GB of 10^9 bytes, read with df on the directory where Docker keeps its data. Docker Desktop keeps it
  # inside its own virtual machine, and a Docker reached over the network keeps it on another machine; this machine
  # cannot read either, so then the disk is not checked.
  disk="disk not checked"
  case $system/${DOCKER_HOST:-} in
    *"Docker Desktop"*/* | */tcp://* | */ssh://*) ;;
    *)
      if [ -d "$data_root" ]; then
        free_kib=$(df -Pk "$data_root" 2>/dev/null | awk 'NR == 2 { print $4 }')
        if [[ $free_kib =~ ^[0-9]+$ ]]; then
          gb=$(tenths $((free_kib * 1024 / 100000000)))
          [ "$((free_kib * 1024))" -ge 8000000000 ] ||
            fail "$gb GB free where Docker keeps its data ($data_root), under the 8 GB needed: free some space, then run this again"
          [ "$((free_kib * 1024))" -ge 12000000000 ] ||
            warn "$gb GB free where Docker keeps its data; 12 GB or more is recommended"
          disk="$gb GB free"
        fi
      fi
      ;;
  esac

fi

# 8. CPUs, as Docker counts them: the host's with Docker Engine, its virtual machine's with Docker Desktop. The
# override is never the default, because a fixed set of 20 CPUs cannot start on a host with fewer. Compose reads
# COMPOSE_FILE from the environment or from .env, so a start that names the override there passes, with the files
# joined by ":" or, on Windows, by ";". The override alone holds no service of its own, so another file must be named.
# Skipped while our gateway holds the port and the instance is healthy, which it never is when refused for its CPUs.
if { [ "$running" -eq 0 ] || [ "$health" != healthy ]; } && [[ ${cpus:-} =~ ^[0-9]+$ ]] && [ "$cpus" -gt "$CORES" ]; then
  compose_file=$(setting COMPOSE_FILE "")
  case $compose_file in
    *docker-compose.cores.yml*)
      others=0
      IFS=':;' read -r -a files <<<"$compose_file"
      for file in "${files[@]}"; do
        case $file in
          *docker-compose.cores.yml) ;;
          *.yml | *.yaml) others=$((others + 1)) ;;
        esac
      done
      [ "$others" -gt 0 ] ||
        fail "COMPOSE_FILE names docker-compose.cores.yml alone, and both files are needed: put COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml in .env (on Windows, COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml), then run this again"
      ;;
    *) fail "Docker has $cpus CPUs and the Community Edition's licence allows $CORES, so the instance would stop at its start: start with docker compose -f docker-compose.yml -f docker-compose.cores.yml up -d --wait, which gives the instance $CORES of them, or put COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml in .env (on Windows, COMPOSE_FILE=docker-compose.yml;docker-compose.cores.yml), then run this again" ;;
  esac
fi

# 6. The architecture.
[ "$arch" = x86_64 ] ||
  warn "this machine is $arch: starts are tested natively on x86-64; on arm64 a whole start has run only under emulation"

# 7. The names in .env. The settings are the names of the "NAME=" lines of .env.example, with or without the "#" in
# front, so a setting someone has uncommented there is still known; of .env only the name before each "=" is read,
# never what follows it.
if [ -f "$ROOT/.env" ]; then
  if [ -f "$ROOT/.env.example" ]; then
    known=" $(sed -n 's/^[[:space:]]*#\{0,1\}[[:space:]]*\(CONTRAST_[A-Za-z0-9_]*\)=.*/\1/p' "$ROOT/.env.example" | tr '\n' ' ') "
    warned=" "
    for name in $(sed -n 's/^[[:space:]]*\(export[[:space:]][[:space:]]*\)\{0,1\}\(CONTRAST_[A-Za-z0-9_]*\)[[:space:]]*=.*/\2/p' "$ROOT/.env"); do
      case $known$warned in
        *" $name "*) ;;
        *)
          warn ".env sets $name, which is not a Contrast setting: check its spelling against .env.example"
          warned="$warned$name "
          ;;
      esac
    done
  else
    warn ".env.example is missing, so the names in .env were not checked"
  fi
fi

if [ "$running" -eq 1 ]; then
  case $instance in
    restarting) fail "Contrast's gateway holds port $port on $address, but its instance keeps restarting: read why with docker compose logs contrast, then start again with docker compose up -d --wait" ;;
    exited | dead) fail "Contrast's gateway holds port $port on $address, but its instance has stopped: read why with docker compose logs contrast, then start again with docker compose up -d --wait" ;;
  esac
  echo "Contrast is already running on $address:$port"
  exit 0
fi
echo "preflight passed: Docker $docker_version, Compose $compose_version, port $port on $address is free, $gib GiB of memory, $disk, $arch"
exit 0
