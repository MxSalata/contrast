#!/usr/bin/env bash
# The check that every start runs the tree it is started from. Run from a checkout on a machine with Docker, once the
# two base images are on it (docker compose build pulls them):
#   bash scripts/checks/lib/skeleton/rebuild.sh
# It works inside a Docker-in-Docker container of its own, so the images it builds there take the names the Compose
# file gives them without touching an image of this machine. The two base images and a copy of the tree's files are
# copied in, and two images of another project are tagged there with the names a project called contrast would give
# its own, contrast:latest and contrast-gateway:latest. Then, once on Compose 2.24.7 (the oldest the preflight
# accepts, downloaded and run only when its SHA-256 matches) and once on the container's own Compose, each time on
# empty volumes and with the plain start line docker compose up -d --wait:
#  (a) The tree's Compose file builds each of its images at every start (pull_policy build on its four services), and
#      the line comes up healthy. Every container runs our own named images, never the other project's.
#  (b) With the pull policy set to never in a copy of the file, after a change to the page and to the gateway's settings,
#      the same start keeps running the old build. This is what the policy prevents, and shows that the check can tell.
#  (c) With the tree's own file, the line builds again and every service runs the changed build: the instance's and the
#      gateway's containers hold the changed files, and contrast-init's container was made from the new image. The
#      change is outside the classes (the page), and stage code runs again for it, its line saying the build changed.
#  (d) The line again with nothing changed comes up healthy on the same files, and stage code is skipped; a note says
#      whether the containers were kept or made again (Docker's containerd image store gives every build a new image,
#      even from cached layers).
#  (e) With the network off (the disconnect checked, and a test that reaches both registries before it reaches neither
#      after it): after docker compose down the line comes up healthy again, and after a change to one source file it
#      comes up running the changed build, stage code run again for it. Then the network is back on and both registries
#      answer again. The Docker inside takes the networks it makes from INNER_POOL (10.213.0.0/16), apart from this
#      machine's own pools: offline, the route of the container's own network is gone, and a network made then from the
#      same pools could take its subnet, so that connecting it again fails ("conflicts with existing route"). A container
#      network inside INNER_POOL is a failure before any step.
#  (f) A setting changed in .env reaches the instance with the same plain line: its container's environment holds the
#      new value, and the readiness answer, asked through the gateway, reads it (CONTRAST_AI_MODE set to rules gives
#      the AI mode's reason switched_off where it was no_key).
#  (g) An update on an installation that is already done, as after git pull: one class changed, and the plain line
#      runs stage code again (its line says the build changed), the changed class answers through the gateway, and the
#      data is kept (stages data, workspace and product_loop skipped, the installation id the same, and the row counts
#      the readiness answer gives for the contest data the same as before); then the line with
#      nothing changed skips stage code again and the class still answers its changed answer.
#  (h) The update the install guide gives, read from docs/INSTALL.md (the first docker compose line after the label
#      **Update.** and before the next label, so the guide's sentences may change but not the label; no such line is a
#      failure): with one class changed again, that line runs stage code again, the start ends on its ready line, and the
#      changed class answers at the address that line names, through the gateway's published port; the installation
#      id and the contest data's row counts are kept.
#  (i) docker compose down -v --rmi all removes our two images and leaves the other project's images and the two base
#      images where they were.
# The seconds of every start, and of stage code's run in (g), are printed. The container, its volume and its network are named from
# CONTRAST_CHECKS_PREFIX (contrast-checks by default) and removed at the end. Every command the check runs goes into a
# command log with its time and its output. A step that fails on a command prints that command's own last line beneath
# it (its error), and when any step fails, or the check stops before its end (an interrupt, a time limit, an error of
# its own), the command log is kept and its path printed; otherwise it is removed.
# CONTRAST_CHECKS_REBUILD_STEPS runs only the steps it names (for example "e", or "e f"): (a) always runs, as every
# other step starts from its stack, and when (i) is left out the stack is taken down with its volumes instead. (c)
# reads the change (b) makes and (d) the build (c) makes, so name them together; (e) to (i) each stand alone ((h) reads
# the installation id and the row counts before its update itself when (g) does not run).
# CONTRAST_CHECKS_REBUILD_COMPOSE runs one Compose only: old (2.24.7) or new (the container's own); both by default.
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

STEPS_RUN=$(printf '%s' "${CONTRAST_CHECKS_REBUILD_STEPS:-a b c d e f g h i}" | tr ',' ' ')
case " $STEPS_RUN " in *" a "*) ;; *) STEPS_RUN="a $STEPS_RUN" ;; esac
for s in $STEPS_RUN; do
  case $s in [a-i]) ;; *) bad "CONTRAST_CHECKS_REBUILD_STEPS names no step $s (the steps are a to i)"; finish ;; esac
done
want() { case " $STEPS_RUN " in *" $1 "*) return 0 ;; esac; return 1; }
case ${CONTRAST_CHECKS_REBUILD_COMPOSE:-both} in
  both) CFGS="/old /new" ;; old) CFGS=/old ;; new) CFGS=/new ;;
  *) bad "CONTRAST_CHECKS_REBUILD_COMPOSE is old, new or both, not ${CONTRAST_CHECKS_REBUILD_COMPOSE}"; finish ;;
esac

DIND_IMAGE=docker:29.1.3-dind
OLD_COMPOSE=2.24.7
OLD_COMPOSE_SHA256=19c9deb6f4d3915f5c93441b8d2da751a09af82df62d55eab097c2cbfebd519f
OLD_COMPOSE_URL=https://github.com/docker/compose/releases/download/v$OLD_COMPOSE/docker-compose-linux-x86_64

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then bad "Docker is not here or not running"; finish; fi

# The base images as the Compose file names them by default, or as CONTRAST_IMAGE and CONTRAST_GATEWAY_IMAGE set them.
default_of() { grep -oE "\\\$\\{$1:-[^}]+\\}" "$ROOT/docker-compose.yml" | head -1 | sed "s/^[^-]*-//; s/}\$//"; }
BASE=${CONTRAST_IMAGE:-$(default_of CONTRAST_IMAGE)}
GATEWAY_BASE=${CONTRAST_GATEWAY_IMAGE:-$(default_of CONTRAST_GATEWAY_IMAGE)}
for i in "$BASE" "$GATEWAY_BASE"; do
  docker image inspect "$i" >/dev/null 2>&1 || { bad "the base image $i is not on this machine: pull it first"; finish; }
done
docker image inspect "$DIND_IMAGE" >/dev/null 2>&1 || docker pull -q "$DIND_IMAGE" >/dev/null 2>&1 \
  || { bad "cannot pull $DIND_IMAGE"; finish; }

NAME=${CONTRAST_CHECKS_PREFIX:-contrast-checks}-rebuild-$$
WORK=$(mktemp -d)
LOG="$WORK/rebuild.log"
# The check's own output and errors, kept apart: a stop that lands inside a logged shell function runs the cleanup
# under that function's redirection into last.out.
exec 7>&1 8>&2
cleanup() {  # the exit code
  {
    docker rm -f -v "$NAME" >>"$LOG" 2>&1
    docker volume rm "$NAME-docker" >>"$LOG" 2>&1
    docker network rm "$NAME-net" >>"$LOG" 2>&1
    if { [ "$FAILS" -gt 0 ] || [ "$1" -ne 0 ]; } && [ -s "$LOG" ]; then
      if [ -s "$WORK/last.out" ]; then
        printf '%s the command above stopped with the check; what it had said:\n' "$(date '+%T')" >>"$LOG"
        cat "$WORK/last.out" >>"$LOG"
      fi
      [ "$FAILS" -eq 0 ] && echo "the check stopped with exit $1 after $STEPS steps, none of them failed"
      echo "last lines of the log:"; tail -15 "$LOG"
      rm -f -- "$WORK/last.out"
      echo "the command log is kept: $LOG"
    else
      rm -rf -- "${WORK:?}"
    fi
  } >&7 2>&8
}
trap 'cleanup $?' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echo "container $NAME"

inside() { docker exec -i "$NAME" "$@"; }
# logged CMD...: runs a command with its output added to the command log under a line naming it. On a failure ERR holds
# the exit code and the last line the command printed, its own error, which bad_cmd prints beneath the failed step.
ERR=""
logged() {
  local rc
  printf '%s $ %s\n' "$(date '+%T')" "$*" >>"$LOG"
  "$@" >"$WORK/last.out" 2>&1; rc=$?
  cat "$WORK/last.out" >>"$LOG"
  if [ "$rc" -eq 0 ]; then ERR=""; : >"$WORK/last.out"; return 0; fi
  ERR="exit $rc: $(grep -v '^[[:space:]]*$' "$WORK/last.out" | tail -1)"
  : >"$WORK/last.out"
  printf '%s %s\n' "$(date '+%T')" "$ERR" >>"$LOG"
  return "$rc"
}
bad_cmd() { bad "$1"; printf '      the command said: %s\n' "${ERR:-nothing}"; }
# The base images reach the build inside only when they were set here; otherwise the file's defaults hold there too.
BASE_ENV=()
[ -n "${CONTRAST_IMAGE:-}" ] && BASE_ENV+=(-e "CONTRAST_IMAGE=$CONTRAST_IMAGE")
[ -n "${CONTRAST_GATEWAY_IMAGE:-}" ] && BASE_ENV+=(-e "CONTRAST_GATEWAY_IMAGE=$CONTRAST_GATEWAY_IMAGE")
# A command in the copy of the tree, with the Compose given by the config folder $CFG.
in_tree() { docker exec -i -w /tree -e DOCKER_CONFIG="$CFG" ${BASE_ENV[@]+"${BASE_ENV[@]}"} "$NAME" sh -c "$1"; }
# Whether the container reaches a server at all: any HTTP answer counts, a refusal such as 401 included, so only a
# failed name lookup or connection reads as unreachable.
# On a failure ERR holds the address and wget's last line, and the command log has it too.
reaches() {
  local out
  out=$(inside sh -c "wget -S -T 5 -O /dev/null '$1' 2>&1")
  printf '%s\n' "$out" | grep -q 'HTTP/' && return 0
  ERR="$1: $(printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | tail -1)"
  printf '%s wget %s\n' "$(date '+%T')" "$ERR" >>"$LOG"
  return 1
}
REGISTRIES="https://containers.intersystems.com/v2/ https://registry-1.docker.io/v2/"
reaches_any() { local u; for u in $REGISTRIES; do reaches "$u" && return 0; done; return 1; }
reaches_all() { local u; for u in $REGISTRIES; do reaches "$u" || return 1; done; return 0; }
networks_of() { docker inspect -f '{{len .NetworkSettings.Networks}}' "$NAME" 2>/dev/null; }
# The subnet of the container's own network, and each bridge network inside it with its subnet, for the notes of (e).
outer_subnet() { docker network inspect -f '{{range .IPAM.Config}}{{.Subnet}} {{end}}' "$NAME-net" 2>/dev/null | sed 's/ $//'; }
inner_nets() {
  inside sh -c 'docker network ls -q --filter driver=bridge | xargs -r docker network inspect -f "{{.Name}} {{range .IPAM.Config}}{{.Subnet}}{{end}}"' \
    2>/dev/null | paste -sd, - | sed 's/,/, /g'
}
# The plain start line, timed. Sets SECS; returns the line's exit code.
start() {
  local t0 t1 rc
  t0=$(date +%s%N)
  logged in_tree "timeout 1800 docker compose ${1:+-f $1 }up -d --wait"
  rc=$?
  t1=$(date +%s%N)
  SECS=$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.1f", (b - a) / 1e9 }')
  return $rc
}
cid() { in_tree "docker compose ps -a -q $1" 2>/dev/null; }
mark_of() {  # CONTAINER FILE: the last mark this check wrote into the file, or none
  local m
  m=$(inside docker exec "$1" cat "$2" 2>/dev/null | grep -o 'rebuild mark [0-9]*' | tail -1)
  echo "${m:-none}"
}
image_id() { inside docker image inspect -f '{{.Id}}' "$1" 2>/dev/null; }
# SERVICE: its image as the resolved Compose file names it.
image_of() {
  in_tree "docker compose config" 2>/dev/null | awk -v s="$1" '
    /^[^ ]/ { top = $0 }
    top == "services:" && /^  [^ ]/ { svc = $1; sub(/:$/, "", svc) }
    top == "services:" && svc == s && /^    image: / { v = $2; gsub(/"/, "", v); print v; exit }'
}
# The lines of the last start of the instance's container that are meant for the reader, from its last "contrast starting".
start_lines() {
  in_tree "docker compose logs --no-log-prefix contrast" 2>/dev/null | tr -d '\r' | grep '^contrast ' |
    awk '/^contrast starting$/ { n = 0 } { a[++n] = $0 } END { for (i = 1; i <= n; i++) print a[i] }'
}
stage_state() { start_lines | awk -v s="$1" '$2 == "stage" && $3 == s { print $4; exit }'; }
stage_secs() { start_lines | awk -v s="$1" '$2 == "stage" && $3 == s { sub(/s$/, "", $5); print $5; exit }'; }
stage_detail() { start_lines | awk -v s="$1" '$2 == "stage" && $3 == s { $1 = $2 = $3 = $4 = $5 = ""; sub(/^ +/, ""); print; exit }'; }
# The value of one ObjectScript expression in namespace SC of the running instance. The container is looked up first:
# looked up inside the pipe, its docker exec would read the lines meant for iris.
iris_val() {
  local c
  c=$(cid contrast </dev/null)
  printf 'write !,"contrast-value: ",%s,!\nhalt\n' "$1" | inside docker exec -i "$c" iris session IRIS -U SC 2>/dev/null |
    grep -o 'contrast-value: .*' | tail -1 | sed 's/^contrast-value: //' | tr -d '\r'
}
live_mark() { via_gateway /contrast/api/v1/health/live | grep -o 'rebuild mark [0-9]*' | tail -1; }
# Adds the mark to the answer of the live route, or changes the mark already there.
mark_class() {
  in_tree "if grep -q 'rebuild mark' src/Contrast/API/Health.cls; then sed -i 's/rebuild mark [0-9]*/rebuild mark $1/' src/Contrast/API/Health.cls; \
    else sed -i 's/^\\(.*\\)Do body.%Set(\"state\", \"ok\", \"string\")\$/&\\n\\1Do body.%Set(\"mark\", \"rebuild mark $1\", \"string\")/' src/Contrast/API/Health.cls; fi"
}
made_from() { inside docker inspect -f '{{.Image}}' "$1" 2>/dev/null; }
PAGE=/opt/contrast/app/web/dist/index.html
GATEWAY_CONF=/opt/contrast-gateway/CSP.conf
# A path asked through the gateway from the instance's container, as the page asks it; the body, also of an error answer.
via_gateway() { inside docker exec "$(cid contrast)" wget -q -T 10 -O - --content-on-error "http://gateway$1" 2>/dev/null; }
# The row counts of the contest data, as the readiness answer's data check gives them.
data_counts() { via_gateway /contrast/api/v1/health/ready | grep -o '"id":"data","state":"[a-z]*","detail":"[^"]*","figures":{[^}]*}' | head -1 | sed 's/.*"figures"://'; }
ai_reason() { via_gateway /contrast/api/v1/health/ready | grep -o '"aiFallbackReason":"[a-z_]*"' | head -1 | cut -d'"' -f4; }
# LETTER: the installation id and the contest data's row counts before an update, which the step expects kept after it.
before_update() {
  INSTALLATION=$(iris_val '$get(^Contrast.Config("installationId"))')
  [ -n "$INSTALLATION" ] && ok "$V ($1) before the update, the installation id: $INSTALLATION" \
    || bad "$V ($1) before the update, the installation id cannot be read"
  COUNTS=$(data_counts)
  case $COUNTS in
    *'"SalesOrder":'[1-9]*) ok "$V ($1) before the update, the contest data's row counts: $COUNTS" ;;
    *) bad "$V ($1) before the update, the contest data's row counts cannot be read: [$COUNTS]" ;;
  esac
}
mark_page() { in_tree "printf '<!-- rebuild mark $1 -->\n' >> web/dist/index.html"; }
mark_gateway() { in_tree "printf '# rebuild mark $1\n' >> config/gateway/CSP.conf"; }

# ---------------------------------------------------------------- the container
INNER_POOL=10.213.0.0/16
ip_int() { local IFS=.; set -- $1; echo $(( ($1 << 24) + ($2 << 16) + ($3 << 8) + $4 )); }
# Two IPv4 ranges written a.b.c.d/n share an address when they agree on the bits of the shorter prefix.
overlaps() {
  local p=$(( ${1#*/} < ${2#*/} ? ${1#*/} : ${2#*/} )) m
  m=$(( p == 0 ? 0 : (0xFFFFFFFF << (32 - p)) & 0xFFFFFFFF ))
  [ $(( $(ip_int "${1%/*}") & m )) -eq $(( $(ip_int "${2%/*}") & m )) ]
}
logged docker network create "$NAME-net" || { bad_cmd "the container's network could not be made"; finish; }
for s in $(outer_subnet); do
  case $s in *:*) continue ;; esac
  overlaps "$s" "$INNER_POOL" \
    && { bad "the container's network $s overlaps $INNER_POOL, the pool of the Docker inside"; finish; }
done
logged docker volume create "$NAME-docker" \
  && logged docker run -d --privileged --name "$NAME" --network "$NAME-net" -v "$NAME-docker:/var/lib/docker" \
    -e DOCKER_TLS_CERTDIR= "$DIND_IMAGE" --host=unix:///var/run/docker.sock \
    --default-address-pool "base=$INNER_POOL,size=24" \
  || { bad_cmd "the Docker-in-Docker container did not start"; finish; }
for _ in $(seq 60); do inside docker info >/dev/null 2>&1 && break; sleep 1; done
inside docker info >/dev/null 2>&1 && ok "Docker answers inside $NAME" || { bad "Docker does not answer inside $NAME"; finish; }
if docker save "$BASE" "$GATEWAY_BASE" | inside docker load -q >>"$LOG" 2>&1; then ok "the two base images are copied in"
else bad "the base images could not be copied in"; finish; fi
inside mkdir -p /source /old/cli-plugins /new
if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  (cd "$ROOT" && git ls-files -z | tar --null -T - -cf -) | inside tar -x -C /source
else
  tar -C "$ROOT" --exclude=.git -cf - . | inside tar -x -C /source
fi
inside test -f /source/docker-compose.yml && ok "the tree is copied in" || { bad "the tree could not be copied in"; finish; }
# Another project's images, under the names a project called contrast would give its own.
if inside docker tag "$BASE" contrast:latest && inside docker tag "$GATEWAY_BASE" contrast-gateway:latest; then
  ok "another project's images are tagged contrast:latest and contrast-gateway:latest"
else bad "the other project's images could not be tagged"; finish; fi
FOREIGN="$(image_id contrast:latest) $(image_id contrast-gateway:latest)"
BASES="$(image_id "$BASE") $(image_id "$GATEWAY_BASE")"
# Downloaded, checked and made runnable in one command; a file that does not match is removed and never run.
logged inside sh -c "wget -qO /old/cli-plugins/docker-compose '$OLD_COMPOSE_URL' \
  && [ \"\$(sha256sum /old/cli-plugins/docker-compose | cut -d' ' -f1)\" = $OLD_COMPOSE_SHA256 ] \
  && chmod +x /old/cli-plugins/docker-compose || { rm -f /old/cli-plugins/docker-compose; exit 1; }" \
  && ok "Compose $OLD_COMPOSE downloaded, its SHA-256 matches" || { bad_cmd "Compose $OLD_COMPOSE: download or SHA-256 failed"; finish; }

# ---------------------------------------------------------------- each Compose
for CFG in $CFGS; do
  inside sh -c 'rm -rf /tree && cp -a /source /tree'
  VERSION=$(in_tree "docker compose version --short" 2>/dev/null)
  [ "$CFG" = /old ] && expect "Compose in use" "$VERSION" "$OLD_COMPOSE"
  [ "$CFG" = /new ] && ok "Compose in use: $VERSION (the container's own)"
  V="[$VERSION]"

  # (a)
  expect "$V (a) services built at every start" "$(grep -c '^    pull_policy: build$' "$ROOT/docker-compose.yml")" "4"
  if start; then ok "$V (a) a start on empty volumes comes up healthy, ${SECS}s"
  else bad_cmd "$V (a) the first start did not come up healthy (${SECS}s)"; logged in_tree "docker compose down -v"; continue; fi
  IMG=$(image_of contrast) GW=$(image_of gateway)
  case "$IMG $GW" in
    "contrast "*|"contrast:latest "*|*" contrast-gateway"|*" contrast-gateway:latest"|" "*|*" ")
      bad "$V (a) the images are named [$IMG] and [$GW], names another project's images may have" ;;
    *) ok "$V (a) the images are named $IMG and $GW" ;;
  esac
  OLD_IMAGE=$(image_id "$IMG")
  expect "$V (a) the image of the instance's container is ours" "$(made_from "$(cid contrast)")" "$OLD_IMAGE"
  expect "$V (a) the image of contrast-init's container is ours" "$(made_from "$(cid contrast-init)")" "$OLD_IMAGE"
  expect "$V (a) the image of the gateway's container is ours" "$(made_from "$(cid gateway)")" "$(image_id "$GW")"
  used="$(made_from "$(cid contrast)") $(made_from "$(cid contrast-init)") $(made_from "$(cid gateway)")"
  n=0; for f in $FOREIGN; do case " $used " in *" $f "*) n=$((n + 1)) ;; esac; done
  expect "$V (a) containers made from the other project's images" "$n" 0

  # (b)
  if want b; then
    in_tree "sed 's/^    pull_policy: build\$/    pull_policy: never/' docker-compose.yml > never.yml"
    mark_page 1; mark_gateway 1
    start never.yml || bad_cmd "$V (b) the start with pull policy never failed (${SECS}s)"
    expect "$V (b) pull policy never: the page the instance runs" "$(mark_of "$(cid contrast)" "$PAGE")" "none"
    expect "$V (b) pull policy never: the gateway's settings" "$(mark_of "$(cid gateway)" "$GATEWAY_CONF")" "none"
    in_tree "rm -f never.yml"
  fi

  # (c)
  if want c; then
    if start; then ok "$V (c) a start after a change comes up healthy, ${SECS}s"
    else bad_cmd "$V (c) the start after a change did not come up healthy (${SECS}s)"; fi
    NEW_IMAGE=$(image_id "$IMG")
    [ -n "$NEW_IMAGE" ] && [ "$NEW_IMAGE" != "$OLD_IMAGE" ] && ok "$V (c) the image $IMG was built again" \
      || bad "$V (c) the image $IMG was not built again"
    expect "$V (c) the page the instance runs" "$(mark_of "$(cid contrast)" "$PAGE")" "rebuild mark 1"
    expect "$V (c) the gateway's settings" "$(mark_of "$(cid gateway)" "$GATEWAY_CONF")" "rebuild mark 1"
    expect "$V (c) stage code, after a change to the page only" "$(stage_state code) $(stage_detail code)" \
      "done the build changed: application loaded again, data kept"
    expect "$V (c) the image of the instance's container" "$(made_from "$(cid contrast)")" "$NEW_IMAGE"
    expect "$V (c) the image of contrast-init's container" "$(made_from "$(cid contrast-init)")" "$NEW_IMAGE"
    expect "$V (c) the image of the gateway's container" "$(made_from "$(cid gateway)")" "$(image_id "$GW")"
  fi

  # (d)
  if want d; then
    BEFORE="$(cid contrast) $(cid gateway)"
    if start; then ok "$V (d) a start with nothing changed comes up healthy, ${SECS}s"
    else bad_cmd "$V (d) the start with nothing changed did not come up healthy (${SECS}s)"; fi
    expect "$V (d) the page the instance runs" "$(mark_of "$(cid contrast)" "$PAGE")" "rebuild mark 1"
    expect "$V (d) the image of the instance's container" "$(made_from "$(cid contrast)")" "$(image_id "$IMG")"
    # Where Docker keeps images in its containerd store, each build records its own time, so a build from cached layers
    # still gives a new image and Compose makes the containers again; the data stays on the volumes. A container kept
    # did not start again, so it has no new start whose stage code could be read.
    if [ "$(cid contrast) $(cid gateway)" = "$BEFORE" ]; then echo "note  $V (d) the containers were kept"
    else
      echo "note  $V (d) the containers were made again from the rebuilt images"
      expect "$V (d) stage code, with nothing changed" "$(stage_state code)" "skipped"
    fi
  fi

  # (e)
  if want e; then
    # The same test must see both registries before the network goes off and neither after, or it cannot tell.
    reaches_all && ok "$V (e) with the network on, both registries answer" \
      || bad_cmd "$V (e) with the network on, a registry does not answer, so the offline test below cannot tell"
    echo "note  $V (e) the container's network $NAME-net is $(outer_subnet); the networks inside, online: $(inner_nets)"
    if logged docker network disconnect "$NAME-net" "$NAME"; then ok "$V (e) the container's network is disconnected"
    else bad_cmd "$V (e) docker network disconnect failed"; fi
    expect "$V (e) networks the container is still on" "$(networks_of)" "0"
    if reaches_any; then bad "$V (e) a registry still answers with the network off"
    else ok "$V (e) the network is off: no registry can be reached"; fi
    logged in_tree "docker compose down"
    if start; then ok "$V (e) offline, a second start after docker compose down comes up healthy, ${SECS}s"
    else bad_cmd "$V (e) offline, the second start did not come up healthy (${SECS}s)"; fi
    mark_page 2
    if start; then ok "$V (e) offline, a start after one source file changed comes up healthy, ${SECS}s"
    else bad_cmd "$V (e) offline, the start after a change did not come up healthy (${SECS}s)"; fi
    expect "$V (e) offline, the page the instance runs" "$(mark_of "$(cid contrast)" "$PAGE")" "rebuild mark 2"
    expect "$V (e) offline, stage code after the page changed" "$(stage_state code)" "done"
    echo "note  $V (e) the networks inside, offline: $(inner_nets)"
    if ! logged docker network connect "$NAME-net" "$NAME"; then bad_cmd "$V (e) the network did not come back on: the connect failed"
    elif reaches_all; then ok "$V (e) the network is back on: both registries answer"
    else bad_cmd "$V (e) the network did not come back on: a registry does not answer"; fi
  fi

  # (f)
  if want f; then
    expect "$V (f) before the change, the AI mode's reason the instance reads" "$(ai_reason)" "no_key"
    in_tree "printf 'CONTRAST_AI_MODE=rules\\n' > .env"
    if start; then ok "$V (f) a start after a setting changed in .env comes up healthy, ${SECS}s"
    else bad_cmd "$V (f) the start after a setting changed did not come up healthy (${SECS}s)"; fi
    expect "$V (f) the setting in the instance's environment" "$(inside docker exec "$(cid contrast)" printenv CONTRAST_AI_MODE)" "rules"
    expect "$V (f) the AI mode's reason the instance reads, through the gateway" "$(ai_reason)" "switched_off"
    in_tree "rm -f .env"
  fi

  # (g)
  if want g; then
    before_update g
    expect "$V (g) before the update, the live route's answer holds no mark" "$(live_mark)" ""
    mark_class 3
    if start; then ok "$V (g) a start after one class changed comes up healthy, ${SECS}s"
    else bad_cmd "$V (g) the start after one class changed did not come up healthy (${SECS}s)"; fi
    start_lines | sed 's/^/      /'
    expect "$V (g) stage code, with one class changed" "$(stage_state code)" "done"
    expect "$V (g) stage code's line" "$(stage_detail code)" "the build changed: application loaded again, data kept"
    echo "note  $V (g) stage code ran again in $(stage_secs code)s, the whole start ${SECS}s"
    expect "$V (g) the changed class answers through the gateway" "$(live_mark)" "rebuild mark 3"
    expect "$V (g) stages data, workspace and product_loop" \
      "$(for st in data workspace product_loop; do stage_state $st; done | paste -sd' ' -)" "skipped skipped skipped"
    expect "$V (g) the installation id, kept" "$(iris_val '$get(^Contrast.Config("installationId"))')" "$INSTALLATION"
    expect "$V (g) the contest data's row counts, kept" "$(data_counts)" "$COUNTS"
    BEFORE="$(cid contrast)"
    if start; then ok "$V (g) then a start with nothing changed comes up healthy, ${SECS}s"
    else bad_cmd "$V (g) then the start with nothing changed did not come up healthy (${SECS}s)"; fi
    if [ "$(cid contrast)" = "$BEFORE" ]; then echo "note  $V (g) the container was kept"
    else expect "$V (g) then stage code, with nothing changed" "$(stage_state code)" "skipped"; fi
    expect "$V (g) then the changed class still answers" "$(live_mark)" "rebuild mark 3"
  fi

  # (h)
  if want h; then
    want g || before_update h
    UPDATE=$(awk '/^\*\*Update\.\*\*/ { f = 1; next } f && /^\*\*/ { exit } f && /^docker compose / { print; exit }' "$ROOT/docs/INSTALL.md")
    expect "$V (h) the update line the install guide gives" "$UPDATE" "docker compose up -d --wait"
    mark_class 4
    t0=$(date +%s%N)
    if logged in_tree "timeout 1800 $UPDATE"; then ok "$V (h) the update line after one class changed comes up healthy"
    else bad_cmd "$V (h) the update line after one class changed did not come up healthy"; fi
    echo "note  $V (h) the update line took $(awk -v a="$t0" -v b="$(date +%s%N)" 'BEGIN { printf "%.1f", (b - a) / 1e9 }')s"
    start_lines | sed 's/^/      /'
    # The lines that follow the ready line say what the contest tasks answer; the last line before them is the ready line.
    READY_LINE=$(start_lines | grep -v '^contrast task ' | tail -1)
    case $READY_LINE in
      "contrast ready: open http://"*/contrast/) ok "$V (h) the start ends on its ready line: $READY_LINE" ;;
      *) bad "$V (h) the start's last line is not its ready line: [$READY_LINE]" ;;
    esac
    expect "$V (h) stage code's line" "$(stage_state code) $(stage_detail code)" "done the build changed: application loaded again, data kept"
    # The line names localhost, and the gateway's port is published on 127.0.0.1 by default; a browser tries that address
    # for localhost, while this container's wget would try ::1 alone, so the name is read as 127.0.0.1.
    URL=${READY_LINE#contrast ready: open }
    URL=${URL/:\/\/localhost:/://127.0.0.1:}
    expect "$V (h) the changed class answers at the address the ready line names ($URL)" \
      "$(inside wget -q -T 10 -O - "${URL}api/v1/health/live" 2>/dev/null | grep -o 'rebuild mark [0-9]*' | tail -1)" "rebuild mark 4"
    expect "$V (h) the installation id, kept" "$(iris_val '$get(^Contrast.Config("installationId"))')" "$INSTALLATION"
    expect "$V (h) the contest data's row counts, kept" "$(data_counts)" "$COUNTS"
  fi

  # (i)
  if want i; then
    if logged in_tree "docker compose down -v --rmi all"; then ok "$V (i) docker compose down -v --rmi all"
    else bad_cmd "$V (i) docker compose down -v --rmi all failed"; fi
    expect "$V (i) our images left" "$(for i in "$IMG" "$GW"; do image_id "$i"; done | grep -c .)" 0
    expect "$V (i) the other project's images, untouched" "$(image_id contrast:latest) $(image_id contrast-gateway:latest)" "$FOREIGN"
    expect "$V (i) the base images, untouched" "$(image_id "$BASE") $(image_id "$GATEWAY_BASE")" "$BASES"
  else
    logged in_tree "docker compose down -v"
  fi
done
finish
