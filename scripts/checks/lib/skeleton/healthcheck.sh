#!/usr/bin/env bash
# The check of the product container's health judgement. Run from anywhere, no Docker needed:
#   bash scripts/checks/lib/skeleton/healthcheck.sh
# It takes the healthcheck command of the contrast service out of docker-compose.yml, so the text the container runs
# and the text tested are one copy, and runs it over fixture readiness answers with stand-ins on PATH for the start
# script's own part of the check, wget and sleep.
# A start that stopped is unhealthy, and the readiness route is then never called. After a start that ended ready,
# the container is healthy on a 200 only, when every readiness check passes: a 503 is a failed answer whatever its
# checks say (also one whose only failing check is bi, not built), and so are another code, a 2xx other than 200 and
# no answer. The route is asked up to three times, 5 s apart, each call one try of at most 10 s: healthy as soon as
# one answer is, unhealthy when all three failed.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
FAILS=0 STEPS=0
ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: got '$2', want '$3'"; fi
}
command -v python3 >/dev/null 2>&1 || { echo "python3 is needed"; exit 2; }  # for the fixture answers

WORK=$(mktemp -d)
trap 'rm -rf "${WORK:?}"' EXIT
mkdir -p "$WORK/bin" "$WORK/tmp"

# The folded command under "- >-" in the contrast service's healthcheck, its lines joined by single spaces.
cmd=$(awk '
  /^  [A-Za-z0-9_-]+:$/ { svc = $1 }
  svc == "contrast:" && /^    healthcheck:$/ { hc = 1; next }
  hc && !take && /^ +- >-$/ { take = 1; ind = index($0, "-"); next }
  take {
    i = match($0, /[^ ]/)
    if (i <= ind) exit
    s = substr($0, i); out = (out == "" ? s : out " " s)
  }
  END { print out }
' "$ROOT/docker-compose.yml")
case "$cmd" in
  *wget*/contrast/api/v1/health/ready*) ok "the healthcheck command is read from docker-compose.yml" ;;
  *) bad "the healthcheck command is read from docker-compose.yml: got '$cmd'"; echo "$((STEPS - FAILS)) of $STEPS steps passed"; exit 1 ;;
esac
# Compose reads "$$" as one "$" and puts a variable's value in place of any other "$".
case "$(sed 's/\$\$//g' <<<"$cmd")" in
  *'$'*) bad "every \$ of the command is written \$\$, so Compose leaves it to the shell" ;;
  *) ok "every \$ of the command is written \$\$, so Compose leaves it to the shell" ;;
esac
cmd=${cmd//\$\$/\$}
n=$(grep -o '/tmp/' <<<"$cmd" | wc -l)
cmd=${cmd//\/tmp\//$WORK/tmp/}
cmd=${cmd//\/opt\/contrast\/scripts\/first-start.sh/$WORK/bin/first-start.sh}
case "$cmd" in
  */opt/contrast/*) bad "the start's own part of the check is replaced by its stand-in: got '$cmd'" ;;
  "$WORK/bin/first-start.sh --health "*) ok "the check begins with the start's own part" ;;
  *) bad "the check begins with the start's own part: got '$cmd'" ;;
esac
expect "the command's paths are replaced for the stand-ins" "$(grep -o "$WORK/tmp/" <<<"$cmd" | wc -l)" "$n"
case "$cmd" in
  *irispython*|*json*) bad "the command reads no answer's body: got '$cmd'" ;;
  *) ok "the command reads no answer's body, only its status" ;;
esac

# Each stand-in writes a line to FIX_LOG when it runs, so a case can tell what was called, in what order.
# The start's own part: it waits while the start runs, then exits 1 when the start stopped (FIX_START=1) and 0 when it
# ended ready.
cat > "$WORK/bin/first-start.sh" <<'SH'
#!/usr/bin/env bash
[ "$1" = --health ] || exit 9
echo start >>"$FIX_LOG"
exit "${FIX_START:-0}"
SH
# The stand-in sleep returns at once.
cat > "$WORK/bin/sleep" <<'SH'
#!/usr/bin/env bash
echo "sleep $*" >>"$FIX_LOG"
SH
# The stand-in wget: the Nth call answers with the Nth code of FIX_CODE (the last one for every later call) and the
# body FIX_BODY.N when there is one, else FIX_BODY. It writes the body to the -O file and the status line to stderr,
# as wget -S does, and exits as wget does (0 on a 2xx, 8 on a server error, 4 with no answer).
cat > "$WORK/bin/wget" <<'SH'
#!/usr/bin/env bash
echo "wget $*" >>"$FIX_LOG"
n=$(grep -c '^wget ' "$FIX_LOG")
set -- "$@" -end-
out=""
while [ "$1" != -end- ]; do
  case "$1" in -O|-qO) out=$2; shift ;; esac
  shift
done
codes=($FIX_CODE)
i=$(( n <= ${#codes[@]} ? n - 1 : ${#codes[@]} - 1 ))
code=${codes[$i]}
[ "$code" = none ] && exit 4
src=$FIX_BODY; [ -f "$FIX_BODY.$n" ] && src=$FIX_BODY.$n
[ -n "$out" ] && cp "$src" "$out"
printf '  HTTP/1.1 %s Fixture\n  Content-Type: application/json\n' "$code" >&2
case $code in 2??) exit 0 ;; esac
exit 8
SH
chmod +x "$WORK/bin/first-start.sh" "$WORK/bin/sleep" "$WORK/bin/wget"

# A readiness answer: six stages done and seven checks passing, then each argument changes it:
# state=S, check=S (that check's state), -check (the check left out), stage:NAME=S, nostages, emptystages, notjson.
body() {
  body_at "$WORK/body.json" "$@"
}
body_at() {  # PATH [arguments...]: the answer above, changed, written to PATH
  python3 - "$@" <<'PY'
import json, sys
path, args = sys.argv[1], sys.argv[2:]
b = {"state": "not_ready",
     "stages": [{"stage": s, "state": "done"} for s in ("instance", "ipm", "code", "data", "workspace", "product_loop")],
     "checks": [{"id": c, "state": "pass", "detail": "", "figures": {}}
                for c in ("data", "python", "plan", "bi", "production", "handoffs", "mode")]}
text = None
for a in args:
    if a == "nostages": b.pop("stages")
    elif a == "emptystages": b["stages"] = []
    elif a == "notjson": text = "<html>Service Unavailable</html>"
    elif a.startswith("-"): b["checks"] = [c for c in b["checks"] if c["id"] != a[1:]]
    elif a.startswith("stage:"):
        name, state = a[6:].split("=")
        for s in b["stages"]:
            if s["stage"] == name: s["state"] = state
    else:
        k, v = a.split("=")
        if k == "state": b["state"] = v
        else:
            for c in b["checks"]:
                if c["id"] == k: c["state"] = v
open(path, "w").write(text if text is not None else json.dumps(b))
PY
}
health() {  # CODES [body arguments...]: the exit code of the healthcheck command (FIX_START: the start's part)
  local code=$1; shift
  body "$@"
  rm -f "$WORK/tmp/contrast-ready.json" "$WORK/tmp/contrast-ready.head" "$WORK/log"
  : >"$WORK/log"
  PATH="$WORK/bin:$PATH" FIX_CODE=$code FIX_BODY="$WORK/body.json" FIX_START=${FIX_START:-0} FIX_LOG="$WORK/log" \
    sh -c "$cmd" >/dev/null 2>&1
  echo $?
}
calls() { grep -c '^wget ' "$WORK/log"; }                      # readiness calls of the last run
pauses() { grep '^sleep ' "$WORK/log" | cut -d' ' -f2 | tr '\n' ' ' | sed 's/ $//'; }  # its pauses, in seconds
clear_bodies() { rm -f "$WORK/body.json".[0-9]; }

expect "a 200 is healthy" "$(health 200 state=ready)" 0
expect "a 503 whose only failing check is bi is unhealthy" "$(health 503 bi=fail)" 1
for c in plan handoffs data python production mode; do
  expect "a 503 with only $c failing is unhealthy" "$(health 503 $c=fail)" 1
done
expect "a 503 with every check passing is unhealthy" "$(health 503)" 1
expect "a 503 whose body is not JSON is unhealthy" "$(health 503 notjson)" 1
expect "a 204 is unhealthy" "$(health 204 state=ready)" 1
expect "a 500 is unhealthy" "$(health 500)" 1
expect "no answer is unhealthy" "$(health none)" 1

# The start's part comes first and decides alone when the start stopped.
r=$(FIX_START=1 health 200 state=ready)
expect "stopped is unhealthy, even with a 200 waiting" "$r" 1
expect "stopped is unhealthy and the web call is never made" "$(calls)" 0
r=$(health 200 state=ready)
expect "the start's part runs before the readiness call" "$(head -1 "$WORK/log")" start
expect "a 200 at once is one call and no pause" "$(calls) [$(pauses)]" "1 []"
expect "each readiness call is one try of at most 10 s" \
  "$(grep -c -e '^wget .* -t 1 .*-T 10 ' -e '^wget .* -T 10 .*-t 1 ' "$WORK/log")" 1

# After the start, one failed answer does not turn the container unhealthy: the route is asked again.
r=$(health '503 503 503' mode=fail)
expect "three failed answers are unhealthy" "$r" 1
expect "three failed answers: three calls, 5 s apart" "$(calls) [$(pauses)]" "3 [5 5]"
r=$(health '503 200' mode=fail)
expect "a stored not ready answer, then a 200, is healthy" "$r" 0
expect "a stored not ready answer, then a 200: two calls, one pause of 5 s" "$(calls) [$(pauses)]" "2 [5]"
r=$(health 'none 500 200')
expect "no answer, then a 500, then a 200, is healthy" "$r" 0
expect "no answer, then a 500, then a 200: three calls" "$(calls)" 3
r=$(health '503 500 none 200' bi=fail)
expect "three different failed answers are unhealthy, and a fourth call is never made" "$r [$(calls)]" "1 [3]"

echo "$((STEPS - FAILS)) of $STEPS steps passed"
[ "$FAILS" -eq 0 ]
