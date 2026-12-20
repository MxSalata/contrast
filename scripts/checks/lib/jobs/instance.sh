#!/usr/bin/env bash
# Job instance: a clean start exactly as the README gives it, then the checks a newcomer can run on that start.
#
# The repository's root stands for the README's first two lines (git clone, then cd contrast): the job runs in it, with
# no .env file and nothing of Contrast's running on this Docker. In order:
#   1. The preflight's cases. The stand-in branches (skeleton/preflight-cases.sh: the memory, disk, architecture, CPU
#      and .env bands) and the port probe against this Docker (skeleton/preflight-port.sh). Then ./scripts/preflight.sh
#      itself, run alone as a reader types it: with the web port held by another program it exits 1 with one line that
#      names CONTRAST_WEB_PORT, and no container is started; with the port free it exits 0.
#   2. The README's third line, docker compose up -d --wait, typed as printed: Compose pulls the product's community
#      image and the web gateway's, builds ours and ends once every service is healthy. Its exit code and seconds are
#      printed.
#   3. Health: /contrast/api/v1/health/ready answers 200 through the gateway's published port, the only one, and every
#      service of the Compose file that has a healthcheck is running and healthy, and the one that has none,
#      contrast-init, has done its one task and exited 0.
#   4. The start's own lines, read as the README reads them (docker compose logs --no-log-prefix contrast, the lines
#      that start "contrast "): the address and the four contest tasks' answers, each once. Every such line the README
#      prints is one of them, word for word, with the port of this start in place of 8080.
#   5. The core suite by the package manager: echo 'zpm "test contrast -only"' | docker compose exec -T contrast iris
#      session IRIS -U SC ends on "Test SUCCESS", with no method and no assertion failed. It starts once the
#      instance's start-up certificate check has run, so that check's alert is not counted against a test method.
#   6. ./scripts/verify.sh against the start: the figures beside the separate implementation's, ending on PASS.
# On any exit, the summary: one dated table of what this start answered (the commit, the date, the seconds to ready,
# the core suite's methods and assertions, each figure of verify.sh with what was expected and what the start gave, and
# the four contest task lines the start printed), every value read from this run's own output, and "not reached" for a
# step the job never came to. It goes to the file GITHUB_STEP_SUMMARY names, which GitHub shows on the run's page; where
# that variable is not set, it is printed at the end of the log.
# The project is then taken down with its volumes (docker compose down -v), also after a failure or an interrupt; the
# images Compose pulled and built stay, as after any start.
#
# Run from anywhere: bash scripts/checks/lib/jobs/instance.sh. Needs Docker with Compose, curl and python3 (3.10 or
# later, for verify.sh), and the internet for the images and the contest's data files. Compose's own settings choose
# where the start lands: COMPOSE_PROJECT_NAME and CONTRAST_WEB_PORT. On GitHub's fresh runner they default to the
# README's own (contrast, 8080). Anywhere else they default to a project and a port of the checks' own, so the job
# never meets a Contrast of yours, running or stopped: the project CONTRAST_CHECKS_PREFIX followed by -instance
# (contrast-checks-instance) and the port two after CONTRAST_CHECKS_PORT (18082). CONTRAST_CHECKS_PORT is the first of
# the two ports the port probe's check uses (18080), CONTRAST_CHECKS_PREFIX the start of its stand-in's project name
# (contrast-checks), CONTRAST_CHECKS_START_TIMEOUT the seconds the start may take (1200). Exit 0 when every check passes.

set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
cd "$ROOT" || exit 2

FAILS=0
OKS=0
ok()   { OKS=$((OKS + 1)); printf 'ok    %s\n' "$*"; }
bad()  { FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
note() { printf 'note  %s\n' "$*"; }
step_seconds() { printf 'time  %s %ss\n' "$1" "$2"; }
have() { command -v "$1" >/dev/null 2>&1; }
# Ends the job at once: the checks after a failed start would only repeat its failure.
stop_here() { echo "instance: $FAILS failed; the checks after this one need it"; exit 1; }

for tool in docker curl python3; do have "$tool" || { echo "instance: $tool not found"; exit 2; }; done
docker compose version >/dev/null 2>&1 || { echo "instance: docker compose not found"; exit 2; }

# Off GitHub's runner the start takes the checks' own project and port, unless they are set: the README's defaults
# there are a reader's own stack, whose volumes a stopped Contrast keeps and this job's down -v would remove. The port
# probe's check holds CONTRAST_CHECKS_PORT and the next one, so the start takes the one after.
if [ "${GITHUB_ACTIONS:-}" != true ]; then
  export COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME:-${CONTRAST_CHECKS_PREFIX:-contrast-checks}-instance}
  export CONTRAST_WEB_PORT=${CONTRAST_WEB_PORT:-$(( ${CONTRAST_CHECKS_PORT:-18080} + 2 ))}
fi
PORT=${CONTRAST_WEB_PORT:-8080}
PROJECT=$(docker compose config --format json 2>/dev/null | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["name"])')
[ -n "$PROJECT" ] || { echo "instance: docker compose config could not be read"; docker compose config 2>&1 | tail -5; exit 2; }
START_TIMEOUT=${CONTRAST_CHECKS_START_TIMEOUT:-1200}
WORK=$(mktemp -d)
case $WORK/ in "$ROOT"/*) echo "instance: the work folder $WORK is inside the tree"; exit 2 ;; esac
LISTENER=""
STARTED=""
# What the summary reads, each set by its step and left empty while the job has not come to it.
UP_SECONDS=""; UP_CODE=""; READY_CODE=""; SERVICES_BAD=""; CORE_RESULT=""; METHODS=""; ASSERTIONS=""; VERIFY_CODE=""
STARTED_AT=$(date +%s)
VERSIONS="$(docker version --format 'Docker {{.Server.Version}}' 2>/dev/null), Compose $(docker compose version --short 2>/dev/null)"
COMMIT=${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null)}
COMMIT_URL=""
[ -z "$COMMIT" ] || [ -z "${GITHUB_SERVER_URL:-}" ] || [ -z "${GITHUB_REPOSITORY:-}" ] ||
  COMMIT_URL="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/commit/$COMMIT"

# The summary as Markdown, from the values above and the step outputs in the work folder ($1 the job's exit code).
summary_table() {
  S_CODE=$1 S_OKS=$OKS S_FAILS=$FAILS S_AT=$STARTED_AT S_VERSIONS=$VERSIONS S_COMMIT=$COMMIT S_COMMIT_URL=$COMMIT_URL \
  S_UP_SECONDS=$UP_SECONDS S_UP_CODE=$UP_CODE S_READY_CODE=$READY_CODE S_SERVICES_BAD=$SERVICES_BAD \
  S_CORE=$CORE_RESULT S_METHODS=$METHODS S_ASSERTIONS=$ASSERTIONS S_VERIFY_CODE=$VERIFY_CODE python3 -I -c '
import datetime, os, re, sys
v = os.environ
work = sys.argv[1]
NOT = "not reached: the job ended before this step"

def cell(text):
    return text.replace("|", "\\|").strip()

def lines(name):
    try:
        with open(os.path.join(work, name), encoding="utf-8", errors="replace") as f:
            return f.read().splitlines()
    except OSError:
        return None

code, oks, fails = int(v["S_CODE"]), int(v["S_OKS"]), int(v["S_FAILS"])
if code == 0 and fails == 0:
    verdict = "every check passed (%d of %d)" % (oks, oks)
elif code in (130, 143):
    verdict = "stopped before the end (%d passed, %d failed until then)" % (oks, fails)
else:
    verdict = "%d failed, %d passed" % (fails, oks)
at = datetime.datetime.fromtimestamp(int(v["S_AT"]), datetime.timezone.utc)
commit = v["S_COMMIT"]
if commit and v["S_COMMIT_URL"]:
    commit = "[`%s`](%s)" % (commit[:12], v["S_COMMIT_URL"])
elif commit:
    commit = "`%s`" % commit[:12]
else:
    commit = "not known: no GITHUB_SHA and no git checkout"

if not v["S_UP_SECONDS"]:
    ready = NOT
elif v["S_UP_CODE"] != "0":
    ready = "not ready: `docker compose up -d --wait` ended with exit %s after %s s" % (v["S_UP_CODE"], v["S_UP_SECONDS"])
else:
    ready = "%s s: `docker compose up -d --wait` ended with exit 0" % v["S_UP_SECONDS"]
    if v["S_SERVICES_BAD"] == "0":
        ready += ", every service healthy or its one task done"
    elif v["S_SERVICES_BAD"]:
        ready += ", but %s of the job\x27s service checks failed (see its log)" % v["S_SERVICES_BAD"]
    if v["S_READY_CODE"]:
        ready += "; health/ready answered %s" % v["S_READY_CODE"]
core = NOT
if v["S_CORE"]:
    core = "%s. %s. %s" % (v["S_CORE"], v["S_METHODS"] or "No method count", v["S_ASSERTIONS"] or "No assertion count")

figures = []
for line in lines("verify.log") or []:
    m = re.match(r"(PASS|FAIL)  (.*): expected (.*), actual (.*)$", line)
    if m:
        figures.append(m.groups())
if not v["S_VERIFY_CODE"]:
    verify = NOT
else:
    passed = sum(1 for f in figures if f[0] == "PASS")
    printed = lines("verify.log") or []
    last = printed[-1].strip() if printed else "no output"
    verify = "%s, exit %s: %d of %d figures equal the separate implementation" % (last, v["S_VERIFY_CODE"], passed,
                                                                                   len(figures))

out = ["## A clean start by the README: %s" % verdict, "",
       "| Check | This start |", "|---|---|",
       "| Commit | %s |" % commit,
       "| Date | %d %s UTC |" % (at.day, at.strftime("%b %Y, %H:%M")),
       "| Docker | %s |" % cell(v["S_VERSIONS"]),
       "| Seconds to ready | %s |" % cell(ready),
       "| Core suite, `zpm \"test contrast -only\"` | %s |" % cell(core),
       "| `./scripts/verify.sh` | %s |" % cell(verify), ""]
out += ["### The figures against the separate implementation (`./scripts/verify.sh`)", ""]
if figures:
    out += ["| Figure | Expected | Actual | Result |", "|---|---|---|---|"]
    out += ["| %s | %s | %s | %s |" % (cell(n), cell(e), cell(a), r) for r, n, e, a in figures]
else:
    out.append(NOT if not v["S_VERIFY_CODE"] else "verify.sh printed no figure line.")
out += ["", "### The four contest tasks, as the start printed them", ""]
printed = lines("start-lines.txt")
if printed is None:
    out.append(NOT)
else:
    out += ["| Task | What the start printed |", "|---|---|"]
    for n in "1234":
        found = [l for l in printed if l.startswith("contrast task %s, " % n)]
        if found:
            task, _, answer = found[0][len("contrast task "):].partition(": ")
            out.append("| %s | %s |" % (cell(task), cell(answer)))
        else:
            out.append("| %s | not printed |" % n)
print("\n".join(out))' "$WORK"
}

# The summary to the run's page, or to the log where no page is given.
write_summary() {
  local table
  table=$(summary_table "$1") || { echo "FAIL  the summary could not be made"; return; }
  if [ -z "${GITHUB_STEP_SUMMARY:-}" ]; then
    echo "note  the summary (GITHUB_STEP_SUMMARY is not set, so it is printed here):"
    printf '%s\n' "$table"
  elif printf '%s\n' "$table" 2>/dev/null >>"$GITHUB_STEP_SUMMARY"; then
    echo "note  the summary is on the run's page: $(printf '%s\n' "$table" | wc -l | tr -d ' ') lines written to GITHUB_STEP_SUMMARY"
  else
    echo "note  the summary could not be written to $GITHUB_STEP_SUMMARY, so it is printed here:"
    printf '%s\n' "$table"
  fi
}

# On any exit: the listener stopped, the summary written, the project down with its volumes (once this job has
# started it), the work folder removed.
finish() {
  local code=$?
  [ -z "$LISTENER" ] || kill "$LISTENER" 2>/dev/null
  write_summary "$code"
  if [ -n "$STARTED" ]; then
    t=$SECONDS
    docker compose down -v --remove-orphans >"$WORK/down.log" 2>&1 && step_seconds "docker compose down -v" $((SECONDS - t)) ||
      { echo "FAIL  docker compose down -v"; tail -5 "$WORK/down.log"; }
  fi
  rm -rf -- "${WORK:?}"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# A failure's own words: the services' states and the last lines of the instance's output.
show_start() {
  docker compose ps --all 2>&1 | tail -6
  docker compose logs --no-color --tail 30 contrast 2>&1
}

T0=$SECONDS
echo "project $PROJECT, web port $PORT, $VERSIONS"

# A clean start is one with nothing set and nothing left: no .env, and no container or volume of this project on this
# Docker.
if [ -e .env ]; then bad "a .env file is in the tree: a clean start has none"; stop_here; fi
ok "no .env file: no setting is given"
left=$(docker compose ps --all --quiet 2>/dev/null)
if [ -n "$left" ]; then
  bad "the project $PROJECT already has containers on this Docker: take it down, or set COMPOSE_PROJECT_NAME to another name"
  stop_here
fi
ok "no container of the project $PROJECT on this Docker"
# A project taken down without -v keeps its volumes, and a start on them is not clean: this job's own down -v would
# then remove data it did not make.
left=$(docker volume ls -q --filter "label=com.docker.compose.project=$PROJECT" 2>/dev/null | tr '\n' ' ')
if [ -n "$left" ]; then
  bad "the project $PROJECT has volumes left on this Docker ($left): remove them, or set COMPOSE_PROJECT_NAME to another name"
  stop_here
fi
ok "no volume of the project $PROJECT on this Docker"

# 1. The preflight's cases.
t=$SECONDS
if bash scripts/checks/lib/skeleton/preflight-cases.sh >"$WORK/preflight-cases.log" 2>&1; then
  ok "preflight's branches with stand-ins: $(grep -c '^ok' "$WORK/preflight-cases.log") cases"
else
  bad "preflight's branches with stand-ins"; grep -v '^ok' "$WORK/preflight-cases.log" | tail -15
fi
step_seconds "preflight's branches" $((SECONDS - t))
t=$SECONDS
if bash scripts/checks/lib/skeleton/preflight-port.sh >"$WORK/preflight-port.log" 2>&1; then
  ok "preflight's port probe against this Docker: $(grep -c '^ok' "$WORK/preflight-port.log") cases"
else
  bad "preflight's port probe against this Docker"; grep -v '^ok' "$WORK/preflight-port.log" | tail -15
fi
step_seconds "preflight's port probe" $((SECONDS - t))

# The script itself on this machine, with the web port held by another program: a listener that only accepts.
python3 -I -c '
import socket, sys, time
s = socket.socket()
s.bind(("127.0.0.1", int(sys.argv[1])))
s.listen(8)
time.sleep(600)' "$PORT" 2>"$WORK/listener.err" &
LISTENER=$!
held=""
for _ in $(seq 1 50); do
  if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then held=1; break; fi
  kill -0 "$LISTENER" 2>/dev/null || break
  sleep 0.1
done
if [ -z "$held" ]; then
  bad "port $PORT could not be held for the preflight's refusal: $(head -1 "$WORK/listener.err")"
else
  ./scripts/preflight.sh >"$WORK/held.out" 2>"$WORK/held.err"
  code=$?
  # The preflight's warnings (memory, disk, architecture) come before the port's line and are not counted.
  lines=$(cat "$WORK/held.out" "$WORK/held.err" | grep -vc '^preflight: warning:')
  if [ "$code" -eq 1 ] && [ "$lines" -eq 1 ] && grep -q 'CONTRAST_WEB_PORT' "$WORK/held.err"; then
    ok "preflight with port $PORT held by another program: exit 1, one line: $(grep -v '^preflight: warning:' "$WORK/held.err")"
  else
    bad "preflight with port $PORT held by another program: exit $code, $lines lines (wanted exit 1 and one line naming CONTRAST_WEB_PORT)"
    cat "$WORK/held.out" "$WORK/held.err"
  fi
  started=$(docker compose ps --all --quiet 2>/dev/null)
  [ -z "$started" ] && ok "no container was started by the refused preflight" || bad "a container of $PROJECT exists after the refused preflight"
fi
kill "$LISTENER" 2>/dev/null
wait "$LISTENER" 2>/dev/null
LISTENER=""

# The passing case: the script alone, then the start.
./scripts/preflight.sh >"$WORK/pass.out" 2>"$WORK/pass.err"
code=$?
if [ "$code" -eq 0 ]; then
  ok "preflight with the port free: exit 0: $(cat "$WORK/pass.out" "$WORK/pass.err" | tr '\n' ' ')"
else
  bad "preflight with the port free: exit $code"; cat "$WORK/pass.out" "$WORK/pass.err"; stop_here
fi

# 2. The README's third line, as printed. The timeout only ends a start that never ends.
t=$SECONDS
STARTED=1
if have timeout; then
  timeout "$START_TIMEOUT" docker compose up -d --wait >"$WORK/up.log" 2>&1
else
  docker compose up -d --wait >"$WORK/up.log" 2>&1
fi
code=$?
up_seconds=$((SECONDS - t))
UP_CODE=$code; UP_SECONDS=$up_seconds
step_seconds "docker compose up -d --wait (exit $code)" "$up_seconds"
if [ "$code" -eq 0 ]; then
  ok "docker compose up -d --wait ended with exit 0 after ${up_seconds}s"
else
  bad "docker compose up -d --wait ended with exit $code after ${up_seconds}s"; tail -20 "$WORK/up.log"; show_start; stop_here
fi

# 3. Health, through the published port only.
code=$(curl -s -m 30 -o "$WORK/ready.json" -w '%{http_code}' "http://127.0.0.1:$PORT/contrast/api/v1/health/ready")
READY_CODE=${code:-no answer}
if [ "$code" = 200 ]; then ok "GET /contrast/api/v1/health/ready on port $PORT: 200"
else bad "GET /contrast/api/v1/health/ready on port $PORT: ${code:-no answer}"; head -c 600 "$WORK/ready.json"; echo; fi
# A service with a healthcheck runs and is healthy; one without (contrast-init, which gives the volumes to the
# instance's user) has done its one task and exited 0.
docker compose config --format json 2>/dev/null | python3 -I -c '
import json, sys
for name, svc in sorted(json.load(sys.stdin)["services"].items()):
    print(name, "health" if svc.get("healthcheck") and not svc["healthcheck"].get("disable") else "once")' >"$WORK/services"
fails_before=$FAILS
states=$(docker compose ps --all --format '{{.Service}} {{.State}} {{.Health}} exit {{.ExitCode}}' 2>/dev/null | sort)
[ -s "$WORK/services" ] || bad "the services of the Compose file could not be read"
while read -r service kind; do
  state=$(printf '%s\n' "$states" | awk -v s="$service" '$1 == s { $1 = ""; sub(/^ /, ""); print }')
  if [ "$kind" = health ]; then
    [[ $state == "running healthy "* ]] && ok "service $service: running, healthy" || bad "service $service: ${state:-no container}"
  else
    [[ $state == "exited "*"exit 0" ]] && ok "service $service: its one task done, exit 0" || bad "service $service: ${state:-no container}"
  fi
done <"$WORK/services"
SERVICES_BAD=$((FAILS - fails_before))

# 4. The start's own lines. The README promises them within seconds of the command's end; a minute is allowed.
logs_lines() { docker compose logs --no-log-prefix contrast 2>/dev/null | grep '^contrast ' | grep -E '^contrast (ready:|task [1-4],)'; }
for _ in $(seq 1 30); do
  logs_lines >"$WORK/start-lines.txt"
  [ "$(wc -l <"$WORK/start-lines.txt")" -ge 5 ] && break
  sleep 2
done
for head in "ready:" "task 1," "task 2," "task 3," "task 4,"; do
  n=$(grep -c "^contrast $head" "$WORK/start-lines.txt")
  if [ "$n" -eq 1 ]; then ok "the start's line: $(grep "^contrast $head" "$WORK/start-lines.txt")"
  else bad "the start printed $n lines that begin \"contrast $head\" (wanted one)"; fi
done
grep -E '^contrast (ready:|task [1-4],)' README.md | sed "s|localhost:8080/|localhost:$PORT/|g" >"$WORK/readme-lines.txt"
if [ -s "$WORK/readme-lines.txt" ]; then
  while IFS= read -r line; do
    grep -qxF -e "$line" "$WORK/start-lines.txt" && ok "the README's line is the start's, word for word: ${line%%:*}" ||
      bad "the README prints a line the start did not: $line"
  done <"$WORK/readme-lines.txt"
else
  note "the README prints none of the start's lines, so none is compared"
fi

# 5. The core suite, by the package manager, as docs/DEVELOPING.md gives it. About a minute after the instance starts,
# its system monitor checks the certificates its client configurations use, and the image's own list of authorities
# holds one root that expired on 27 Nov 2026: the monitor then writes a severity 3 alert to messages.log. The unit-test
# manager counts any severity 3 line written while a test method runs as that method's failure, so an alert of the
# start that lands inside the suite would fail a method the code never failed. The suite therefore starts once that
# check has run: when its alert is in messages.log, or once the instance has been up 150 seconds.
t=$SECONDS
since=$(docker inspect -f '{{.State.StartedAt}}' "$(docker compose ps -q contrast 2>/dev/null)" 2>/dev/null |
  python3 -I -c '
import datetime, sys
at = datetime.datetime.strptime(sys.stdin.read().strip()[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=datetime.timezone.utc)
print(int((datetime.datetime.now(datetime.timezone.utc) - at).total_seconds()))' 2>/dev/null)
if [ -z "$since" ]; then
  note "the instance's start time could not be read, so the core suite waits 150 s for its start-up checks"; since=0
fi
checked=""
while [ "$since" -lt 150 ]; do
  if docker compose exec -T contrast grep -q ' 3 \[Utility.Event\] .*Certificate(s) have expired' \
      /durable/iris/mgr/messages.log 2>/dev/null; then checked=alert; break; fi
  sleep 5; since=$((since + 5))
done
[ "$checked" = alert ] && note "the instance's start-up certificate check has written its alert (the image's expired root)" ||
  note "the instance has been up ${since}s, past its start-up certificate check"
step_seconds "the instance's start-up checks, before the core suite" $((SECONDS - t))
t=$SECONDS
echo 'zpm "test contrast -only"' | docker compose exec -T contrast iris session IRIS -U SC >"$WORK/core.log" 2>&1
step_seconds "zpm \"test contrast -only\"" $((SECONDS - t))
methods=$(grep -a -o 'Methods: [0-9]* total, [0-9]* passed, [0-9]* failed' "$WORK/core.log" | tail -1)
assertions=$(grep -a -o 'Assertions: [0-9]* total, [0-9]* passed, [0-9]* failed' "$WORK/core.log" | tail -1)
METHODS=$methods; ASSERTIONS=$assertions
grep -a -q 'Test SUCCESS' "$WORK/core.log" && CORE_RESULT="Test SUCCESS" || CORE_RESULT="No Test SUCCESS"
if grep -a -q 'Test SUCCESS' "$WORK/core.log" && [[ $methods == *", 0 failed" ]] && [[ $assertions == *", 0 failed" ]]; then
  ok "zpm \"test contrast -only\": Test SUCCESS; $methods; $assertions"
else
  bad "zpm \"test contrast -only\": ${methods:-no method count}; ${assertions:-no assertion count}"; tail -25 "$WORK/core.log"
fi

# 6. The running figures against the separate implementation.
t=$SECONDS
./scripts/verify.sh >"$WORK/verify.log" 2>&1
code=$?
VERIFY_CODE=$code
step_seconds "./scripts/verify.sh" $((SECONDS - t))
figures=$(grep -c '^PASS ' "$WORK/verify.log")
if [ "$code" -eq 0 ] && [ "$(tail -1 "$WORK/verify.log")" = PASS ]; then
  ok "./scripts/verify.sh: PASS ($figures figures)"
else
  bad "./scripts/verify.sh: exit $code"; tail -20 "$WORK/verify.log"
fi
sed 's/^/      /' "$WORK/verify.log"

step_seconds "whole job" $((SECONDS - T0))
if [ "$FAILS" -gt 0 ]; then echo "instance: $FAILS failed"; exit 1; fi
echo "instance: a clean start by the README's lines, healthy, its four task lines, the core suite and the figures all pass"
