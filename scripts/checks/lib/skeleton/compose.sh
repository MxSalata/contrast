#!/usr/bin/env bash
# The check of the images and the Compose file. Run from a checkout on a machine with Docker and Compose:
#   bash scripts/checks/lib/skeleton/compose.sh
#  (a) docker compose config resolves, with the four services, the project name contrast and the two named volumes. Our
#      two images are named mxsalata/contrast and mxsalata/contrast-gateway, each tagged with the module's version from
#      module.xml, and contrast-init runs the image of contrast, so no image of another project called contrast or
#      contrast-gateway can be started in their place.
#  (b) The contest's data files are put in data/dataset by the repository's fetcher, as the image build would download
#      them, so the image's files and its digest can be worked out from the checkout. Both images build.
#  (c) docker compose up -d starts the four services: contrast-init has run and exited 0, contrast, gateway and weather run.
#  (d) /durable is owned by 51773 with mode 750, and the instance's data directory moves onto it. /gateway-secret is owned
#      by 51773 with mode 700, writable for the instance and mounted read-only on the gateway.
#  (e) Only the gateway publishes a port, on CONTRAST_BIND_ADDRESS and CONTRAST_WEB_PORT; no container has a bind mount.
#  (f) The image holds nothing of the repository outside its named list, and the gateway image only its two settings files
#      and its start script. No script in either image holds a carriage return, whatever line endings the checkout has.
#      The image holds the record of what it was built from (skeleton/built-from.sh checks what it says).
#      The image holds the digest of its application folder, written at build time, which the start script computes
#      again to the same value in a container of the image, and which is the digest worked out from the checkout's own
#      files of the named list (so it covers the whole folder, not only the classes).
#  (g) No secret in either image: two canary values set as CONTRAST_ADMIN_PASSWORD and CONTRAST_AI_KEY for the build and
#      the start appear in no image's history or configuration, and in the container only as those two variables.
#  (h) Through the gateway, as the instance reaches it, the bare address and the bare folder answer 302 to
#      /contrast/index.html, and the page itself and the API paths are passed on without a redirect; the page is
#      served as UTF-8 and with Cache-Control no-cache.
#  (i) The first-start runner's progress lines reach the container's output as each stage ends, not all at once when the
#      runner ends.
# The stack runs as its own Compose project (COMPOSE_PROJECT_NAME, or a fresh name) on CONTRAST_CHECKS_PORT (18080) and is
# removed with its volumes at the end. Our two images stay for the next run. On a machine that
# other stacks share, CONTRAST_CHECKS_COMPOSE_EXTRA names a Compose file laid over ours (for example one that gives the two
# images other names); the checks read every name from the resolved configuration.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then bad "Docker is not here or not running"; finish; fi
docker compose version >/dev/null 2>&1 || { bad "docker compose is not here"; finish; }

PROJECT=${COMPOSE_PROJECT_NAME:-contrast-checks-compose-$$}
export CONTRAST_WEB_PORT=${CONTRAST_CHECKS_PORT:-18080}
export CONTRAST_BIND_ADDRESS=127.0.0.1
# Canary values: random, made here, never printed.
CANARY_ADMIN=canary$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
CANARY_AI=canary$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
export CONTRAST_ADMIN_PASSWORD=$CANARY_ADMIN CONTRAST_AI_KEY=$CANARY_AI

WORK=$(mktemp -d)
LOG="$WORK/compose.log"
EXTRA=${CONTRAST_CHECKS_COMPOSE_EXTRA:-}
compose() { docker compose -p "$PROJECT" -f "$ROOT/docker-compose.yml" ${EXTRA:+-f "$EXTRA"} "$@"; }
cleanup() {
  compose down -v --remove-orphans >>"$LOG" 2>&1
  if [ "$FAILS" -gt 0 ] && [ -s "$LOG" ]; then echo "last lines of the Compose log:"; tail -15 "$LOG"; fi
  rm -rf -- "${WORK:?}"
}
trap cleanup EXIT
echo "project $PROJECT, port $CONTRAST_WEB_PORT"

# ---------------------------------------------------------------- (a)
if compose config -q >>"$LOG" 2>&1; then ok "(a) docker compose config resolves"
else bad "(a) docker compose config does not resolve"; finish; fi
expect "(a) the services" "$(compose config --services | sort | tr '\n' ' ' | sed 's/ $//')" "contrast contrast-init gateway weather"
# Files read from the tree drop a carriage return at each line's end, so a CRLF checkout reads as an LF one.
expect "(a) the project name in the file" "$(awk '/^name:/ { sub(/\r$/, ""); print $2 }' "$ROOT/docker-compose.yml")" "contrast"
expect "(a) the named volumes" "$(compose config --volumes | sort | tr '\n' ' ' | sed 's/ $//')" \
  "contrast-durable contrast-gateway-secret"
# The names as the file itself gives them, without a file laid over it.
file_image() {  # SERVICE: the image line of that service in docker-compose.yml
  awk -v s="$1" '/^[^ ]/ { top = $0 } top == "services:" && /^  [^ ]/ { svc = $1; sub(/:$/, "", svc) }
    top == "services:" && svc == s && /^    image: / { v = $2; sub(/\r$/, "", v); print v; exit }' "$ROOT/docker-compose.yml"
}
VERSION=$(sed -n 's/.*<Version>\([^<]*\)<\/Version>.*/\1/p' "$ROOT/module.xml" | head -1)
expect "(a) the image of contrast in the file" "$(file_image contrast)" "mxsalata/contrast:$VERSION"
expect "(a) the image of contrast-init in the file, the same" "$(file_image contrast-init)" "mxsalata/contrast:$VERSION"
expect "(a) the image of gateway in the file" "$(file_image gateway)" "mxsalata/contrast-gateway:$VERSION"

# ---------------------------------------------------------------- (b)
missing=""
for f in module.xml scripts/first-start.sh; do [ -f "$ROOT/$f" ] || missing="$missing $f"; done
if [ -n "$missing" ]; then bad "(b) the image copies files the tree does not have yet:$missing"; finish; fi
if python3 -I "$ROOT/python/contrast_dataset/fetch.py" "$ROOT/data/dataset" --route hand >>"$LOG" 2>&1; then
  ok "(b) the contest's data files are in data/dataset"
else
  bad "(b) the contest's data files could not be put in data/dataset (python3 and the fetcher's lines in the log)"; finish
fi
if compose build -q >>"$LOG" 2>&1; then ok "(b) both images build"; else bad "(b) docker compose build failed"; finish; fi
image_of() {  # SERVICE: its image as the resolved configuration names it, read from the services block
  compose config 2>/dev/null | awk -v s="$1" '
    /^[^ ]/ { top = $0 }
    top == "services:" && /^  [^ ]/ { svc = $1; sub(/:$/, "", svc) }
    top == "services:" && svc == s && /^    image: / { v = $2; gsub(/"/, "", v); print v; exit }'
}
IMG=$(image_of contrast)
GW=$(image_of gateway)
# Without both names every later step would look at the wrong images, so the check stops here.
if [ -z "$IMG" ] || [ -z "$GW" ]; then bad "(b) the images of contrast and gateway cannot be read from the resolved file"; finish; fi
docker image inspect "$IMG" >/dev/null 2>&1 && ok "(b) image $IMG is there" || bad "(b) image $IMG is not there"
docker image inspect "$GW" >/dev/null 2>&1 && ok "(b) image $GW is there" || bad "(b) image $GW is not there"

# ---------------------------------------------------------------- (c)
if compose up -d >>"$LOG" 2>&1; then ok "(c) docker compose up -d"; else bad "(c) docker compose up -d failed"; fi
state() { docker inspect -f '{{.State.Status}} {{.State.ExitCode}}' "$(compose ps -a -q "$1")" 2>/dev/null; }
expect "(c) contrast-init" "$(state contrast-init)" "exited 0"
expect "(c) contrast" "$(state contrast)" "running 0"
expect "(c) gateway" "$(state gateway)" "running 0"
expect "(c) weather" "$(state weather)" "running 0"

# ---------------------------------------------------------------- (d)
expect "(d) /durable owner and mode" "$(compose exec -T contrast stat -c '%u:%g %a' /durable 2>/dev/null)" "51773:51773 750"
# IRIS moves its data directory onto the volume as it starts: wait up to 120 s for it.
t=0; on=""
while [ "$t" -lt 120 ]; do
  on=$(compose exec -T contrast sh -c 'test -f /durable/iris/iris.cpf && echo yes' 2>/dev/null)
  [ "$on" = yes ] && break
  sleep 2; t=$((t + 2))
done
expect "(d) the instance's data directory is on the volume" "$on" "yes"
expect "(d) /gateway-secret owner and mode" "$(compose exec -T contrast stat -c '%u:%g %a' /gateway-secret 2>/dev/null)" \
  "51773:51773 700"
mounts() {  # SERVICE: each mount as destination:rw|ro
  docker inspect -f '{{range .Mounts}}{{.Destination}}:{{if .RW}}rw{{else}}ro{{end}} {{end}}' "$(compose ps -a -q "$1")" \
    2>/dev/null | tr ' ' '\n' | grep . | sort | tr '\n' ' ' | sed 's/ $//'
}
expect "(d) the volumes of contrast" "$(mounts contrast)" "/durable:rw /gateway-secret:rw"
expect "(d) the volumes of gateway" "$(mounts gateway)" "/gateway-secret:ro"

# ---------------------------------------------------------------- (e)
published() {
  docker inspect -f '{{range $p, $b := .NetworkSettings.Ports}}{{range $b}}{{.HostIp}}:{{.HostPort}}->{{$p}} {{end}}{{end}}' \
    "$(compose ps -a -q "$1")" 2>/dev/null | sed 's/ $//'
}
expect "(e) ports published by contrast-init" "$(published contrast-init)" ""
expect "(e) ports published by contrast" "$(published contrast)" ""
expect "(e) ports published by gateway" "$(published gateway)" "127.0.0.1:$CONTRAST_WEB_PORT->80/tcp"
expect "(e) ports published by weather" "$(published weather)" ""
binds=$(for s in contrast-init contrast gateway weather; do
  docker inspect -f '{{range .Mounts}}{{.Type}} {{end}}' "$(compose ps -a -q "$s")" 2>/dev/null; done | tr ' ' '\n' | grep -vc '^volume$\|^$')
expect "(e) mounts that are not named volumes" "$binds" 0

# ---------------------------------------------------------------- (f)
# What the build context holds of the named list, as .dockerignore leaves it, against what the image holds.
want="$WORK/want" got="$WORK/got"
( cd "$ROOT" && {
    find module.xml src preload late python/contrast_engine python/contrast_dataset web/dist data config/kpi docs/api/openapi.yaml vendor/ipm tests/core -type f \
      ! -path '*/__pycache__/*' ! -name '*.pyc' | sed 's|^|/opt/contrast/app/|'
    find scripts/first-start.sh scripts/stages -type f | sed 's|^scripts/|/opt/contrast/scripts/|'
    echo /opt/contrast/build-digest
    echo /opt/contrast/built-from.json
  } | sort ) >"$want"
docker run --rm --entrypoint find "$IMG" /opt/contrast -type f 2>/dev/null | sort >"$got"
expect "(f) files under /opt/contrast that are not in the named list" "$(comm -13 "$want" "$got" | wc -l | tr -d ' ')" 0
expect "(f) files of the named list missing from the image" "$(comm -23 "$want" "$got" | wc -l | tr -d ' ')" 0
comm -3 "$want" "$got" | head -5 | sed 's/^/      /'
expect "(f) files under /durable in the image" "$(docker run --rm --entrypoint find "$IMG" /durable -mindepth 1 2>/dev/null | wc -l | tr -d ' ')" 0
# Our build steps are the history lines above the product image's: only COPY, the RUN that makes the folders, the RUN
# that fetches the contest's data files, the RUN that gives the scripts LF endings, the RUN that writes the digest, the
# RUN that writes what the image was built from, USER, CMD and ARG.
BASE=${CONTRAST_IMAGE:-$(sed -n 's/^ARG CONTRAST_IMAGE=//p' "$ROOT/Dockerfile" | tr -d '\r')}
own_steps() {  # IMAGE BASE: the history lines IMAGE has above BASE, newest first
  local nb ni
  nb=$(docker history -q "$2" 2>/dev/null | wc -l | tr -d ' ')
  ni=$(docker history -q "$1" 2>/dev/null | wc -l | tr -d ' ')
  [ "$nb" -gt 0 ] && [ "$ni" -gt "$nb" ] || return 1
  docker history --no-trunc --format '{{.CreatedBy}}' "$1" | head -n $((ni - nb))
}
if own_steps "$IMG" "$BASE" >"$WORK/steps"; then
  other=$(grep -cv -e '^COPY ' -e '^RUN .*mkdir -p /durable /opt/contrast/app /opt/contrast/scripts' \
    -e '^RUN .*contrast_dataset/fetch.py /opt/contrast/app/data/dataset' \
    -e "^RUN .*grep -rlZ .* /opt/contrast/scripts | xargs -0r sed -i 's/.r\$//'" \
    -e '^RUN .*/opt/contrast/scripts/first-start.sh --digest >/opt/contrast/build-digest' \
    -e '^RUN .*/opt/contrast/scripts/first-start.sh --built-from /tmp/contrast-checkout >/opt/contrast/built-from.json' \
    -e '^USER ' -e '^CMD ' -e '^ARG ' "$WORK/steps")
  expect "(f) our build steps other than COPY, the five RUN, USER, CMD and ARG ($(wc -l <"$WORK/steps" | tr -d ' ') steps)" "$other" 0
else
  bad "(f) the history of $IMG above $BASE cannot be read"
fi
expect "(f) the gateway image's own files" \
  "$(docker run --rm --entrypoint find "$GW" /opt/contrast-gateway -type f 2>/dev/null | sort | tr '\n' ' ' | sed 's/ $//')" \
  "/opt/contrast-gateway/CSP.conf /opt/contrast-gateway/CSP.ini /opt/contrast-gateway/start.sh"
# Counts the files under the folder given as $0 that hold a carriage return.
cr='n=0; for f in $(find "$0" -type f); do grep -q "$(printf "\r")" "$f" && n=$((n + 1)); done; echo $n'
expect "(f) files under /opt/contrast/scripts holding a carriage return" \
  "$(docker run --rm --entrypoint sh "$IMG" -c "$cr" /opt/contrast/scripts 2>/dev/null)" 0
expect "(f) files under /opt/contrast-gateway holding a carriage return" \
  "$(docker run --rm --entrypoint sh "$GW" -c "$cr" /opt/contrast-gateway 2>/dev/null)" 0
built=$(docker run --rm --entrypoint cat "$IMG" /opt/contrast/build-digest 2>/dev/null)
case $built in
  *[!0-9a-f]*|"") bad "(f) the build's digest in the image is not 64 hexadecimal digits: [$built]" ;;
  *) [ ${#built} = 64 ] && ok "(f) the build's digest in the image: $built" || bad "(f) the build's digest has ${#built} digits, not 64" ;;
esac
expect "(f) the digest computed again in a container of the image" \
  "$(docker run --rm -u irisowner --entrypoint /opt/contrast/scripts/first-start.sh "$IMG" --digest 2>/dev/null)" "$built"
# Worked out here from the checkout's own files of the named list, as the image holds them, so a digest that covered only
# part of the application's folder would differ.
fromtree=$(cd "$ROOT" && find module.xml src preload late python/contrast_engine python/contrast_dataset web/dist data config/kpi docs/api/openapi.yaml vendor/ipm tests/core -type f \
  ! -path '*/__pycache__/*' ! -name '*.pyc' -print0 2>/dev/null | sed -z 's|^|./|' | LC_ALL=C sort -z | xargs -0r sha256sum |
  sha256sum | cut -c1-64)
expect "(f) the build's digest against one worked out from the checkout's files of the named list" "$built" "$fromtree"
expect "(f) the start script's owner and mode" \
  "$(docker run --rm --entrypoint stat "$IMG" -c '%U %a' /opt/contrast/scripts/first-start.sh 2>/dev/null)" "irisowner 755"

# ---------------------------------------------------------------- (g)
for i in "$IMG" "$GW"; do
  n=$( { docker history --no-trunc --format '{{.CreatedBy}}' "$i"; docker image inspect "$i"; } 2>/dev/null |
    grep -c -e "$CANARY_ADMIN" -e "$CANARY_AI")
  expect "(g) canary values in the history and configuration of $i" "$n" 0
done
GBASE=${CONTRAST_GATEWAY_IMAGE:-$(sed -n 's/^ARG CONTRAST_GATEWAY_IMAGE=//p' "$ROOT/config/gateway/Dockerfile" | tr -d '\r')}
for pair in "$IMG $BASE" "$GW $GBASE"; do
  set -- $pair
  if own_steps "$1" "$2" >"$WORK/steps"; then
    expect "(g) our build steps of $1 that name a password, secret, token or key" \
      "$(grep -ciE 'password|secret|token|_KEY=' "$WORK/steps")" 0
  else
    bad "(g) the history of $1 above $2 cannot be read"
  fi
done
cid=$(compose ps -a -q contrast)
envs=$(docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$cid" 2>/dev/null)
expect "(g) the container's variables holding a canary" \
  "$(printf '%s\n' "$envs" | grep -e "$CANARY_ADMIN" -e "$CANARY_AI" | cut -d= -f1 | sort | tr '\n' ' ' | sed 's/ $//')" \
  "CONTRAST_ADMIN_PASSWORD CONTRAST_AI_KEY"
n=$(docker inspect "$cid" 2>/dev/null | grep -c -e "$CANARY_ADMIN" -e "$CANARY_AI")
expect "(g) places in the container's configuration holding a canary" "$n" 2
for s in contrast-init gateway; do
  n=$(docker inspect "$(compose ps -a -q "$s")" 2>/dev/null | grep -c -e "$CANARY_ADMIN" -e "$CANARY_AI")
  expect "(g) canary values in the configuration of $s" "$n" 0
done

# ---------------------------------------------------------------- (h)
answer() {  # PATH: the status code and the Location the gateway gives for PATH, without following a redirect
  compose exec -T contrast sh -c 'wget -S -O /dev/null --max-redirect=0 "http://gateway$0" 2>&1' "$1" 2>/dev/null |
    awk '/^  HTTP\// { code = $2 } /^  Location: / { loc = $2 } END { sub(/\r$/, "", loc); print code, loc }' |
    sed 's/ $//'
}
# The gateway starts once the instance has given its account a password: wait up to 120 s for its first answer.
t=0; a=""
while [ "$t" -lt 120 ]; do
  a=$(answer /)
  [ -n "$a" ] && break
  sleep 2; t=$((t + 2))
done
for p in / /contrast /contrast/; do
  [ "$p" = / ] || a=$(answer "$p")
  expect "(h) GET $p through the gateway" "$a" "302 http://gateway/contrast/index.html"
done
for p in /contrast/index.html /contrast/api/v1/health/live; do
  loc=$(answer "$p" | awk '{ print ($1 == "" ? "no answer" : ($2 == "" ? "no redirect" : "redirect to " $2)) }')
  expect "(h) GET $p through the gateway" "$loc" "no redirect"
done
header() {  # PATH NAME: the value of the header NAME in the gateway's answer to PATH
  compose exec -T contrast sh -c 'wget -S -O /dev/null "http://gateway$0" 2>&1' "$1" 2>/dev/null |
    awk -v n="$2" 'BEGIN { n = tolower(n) } { line = $0; sub(/^  /, "", line); i = index(line, ":")
      if (i && tolower(substr(line, 1, i - 1)) == n) { v = substr(line, i + 1); sub(/^ +/, "", v); sub(/\r$/, "", v); print v } }' | tail -1
}
# The page is served once stage code has made its web application; until then the instance answers an error page of its
# own. Wait up to 300 s for the page's 200 before its headers are read.
t=0
while [ "$t" -lt 300 ] && [ "$(answer /contrast/index.html | cut -d' ' -f1)" != 200 ]; do sleep 3; t=$((t + 3)); done
expect "(h) GET /contrast/index.html through the gateway, once stage code is done" "$(answer /contrast/index.html | cut -d' ' -f1)" 200
expect "(h) the page is served as UTF-8" "$(header /contrast/index.html Content-Type)" "text/html; charset=utf-8"
expect "(h) the page is not cached" "$(header /contrast/index.html Cache-Control)" "no-cache"

# ---------------------------------------------------------------- (i)
# Each progress line says how long its stage took, in whole seconds. Written as the stage ends, a line is stamped by
# Docker at least that long after the line before it, less a second for the rounding; held back to the runner's end,
# every line carries the same stamp. So the lines after the first must be stamped apart by at least the seconds they
# report, less one per line. That can be told once those seconds, less one per line, come to 2 or more: wait up to 300 s
# for it, or for a stage that failed, which ends the runner.
progress() {  # each progress line as: Docker's stamp in seconds of the day, the stage's seconds, its name, its state
  docker logs -t "$cid" 2>&1 | awk '
    match($0, /contrast stage [a-z_]+ [a-z]+ [0-9]+s/) {
      split(substr($1, 12), t, ":"); s = t[1] * 3600 + t[2] * 60 + t[3]
      split(substr($0, RSTART, RLENGTH), f, " "); sub(/s$/, "", f[5]); print s, f[5], f[3], f[4] }'
}
timing() {  # reads progress(); prints: lines, seconds reported after the first less one per line, stamps apart, failed
  awk 'NR == 1 { t0 = $1; if ($4 == "failed") f = 1; next }
       { if ($1 < t0) $1 += 86400; c += $2 - 1; gap = $1 - t0; if ($4 == "failed") f = 1 }
       END { printf "%d %d %.1f %d\n", NR, c, gap, f }'
}
t=0
while :; do
  read -r lines need gap failed <<EOF
$(progress | timing)
EOF
  { [ "$need" -ge 2 ] || [ "$failed" = 1 ] || [ "$t" -ge 300 ]; } && break
  sleep 3; t=$((t + 3))
done
if [ "$lines" -lt 2 ] || [ "$need" -lt 2 ]; then
  bad "(i) the progress lines cannot be timed: $lines lines, $need s reported after the first less one per line"
elif awk -v g="$gap" -v n="$need" 'BEGIN { exit !(g >= n) }'; then
  ok "(i) the progress lines reach the log as written: $lines lines, the last stamped ${gap} s after the first (at least $need s)"
else
  bad "(i) the progress lines reach the log together: $lines lines, the last stamped ${gap} s after the first, want at least $need s"
fi
progress | sed 's/^/      /'

finish
