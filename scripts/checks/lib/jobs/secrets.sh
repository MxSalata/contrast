#!/usr/bin/env bash
# Job secrets: no secret setting's value reaches the tree, an image or a log.
#
# Each setting docs/SETTINGS.md marks secret gets a canary value, canary-<setting>-<run id>, for this run only. With
# the canaries set, the job pulls the product and gateway images, builds our two images and starts the stack in a
# Compose project of its own, then waits until the first-start runner stops. It then searches for every canary:
#   - the logs: the output of every service, every *.log file under /durable in the instance (messages.log and the
#     rest), the gateway's log files, and the Interoperability event log of namespace SC;
#   - the image history of our two images (every layer's command) and their configuration (environment, labels);
#   - the tree: every file of the checkout, ignored and untracked files and .git included.
# A hit names the setting and the place, never the value. The job prints how long the pull, the build and the start took.
#
# Run from the repository root: bash scripts/checks/lib/jobs/secrets.sh. Needs Docker with Compose, and Python 3.
# CONTRAST_CHECKS_PORT is the host port the gateway is published on (18080), CONTRAST_CHECKS_START_TIMEOUT the
# seconds to wait for the runner (1200). Exit 0 when no canary is found anywhere and every place was read.

set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
cd "$ROOT" || exit 2
. scripts/checks/lib/common.sh
. scripts/checks/lib/profile.sh
. scripts/checks/lib/stack.sh

FAILS=0
ok()  { printf 'ok    %s\n' "$*"; }
bad() { FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
step_seconds() { printf 'time  %s %ss\n' "$1" "$2"; }

stack_ready_to_use >/dev/null || { stack_ready_to_use; exit 1; }
have python3 || { echo "python3 not found"; exit 1; }

WORK=$(mktemp -d)
# On any exit: the job's Compose project with its volumes, and the copies of the logs, are removed.
finish() {
  [ -n "$STACK_PROJECT" ] && compose down -v --remove-orphans >"$WORK/down.log" 2>&1
  rm -rf -- "${WORK:?}"
}
trap finish EXIT
case $WORK/ in "$ROOT"/*) echo "the work folder $WORK is inside the tree"; exit 2 ;; esac
SRC="$WORK/sources"
mkdir -p "$SRC/contrast" "$SRC/gateway" "$SRC/images"

# A .env file holds the settings of one machine, secrets included, and is never committed.
if tracked=$(git -C "$ROOT" ls-files 2>&1); then
  committed=$(printf '%s\n' "$tracked" | grep -E '(^|/)\.env$' || true)
  [ -z "$committed" ] && ok "no .env file is committed" || bad "a .env file is committed: $committed"
else
  bad "the tree's tracked files could not be listed: $(printf '%s' "$tracked" | head -1)"
fi

RUN=${GITHUB_RUN_ID:-local$(date -u +%Y%m%d%H%M%S)}
STACK_PROJECT="contrast-secrets-$(printf '%s' "$RUN" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9\n' '-')"

# The secret settings, from the table every list of settings is checked against.
SECRETS=$(awk -F'|' '/^\| `CONTRAST_/ && $2 ~ /\(secret\)/ { print $2 }' docs/SETTINGS.md | grep -o 'CONTRAST_[A-Z0-9_]*' | sort -u)
[ -n "$SECRETS" ] || { echo "docs/SETTINGS.md marks no setting secret"; exit 1; }
: >"$WORK/canaries"
for name in $SECRETS; do
  value="canary-$name-$RUN"
  export "$name=$value"
  printf '%s\t%s\n' "$name" "$value" >>"$WORK/canaries"
done
echo "secret settings: $(printf '%s ' $SECRETS)(run $RUN)"
stack_env
echo "project $STACK_PROJECT, gateway on port $STACK_PORT"
T0=$SECONDS

# The base images, by the references Compose resolves (on a release tag these carry the digest).
BASES=$(compose config --format json 2>"$WORK/config.err" | python3 -I -c '
import json, sys
for name, svc in sorted(json.load(sys.stdin)["services"].items()):
    for arg, value in sorted(((svc.get("build") or {}).get("args") or {}).items()):
        if arg.endswith("_IMAGE") and value:
            print(value)' | sort -u)
[ -n "$BASES" ] || { echo "no base image found in docker-compose.yml"; cat "$WORK/config.err"; exit 1; }
for ref in $BASES; do
  t=$SECONDS
  if docker pull -q "$ref" >"$WORK/pull.log" 2>&1; then step_seconds "pull $ref" $((SECONDS - t))
  else bad "pull $ref"; tail -5 "$WORK/pull.log"; exit 1; fi
done

t=$SECONDS
if compose build >"$WORK/build.log" 2>&1; then step_seconds "docker compose build" $((SECONDS - t))
else bad "docker compose build"; tail -20 "$WORK/build.log"; exit 1; fi

t=$SECONDS
compose up -d >"$WORK/up.log" 2>&1 || { bad "docker compose up -d"; tail -20 "$WORK/up.log"; exit 1; }
if stack_wait_stage product_loop "$WORK/progress.txt"; then
  step_seconds "start until the first-start runner stopped" $((SECONDS - t))
else
  bad "the first-start runner did not stop within ${STACK_TIMEOUT}s"
fi
# The progress lines without their detail text: the search below is what decides whether a line holds a secret.
grep -o '^contrast stage [a-z_]* [a-z]* [0-9]*s' "$WORK/progress.txt" | sed 's/^/stage /' || bad "no progress line from the first-start runner"

# The logs.
t=$SECONDS
compose logs --no-color --timestamps >"$SRC/compose.log" 2>&1
[ -s "$SRC/compose.log" ] && ok "service output read ($(wc -c <"$SRC/compose.log") bytes)" || bad "no service output"
if compose exec -T contrast sh -c 'cd / && find durable -name "*.log" -type f -print0 | tar -c --null -T -' 2>"$WORK/tar.err" |
   tar -x -C "$SRC/contrast" 2>>"$WORK/tar.err"; then
  n=$(find "$SRC/contrast" -type f | wc -l | tr -d ' ')
  [ "$n" -gt 0 ] && ok "log files of the instance read: $n ($(find "$SRC/contrast" -type f -name messages.log | sed "s|$SRC/contrast/||" | head -1))" ||
    bad "no log file found under /durable in the instance"
else
  bad "the instance's log files could not be read: $(tr '\n' ' ' <"$WORK/tar.err")"
fi
for dir in /opt/webgateway/logs /var/log/apache2; do
  if compose cp "gateway:$dir" "$SRC/gateway/" >/dev/null 2>&1; then ok "gateway logs $dir read"
  else echo "note  the gateway has no $dir"; fi
done
compose exec -T contrast iris session IRIS -U "$NS" >"$SRC/eventlog.txt" 2>&1 <<'OS'
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT ID, TimeLogged, Type, ConfigName, SourceClass, SourceMethod, Text FROM Ens_Util.Log ORDER BY ID")
 if rs.%SQLCODE<0 { write !,"EVENTLOG-ERROR ",rs.%SQLCODE," ",rs.%Message,! } else { set n=0 while rs.%Next() { set n=n+1 write "EVENTLOG ",rs.ID," ",rs.TimeLogged," ",rs.Type," ",rs.ConfigName," ",rs.SourceClass," ",rs.SourceMethod," ",rs.Text,! } write !,"EVENTLOG-ROWS ",n,! }
 halt
OS
rows=$(grep -a -o 'EVENTLOG-ROWS [0-9]*' "$SRC/eventlog.txt" | tail -1)
if [ -n "$rows" ]; then ok "event log of namespace $NS read: ${rows#EVENTLOG-ROWS } rows"
else bad "the event log of namespace $NS could not be read: $(grep -a -o 'EVENTLOG-ERROR .*' "$SRC/eventlog.txt" | head -1)"; fi

# The image history and configuration of our images.
for image in $(compose config --images 2>/dev/null | sort -u); do
  f="$SRC/images/$(slug "$image")"
  if docker history --no-trunc --format '{{.CreatedBy}}' "$image" >"$f.history" 2>&1 &&
     docker image inspect "$image" >"$f.inspect.json" 2>&1; then
    ok "image $image: history ($(wc -l <"$f.history" | tr -d ' ') layers) and configuration read"
  else
    bad "image $image could not be read"
  fi
done
step_seconds "collect" $((SECONDS - t))

# The search, in the places above and in the tree.
cut -f2 "$WORK/canaries" >"$WORK/patterns"
hits=$( { grep -r -l -a -F -f "$WORK/patterns" -- "$SRC"; grep -r -l -a -F -f "$WORK/patterns" -- "$ROOT"; } 2>/dev/null)
if [ -z "$hits" ]; then
  ok "no canary in the logs, the image history or the tree ($(find "$SRC" -type f | wc -l | tr -d ' ') files read, and the tree)"
else
  while IFS= read -r file; do
    while IFS=$'\t' read -r name value; do
      grep -q -a -F -e "$value" -- "$file" && bad "the value of $name is in ${file#"$SRC"/}"
    done <"$WORK/canaries"
  done <<<"$hits"
fi

step_seconds "whole job" $((SECONDS - T0))
if [ "$FAILS" -gt 0 ]; then echo "secrets: $FAILS failed"; exit 1; fi
echo "secrets: no secret value found"
