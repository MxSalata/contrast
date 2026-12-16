# Drives the Compose stack from outside: one fresh project per fixture, no bind mount, one port.
# Sourced by run.sh.
# Settings: CONTRAST_CHECKS_COMPOSE_FILE, the Compose file of the fixtures of our own image (docker-compose.yml, read
# from the tree's root when the path is relative); CONTRAST_CHECKS_PREFIX, the start of every Compose project's name
# (contrast-checks), so every container, network and volume of a run carries it; CONTRAST_CHECKS_COMPOSE_EXTRA, a
# Compose file laid over that one (none), for a Docker other stacks share, for example one giving the images other
# names. The plain fixtures (plain.sh) use their own Compose file and the same prefix.

STACK_PORT=${CONTRAST_CHECKS_PORT:-18080}
STACK_PREFIX=${CONTRAST_CHECKS_PREFIX:-contrast-checks}
STACK_COMPOSE_FILE=${CONTRAST_CHECKS_COMPOSE_FILE:-docker-compose.yml}
STACK_COMPOSE_EXTRA=${CONTRAST_CHECKS_COMPOSE_EXTRA:-}
STACK_PROJECT=""
# The Compose files of the current project, a folder for the files made for it (removed with it), and whether it is a
# plain fixture.
STACK_FILES=() STACK_WORK="" STACK_PLAIN=""
STACK_TIMEOUT=${CONTRAST_CHECKS_START_TIMEOUT:-1200}
NS=${CONTRAST_CHECKS_NAMESPACE:-SC}
# Sign-in for iris session: "os" signs in as irisowner with no password; "password" signs in as SuperUser, with the
# name and password as the first two lines of standard input, never an argument.
SIGNIN=${CONTRAST_CHECKS_SIGNIN:-os}

# The Compose file of our own fixtures, as a path.
stack_compose_file() { case $STACK_COMPOSE_FILE in /*) printf '%s\n' "$STACK_COMPOSE_FILE" ;; *) printf '%s\n' "$ROOT/$STACK_COMPOSE_FILE" ;; esac; }
stack_files_own() {
  STACK_FILES=(-f "$(stack_compose_file)")
  [ -z "$STACK_COMPOSE_EXTRA" ] || STACK_FILES+=(-f "$STACK_COMPOSE_EXTRA")
}

compose() {
  [ ${#STACK_FILES[@]} -gt 0 ] || stack_files_own
  docker compose -p "$STACK_PROJECT" "${STACK_FILES[@]}" "$@"
}

stack_ready_to_use() {
  have docker || { echo "docker not found"; return 1; }
  docker compose version >/dev/null 2>&1 || { echo "docker compose not found"; return 1; }
  [ -f "$(stack_compose_file)" ] || { echo "no Compose file at $(stack_compose_file)"; return 1; }
  [ -z "$STACK_COMPOSE_EXTRA" ] || [ -f "$STACK_COMPOSE_EXTRA" ] || { echo "no Compose file at $STACK_COMPOSE_EXTRA"; return 1; }
}

# Builds our two images once per run of run.sh (CONTRAST_CHECKS_NO_BUILD=1 uses what is pulled or built already).
STACK_BUILT=""
stack_build() {
  [ -n "$STACK_BUILT" ] || [ "${CONTRAST_CHECKS_NO_BUILD:-0}" = 1 ] && return 0
  stack_files_own
  STACK_PROJECT="$STACK_PREFIX-build" compose build -q >>"$1" 2>&1 || { echo "docker compose build failed"; return 1; }
  STACK_BUILT=1
}

# stack_new LOG: a fresh project of our own Compose file, named with the prefix, so its volumes are fresh too.
stack_new() {
  STACK_PROJECT="$STACK_PREFIX-$$-$RANDOM"
  stack_files_own
  STACK_WORK="" STACK_PLAIN=""
  stack_live_add
  echo "project $STACK_PROJECT, port $STACK_PORT, files ${STACK_FILES[*]}" >>"$1"
}

# The projects of this run that are up: one line "project<TAB>folder" each in STACK_LIVE_FILE (set by run.sh), added
# when a fixture is made and dropped when it is stopped, so an interrupted run can remove what it left.
STACK_LIVE_FILE=${STACK_LIVE_FILE:-}
stack_live_add() { [ -z "$STACK_LIVE_FILE" ] || printf '%s\t%s\n' "$STACK_PROJECT" "$STACK_WORK" >>"$STACK_LIVE_FILE"; }
stack_live_drop() {
  [ -n "$STACK_LIVE_FILE" ] && [ -f "$STACK_LIVE_FILE" ] || return 0
  awk -F'\t' -v p="$1" '$1 != p' "$STACK_LIVE_FILE" >"$STACK_LIVE_FILE.new" && mv -f "$STACK_LIVE_FILE.new" "$STACK_LIVE_FILE"
}

# stack_remove_project NAME: removes the containers, networks and volumes that carry Compose's label for that one
# project, without its Compose files.
stack_remove_project() {
  local p=$1 kind ids
  ids=$(docker ps -aq --filter "label=com.docker.compose.project=$p" 2>/dev/null)
  [ -z "$ids" ] || docker rm -f $ids >/dev/null 2>&1
  for kind in network volume; do
    ids=$(docker "$kind" ls -q --filter "label=com.docker.compose.project=$p" 2>/dev/null)
    [ -z "$ids" ] || docker "$kind" rm $ids >/dev/null 2>&1
  done
}

# stack_remove_live: every project of this run that is still up removed, with the folder made for it.
stack_remove_live() {
  local p w
  [ -n "$STACK_LIVE_FILE" ] && [ -f "$STACK_LIVE_FILE" ] || return 0
  while IFS=$'\t' read -r p w; do
    [ -n "$p" ] || continue
    say "run.sh: removing fixture project $p"
    stack_remove_project "$p"
    [ -z "$w" ] || rm -rf -- "${w:?}"
  done <"$STACK_LIVE_FILE"
  : >"$STACK_LIVE_FILE"
}

# stack_leftovers: the Compose projects named with the prefix that are on this Docker before the run makes any, one per
# line (the build's project, which leaves nothing running, is not one).
stack_leftovers() {
  have docker || return 0
  { docker ps -a --filter label=com.docker.compose.project --format '{{.Label "com.docker.compose.project"}}' 2>/dev/null
    docker volume ls --filter label=com.docker.compose.project --format '{{.Label "com.docker.compose.project"}}' 2>/dev/null
  } | awk -v p="$STACK_PREFIX-" -v b="$STACK_PREFIX-build" 'index($0, p) == 1 && $0 != b' | LC_ALL=C sort -u
}

# stack_wait_runner_end LOG: waits, up to the start timeout, until the first-start runner is no longer running, so a
# test that reads the whole database (the integrity test) never runs beside a stage that is still writing.
stack_wait_runner_end() {
  local log=$1 t=0 state
  while [ "$t" -lt "$STACK_TIMEOUT" ]; do
    state=$(stack_runner)
    [ "$state" = running ] || { echo "the first-start runner is not running (${state}) after ${t}s more" >>"$log"; return 0; }
    sleep 5; t=$((t + 5))
  done
  echo "timed out after ${STACK_TIMEOUT}s waiting for the first-start runner to end" >>"$log"
  return 1
}

# The settings a fixture starts with: the port; CONTRAST_TEST_MODE as the run was started with, then the profile's
# switches; then CONTRAST_TEST_MODE=1 when the fixture's row asks for test mode (STACK_TEST_MODE, set by fixture_start),
# so one fixture's test mode never reaches the next. A fixture whose row asks for the thin slice's switches (STACK_SLICE)
# gets them last but for test mode; the next fixture gets each of them back as the run was started with. A fixture whose
# row asks for every request logged (STACK_DEBUG) starts with CONTRAST_LOG_LEVEL=debug, and the next one with the log
# level the run was started with.
STACK_TEST_MODE="" STACK_SLICE="" STACK_DEBUG=""
STACK_OUTER_TEST_MODE=${CONTRAST_TEST_MODE-}
STACK_OUTER_TEST_MODE_SET=${CONTRAST_TEST_MODE+1}
STACK_OUTER_LOG_LEVEL=${CONTRAST_LOG_LEVEL-}
STACK_OUTER_LOG_LEVEL_SET=${CONTRAST_LOG_LEVEL+1}
stack_env() {
  export CONTRAST_WEB_PORT="$STACK_PORT"
  if [ -n "$STACK_OUTER_TEST_MODE_SET" ]; then export CONTRAST_TEST_MODE="$STACK_OUTER_TEST_MODE"; else unset CONTRAST_TEST_MODE; fi
  if [ -n "$STACK_OUTER_LOG_LEVEL_SET" ]; then export CONTRAST_LOG_LEVEL="$STACK_OUTER_LOG_LEVEL"; else unset CONTRAST_LOG_LEVEL; fi
  local kv n
  if [ -z "${STACK_SLICE_OUTER+1}" ]; then
    STACK_SLICE_OUTER=$(profile_switches thin-slice | while read -r kv; do n=${kv%%=*}; [ -n "${!n+1}" ] && printf '%s=%s\n' "$n" "${!n}"; done)
  fi
  while read -r kv; do [ -n "$kv" ] && unset "${kv%%=*}"; done < <(profile_switches thin-slice)
  while read -r kv; do [ -n "$kv" ] && export "${kv?}"; done <<<"$STACK_SLICE_OUTER"
  profile_export
  [ -z "$STACK_SLICE" ] || while read -r kv; do [ -n "$kv" ] && export "${kv?}"; done < <(profile_switches thin-slice)
  [ -z "$STACK_TEST_MODE" ] || export CONTRAST_TEST_MODE=1
  [ -z "$STACK_DEBUG" ] || export CONTRAST_LOG_LEVEL=debug
}

stack_create() { stack_env; compose create >>"$1" 2>&1; }
stack_up() { stack_env; compose up -d "${@:2}" >>"$1" 2>&1; }

# stack_down LOG: the project's containers, networks and volumes removed, and the images it built without a name of
# their own (a plain fixture's gateway); our named images stay for the next fixture.
stack_down() {
  [ -n "$STACK_PROJECT" ] || return 0
  compose logs --no-color contrast >>"$1" 2>&1
  [ -z "$STACK_EDGE" ] || { echo "the edge's log:" >>"$1"; compose logs --no-color edge >>"$1" 2>&1; }
  compose down -v --remove-orphans >>"$1" 2>&1
  stack_remove_unnamed_images "$1"
  [ -z "$STACK_WORK" ] || rm -rf -- "${STACK_WORK:?}"
  stack_live_drop "$STACK_PROJECT"
  STACK_PROJECT="" STACK_WORK="" STACK_PLAIN="" STACK_EDGE=""
  stack_files_own
}

# stack_remove_unnamed_images LOG: the images this project built that the Compose file gives no name, which Compose
# calls <project>-<service>: only a run made them, so only they go. An image the Compose file names is never removed
# here, although every start builds it again under this project: a stack of the developer's own that uses the same
# names (the default ones, or those CONTRAST_CHECKS_COMPOSE_EXTRA gives) keeps its three tags through a run.
# docker compose down --rmi local would take those too, since it removes every image the project built last.
stack_remove_unnamed_images() {
  local image
  docker image ls --filter "label=com.docker.compose.project=$STACK_PROJECT" --format '{{.Repository}}:{{.Tag}}' 2>>"$1" |
    while read -r image; do
      case $image in "$STACK_PROJECT"-*) docker image rm "$image" >>"$1" 2>&1 ;; esac
    done
  return 0
}

# The progress lines the container writes: "contrast stage <stage> <state> <seconds>s <detail>".
stack_progress() { compose logs --no-color contrast 2>/dev/null | grep -o 'contrast stage [a-z_]* [a-z]* .*'; }

# stage_verdict STAGE: reads progress lines in the order the runner wrote them and prints "done" when STAGE was done
# (or skipped, as already done) before any stage failed, "failed" when a stage failed first, and nothing while neither
# has happened. A stage after STAGE that fails later does not change a "done".
stage_verdict() {
  awk -v s="$1" '$1 == "contrast" && $2 == "stage" {
    if ($4 == "failed") { print "failed"; exit }
    if ($3 == s && ($4 == "done" || $4 == "skipped")) { print "done"; exit } }'
}

# stack_wait_stage STAGE LOG: waits until STAGE is done and no earlier stage failed: 0 then; 1 when a stage fails
# first, when the runner ends or the container stops without that line, or after the start timeout.
stack_wait_stage() {
  local stage=$1 log=$2 t=0 lines verdict state
  while [ "$t" -lt "$STACK_TIMEOUT" ]; do
    lines=$(stack_progress)
    verdict=$(printf '%s\n' "$lines" | stage_verdict "$stage")
    if [ -z "$verdict" ]; then
      # The runner may have written its last line between the two reads, so the lines are read again once it is over.
      # Before its first line the runner may not have begun yet, so then only a container that is gone ends the wait.
      state=$(stack_runner)
      if [ "$state" = gone ] || { [ -n "$lines" ] && [ "$state" != running ]; }; then
        lines=$(stack_progress); verdict=$(printf '%s\n' "$lines" | stage_verdict "$stage")
        [ -n "$verdict" ] || verdict="ended"
      fi
    fi
    case $verdict in
      done) printf '%s\n' "$lines" >>"$log"; echo "stage $stage done after ${t}s" >>"$log"; return 0 ;;
      failed) printf '%s\n' "$lines" >>"$log"; echo "a stage failed before stage $stage was done" >>"$log"; return 1 ;;
      ended) printf '%s\n' "$lines" >>"$log"; echo "the first-start runner ended (or the container stopped) before stage $stage was done" >>"$log"; return 1 ;;
    esac
    sleep 5; t=$((t + 5))
  done
  echo "timed out after ${STACK_TIMEOUT}s waiting for stage $stage" >>"$log"
  printf '%s\n' "$lines" >>"$log"
  return 1
}

# stack_runner: "running" while the first-start runner is a process in the contrast container, "ended" once it is not,
# "gone" when the container is not running. The runner is the bash that runs the script; the image's entrypoint only
# names the script in its own arguments, so it is not matched.
stack_runner() {
  local procs
  [ -n "$(compose ps -q --status running contrast 2>/dev/null)" ] || { echo gone; return; }
  procs=$(compose top contrast 2>/dev/null) || { echo running; return; }
  if printf '%s\n' "$procs" | grep -Eq 'bash /opt/contrast/scripts/first-start\.sh *$'; then echo running; else echo ended; fi
}

# stack_wait_stopped LOG: waits until the first-start runner has ended, whatever its result: it has printed a progress
# line and is no longer running. For the checks that judge the start's own records, which read them whether a stage
# failed or not.
stack_wait_stopped() {
  local log=$1 t=0 lines state
  while [ "$t" -lt "$STACK_TIMEOUT" ]; do
    lines=$(stack_progress)
    state=$(stack_runner)
    # A container that is gone ends the wait at once, with or without a progress line.
    [ "$state" = gone ] && { printf '%s\n' "$lines" >>"$log"; echo "the contrast container is not running" >>"$log"; return 1; }
    if [ -n "$lines" ] && [ "$state" = ended ]; then
      printf '%s\n' "$lines" >>"$log"; echo "the first-start runner has ended after ${t}s" >>"$log"
      stack_wait_fresh_answer "$log"
      return 0
    fi
    sleep 5; t=$((t + 5))
  done
  echo "timed out after ${STACK_TIMEOUT}s waiting for the first-start runner to end" >>"$log"
  printf '%s\n' "$lines" >>"$log"
  return 1
}

# stack_wait_fresh_answer LOG: the readiness answer is kept for a few seconds before it is computed again, so once the
# runner has ended this waits, up to 60 s, for an answer computed after that, and the tests that read readiness judge
# the start as it ended. Where none comes (a start that never brought the gateway up), the tests judge that too.
stack_wait_fresh_answer() {
  local log=$1 nb t0 code=""
  have python3 || { echo "python3 not found: readiness is read as JSON" >>"$log"; return 0; }
  nb=$(date -u -d "@$(( $(date +%s) + 1 ))" +%Y-%m-%dT%H:%M:%SZ)
  t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt 60 ]; do
    code=$(stack_ready_get "$log.ready.json")
    if [ -s "$log.ready.json" ] && python3 -I -c '
import json, sys
from datetime import datetime
def t(v):
    return datetime.fromisoformat(v.replace("Z", "+00:00"))
try:
    sys.exit(0 if t(str(json.load(sys.stdin).get("checkedAt"))) >= t(sys.argv[1]) else 1)
except ValueError:
    sys.exit(1)' "$nb" <"$log.ready.json"; then
      echo "readiness answered $code with an answer computed after the runner ended" >>"$log"
      return 0
    fi
    sleep 2
  done
  echo "no readiness answer computed after the runner ended within 60s (last answer ${code:-none})" >>"$log"
}

stack_url() { printf 'http://127.0.0.1:%s/contrast/api/v1%s\n' "$STACK_PORT" "$1"; }

# stack_ready_get OUT: GET /health/ready, the answer's body to OUT and its status code printed. Through the gateway's
# published port; on F10 (STACK_EDGE) from the reader on the client network, through the edge; on F11 (STACK_REMOTE)
# at the staging host's address.
STACK_EDGE="" STACK_REMOTE=""
stack_ready_get() {
  local out=$1 answer
  if [ -n "$STACK_REMOTE" ]; then
    curl -s -m 30 -o "$out" -w '%{http_code}' "$STACK_REMOTE/contrast/api/v1/health/ready" 2>/dev/null
  elif [ -n "$STACK_EDGE" ]; then
    answer=$(compose exec -T reader curl -s -m 30 -w '\n%{http_code}' http://edge/contrast/api/v1/health/ready 2>/dev/null)
    printf '%s\n' "$answer" | sed '$d' >"$out"
    printf '%s\n' "$answer" | tail -1
  else
    curl -s -o "$out" -w '%{http_code}' "$(stack_url /health/ready)" 2>/dev/null
  fi
}

# Is the readiness answer ready? 200 with state ok; and, when the second argument is 1, also a 503 whose only failing
# check is bi saying that a part of the dashboards is not there yet: "not built", or the check's own sentences that
# name the part, "Cube <name> is not built." and "KPI <name> is not posted." (stack_wait_ready asks for that only on a
# plain fixture before 10 Dec: our own start prints its ready line only once readiness answers 200, so a fixture of ours
# waits for 200). With a third argument (a UTC time), the answer's checkedAt must not be earlier, so a stored answer
# from before a restart does not count (the answer is kept in ^Contrast.Health("ready")). With READY_HELD naming a
# check (F2's wait released: production, which reports the held worker), the answer must be a 503 in which that check
# fails and no other does, bi's sentences above aside when the second argument is 1.
ready_answer_ok() {
  python3 -I -c '
import json, os, re, sys
from datetime import datetime
code, before = sys.argv[1], sys.argv[2] == "1"
not_before = sys.argv[3] if len(sys.argv) > 3 else ""
try:
    body = json.load(sys.stdin)
except ValueError:
    sys.exit(1)
if not_before:
    def t(v):
        return datetime.fromisoformat(v.replace("Z", "+00:00"))
    try:
        if t(str(body.get("checkedAt"))) < t(not_before):
            sys.exit(1)
    except ValueError:
        sys.exit(1)
failing = [c for c in body.get("checks", []) if c.get("state") != "pass"]
held = os.environ.get("READY_HELD", "")
if held:
    if code != "503" or held not in [c.get("id") for c in failing]:
        sys.exit(1)
    failing = [c for c in failing if c.get("id") != held]
    if not failing:
        sys.exit(0)
elif code == "200" and body.get("state") == "ok":
    sys.exit(0)
def not_there(c):
    d = str(c.get("detail", ""))
    return c.get("id") == "bi" and (d == "not built" or re.fullmatch(r"Cube \S+ is not built\.", d) is not None
                                    or re.fullmatch(r"KPI \S+ is not posted\.", d) is not None)
ok = before and code == "503" and len(failing) == 1 and not_there(failing[0])
sys.exit(0 if ok else 1)' "$@"
}

# stack_wait_ready LOG [NOT_BEFORE]: waits for readiness through the gateway's published port (with NOT_BEFORE, a UTC
# time, an answer checked earlier is not taken); logs the seconds it took. A fixture of our own image waits for 200; a
# plain fixture before 10 Dec also takes bi's not built or not posted, the one failing check (ready_answer_ok).
stack_wait_ready() {
  local log=$1 nb=${2:-} t0 code before=0
  have python3 || { echo "python3 not found: readiness is read as JSON" >>"$log"; return 1; }
  [ -n "$STACK_PLAIN" ] && [[ "$TODAY" < 2026-12-10 ]] && before=1
  t0=$(date +%s)
  while [ $(( $(date +%s) - t0 )) -lt "$STACK_TIMEOUT" ]; do
    code=$(stack_ready_get "$log.ready.json")
    if [ -s "$log.ready.json" ] && ready_answer_ok "$code" "$before" ${nb:+"$nb"} <"$log.ready.json"; then
      echo "ready ($code) after $(( $(date +%s) - t0 ))s" >>"$log"
      cat "$log.ready.json" >>"$log"; echo >>"$log"
      READY_SECONDS=$(( $(date +%s) - t0 ))
      return 0
    fi
    stack_start_failed && { echo "a stage of the first start failed" >>"$log"; break; }
    sleep 5
  done
  echo "not ready; last answer $code" >>"$log"
  [ -f "$log.ready.json" ] && cat "$log.ready.json" >>"$log"
  return 1
}

# stack_start_failed: 0 when a stage of the first start has failed, so a wait for readiness can end early. On our stack
# the progress lines say so; a plain fixture prints none, so there its stage rows are read through Contrast.Setup in
# iris session (plain.sh's plain_stage_rows; an instance without Contrast.Setup has no rows and never reads failed).
stack_start_failed() {
  [ -z "$STACK_REMOTE" ] || return 1
  if [ -n "$STACK_PLAIN" ]; then
    plain_stage_rows product_loop | awk '$2 == "failed" { f = 1 } END { exit !f }'
  else
    stack_progress | grep -q '^contrast stage [a-z_]* failed '
  fi
}

# Where the instance keeps the administrators' password: our first start's file, or the plain fixture's own.
stack_admin_file() { if [ -n "$STACK_PLAIN" ]; then echo /durable/fixture/admin-password.txt; else echo /durable/contrast/admin-password.txt; fi; }

# iris_run LOG: ObjectScript on standard input, run by iris session in the contrast container.
iris_run() {
  local log=$1
  if [ "$SIGNIN" = password ]; then
    local pw
    if [ -n "${CONTRAST_ADMIN_PASSWORD:-}" ]; then pw=$CONTRAST_ADMIN_PASSWORD
    else pw=$(compose exec -T contrast cat "$(stack_admin_file)" 2>/dev/null); fi
    { printf 'SuperUser\n%s\n' "$pw"; cat; } | compose exec -T contrast iris session IRIS -U "$NS" 2>&1 | tee -a "$log"
  else
    compose exec -T contrast iris session IRIS -U "$NS" 2>&1 | tee -a "$log"
  fi
}

# The 17 SC_Data tables the contest data loads, as Contrast.Import.Check.Files() lists them. The schema holds other
# tables of the product's own (16 on the pinned image, empty), which a load never touches, so the mark leaves them out.
MARK_TABLES="Location Carrier Product Customer Supplier InventoryThreshold ProductInventory SalesOrder SalesOrderLine
SalesShipment SalesShipmentLine PurchaseOrder PurchaseOrderLine SupplyShipment SupplyShipmentLine DemandPlan BOM"

# iris_mark LOG: one line "MARK table rows" per loaded table (MARK_TABLES), and "MARK %SQL_Diag.Result <newest id>",
# for the proof that no second load ran. mark_complete checks a mark before it is compared.
iris_mark() {
  { printf ' set tables="%s"\n' "$(echo $MARK_TABLES)"; cat <<'OS'
 write !
 for i=1:1:$length(tables," ") { set t=$piece(tables," ",i), c=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) AS n FROM SC_Data."_t) write "MARK ",t," ",$select(c.%SQLCODE<0:"error",c.%Next():+c.%Get("n"),1:"error"),! }
 set d=##class(%SQL.Statement).%ExecDirect(,"SELECT MAX(ID) AS n FROM %SQL_Diag.Result") write !,"MARK %SQL_Diag.Result ",$select(d.%SQLCODE<0:"error",d.%Next():+d.%Get("n"),1:"error"),!
 halt
OS
  } | iris_run "$1" | grep '^MARK ' | sort
}

# mark_complete FILE LOG: the mark holds each of the 17 loaded tables once, each with rows (F1 loads all 17), and the
# %SQL_Diag line. A line for any other table is not counted.
mark_complete() {
  local f=$1 log=$2 tables empty diag
  tables=$(awk -v l="$MARK_TABLES" 'BEGIN { n = split(l, a, /[ \n]+/); for (i = 1; i <= n; i++) if (a[i] != "") w[a[i]] = 1 }
    ($2 in w) && !seen[$2]++ { c++ } END { print c + 0 }' "$f")
  empty=$(awk -v l="$MARK_TABLES" 'BEGIN { n = split(l, a, /[ \n]+/); for (i = 1; i <= n; i++) if (a[i] != "") w[a[i]] = 1 }
    ($2 in w) && !($3 ~ /^[0-9]+$/ && $3 > 0)' "$f" | wc -l | tr -d ' ')
  diag=$(awk '$2 == "%SQL_Diag.Result" && $3 ~ /^[0-9]+$/' "$f" | wc -l | tr -d ' ')
  if [ "$tables" = 17 ] && [ "$empty" = 0 ] && [ "$diag" = 1 ]; then return 0; fi
  echo "incomplete mark ($f): $tables of the 17 loaded SC_Data tables, $empty without rows, $diag %SQL_Diag lines (want 1)" >>"$log"
  return 1
}
