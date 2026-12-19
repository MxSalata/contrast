# The fixtures of the list of acceptance checks that the harness makes. Sourced by run.sh.
# fixture_start CODE LOG WAIT: makes the fixture, then waits as its id-table row says (fixture_wait); 0 when the fixture
# is up and its wait was met; 1 when making it failed or the wait was not met; 3 when the harness does not make it yet.
# "The pinned image" is our image built on the pinned product image here: the docker-compose.yml of the tree.
# F2 is F1 after the release of the orders due now, made through the routes; F5 a demo install with two visitors, and
# F5-max3 the same with room for three visitors at most, and F5-ahead the same with each new or reset visitor's workspace
# analysed as it is made (CONTRAST_MAX_ANALYSES_AHEAD=4); F1-nofigure F1 whose stored humidity figure was taken away;
# F7-badload a first start that stage data stops, before any base workspace is made; F7-monday a first start whose
# scenarios leave friday out, which stage workspace refuses; F0-bare F1 whose base workspace
# was then taken away with everything written for it, so its stages up to data are done and it holds no base workspace.
# F0, F1 and F7 are made the same way, a fresh first start with every default: what tells them apart is the wait of the
# row that names them. F7-readme is F7 started by the README's own start lines. The fixtures of the plain product image
# (plain-empty, F8 and the install fixtures) are plain.sh's; plain-failat, the install on plain-empty that stops at the
# fail point before stage workspace, is made here from plain.sh's steps.

# shellcheck source=/dev/null
. "$LIB_DIR/plain.sh"

# A fixture of the id table may carry modifiers after its code, each after a +: "test" starts it with
# CONTRAST_TEST_MODE=1 (the checks that call a test hook), "fresh" gives the row a fixture of its own, never shared with
# the row before it, "slice" starts it with the switches of profile thin-slice whatever the run's profile (a check
# built for the thin slice's routes), "class" gives the consecutive rows of one test class a fixture of their own that
# they share (a class written to run its methods in any order on one instance), and "share" gives the consecutive rows
# written with it one fixture of their own whatever their class (test classes that each need such an instance and can
# have the same one). "debug" starts it with CONTRAST_LOG_LEVEL=debug, so every request the instance answers writes a
# log line with its correlation id (a step that waits for a page's request reads it there). F1+test+fresh is a fresh F1
# in test mode; when a fixture is written both +fresh and +class or +share, +fresh wins.
FIXTURE_MODIFIERS="test fresh slice class share debug"
fixture_code() { printf '%s\n' "${1%%+*}"; }
fixture_modifiers() { case $1 in *+*) printf '%s\n' "${1#*+}" | tr '+' '\n' ;; esac; }
fixture_has() { fixture_modifiers "$1" | grep -qx "$2"; }
fixture_modifiers_known() {
  local m
  for m in $(fixture_modifiers "$1"); do case " $FIXTURE_MODIFIERS " in *" $m "*) ;; *) return 1 ;; esac; done
}

fixture_known() {
  fixture_modifiers_known "$1" || return 1
  case $(fixture_code "$1") in
    F0|F1|F7|F7-readme|F7-died|F0-changed|F1-changed|F1-restart|F1-nofigure|F7-badload|F7-monday|F0-bare|F2|F5|F5-max3|F5-ahead|F9|F9-rules|F9-budget0|F1-key|F1-lastday|F10|F11|plain-failat|F8-after-AC-55) return 0 ;;
    *) plain_known "$(fixture_code "$1")" ;;
  esac
}

# fixture_wait WAIT LOG: stage:NAME, ready, released or stopped (the id table's header says what each means). Each gives
# up after the start timeout, and only stopped takes a start whose runner failed. released is F2's: readiness passes but
# for the one check production, which reports the hand-off worker F2 holds.
FIXTURE_CODE=""
fixture_wait() {
  local wait=$1 log=$2
  echo "wait $wait" >>"$log"
  if [ -n "$STACK_PLAIN" ]; then plain_wait "$wait" "$log"; return; fi
  case $wait in
    stage:?*) stack_wait_stage "${wait#stage:}" "$log" ;;
    ready)    stack_wait_ready "$log" ;;
    released) [ "$FIXTURE_CODE" = F2 ] || { echo "the wait released is F2's, not ${FIXTURE_CODE:-this fixture}'s" >>"$log"; return 1; }
              READY_HELD=production stack_wait_ready "$log" ;;
    stopped)  stack_wait_stopped "$log" ;;
    "")       echo "the id table's row names no wait for this fixture" >>"$log"; return 1 ;;
    *)        echo "unknown wait $wait" >>"$log"; return 1 ;;
  esac
}

fixture_start() {
  local spec=$1 log=$2 wait=${3:-} why t0 code
  fixture_known "$spec" || { echo "fixture $spec is not made by the harness yet" >>"$log"; return 3; }
  code=$(fixture_code "$spec"); FIXTURE_CODE=$code
  STACK_TEST_MODE=""
  if fixture_has "$spec" test; then STACK_TEST_MODE=1; echo "test mode: CONTRAST_TEST_MODE=1" >>"$log"; fi
  STACK_DEBUG=""
  if fixture_has "$spec" debug; then STACK_DEBUG=1; echo "every request logged: CONTRAST_LOG_LEVEL=debug" >>"$log"; fi
  STACK_SLICE=""
  if fixture_has "$spec" slice; then STACK_SLICE=1; echo "the thin slice's switches: $(profile_switches thin-slice | paste -sd' ' -)" >>"$log"; fi
  STACK_EDGE="" STACK_REMOTE=""
  if [ "$code" = F11 ]; then
    [ -n "$wait" ] || { echo "the id table's row names no wait for this fixture" >>"$log"; return 1; }
    fixture_staging "$log" && fixture_wait "$wait" "$log"; return
  fi
  if plain_known "$code"; then
    [ -n "$wait" ] || { echo "the id table's row names no wait for this fixture" >>"$log"; return 1; }
    plain_start "$code" "$log" && fixture_wait "$wait" "$log"; return
  fi
  if [ "$code" = F8-after-AC-55 ]; then
    [ -n "$wait" ] || { echo "the id table's row names no wait for this fixture" >>"$log"; return 1; }
    fixture_after_uninstall "$log" && fixture_wait "$wait" "$log"; return
  fi
  if [ "$code" = plain-failat ]; then
    [ -n "$wait" ] || { echo "the id table's row names no wait for this fixture" >>"$log"; return 1; }
    fixture_plain_failat "$log" && fixture_wait "$wait" "$log"; return
  fi
  if ! why=$(stack_ready_to_use); then echo "$why" >>"$log"; return 1; fi
  # F7-readme builds nothing beforehand: the README's own start line builds the images, as it does on a clean machine.
  if [ "$code" != F7-readme ]; then stack_build "$log" || return 1; fi
  stack_new "$log"
  t0=$(date +%s)
  case $code in
    F0|F1|F7)      # a fresh first start with every default; F7 is a clean machine with our image pulled, where the
                   # check itself makes the first start
      stack_up "$log" ;;
    F7-readme)     # S-2: F7 started by the README's start lines as printed
      fixture_readme "$log" ;;
    F0-changed|F1-changed)   # AC-2: one byte of salesOrders.csv changed, put in with docker cp
      fixture_changed_file "$log" ;;
    F1-restart)    # AC-4: F1, the mark, a restart, readiness again
      fixture_restart "$log" ;;
    F7-died)       # AC-54.1's second F7: the died load
      fixture_died_load "$log" ;;
    F1-nofigure)   # F1, ready, then the base workspace's stored humidity figure taken away
      fixture_no_figure "$log" ;;
    F7-badload)    # a fresh first start with CONTRAST_LOAD_DATA=2, which is no load mode: stage data refuses it, so the
                   # start stops before data is loaded and stage workspace never runs
      fixture_bad_load "$log" ;;
    F7-monday)     # AC-54.3: a fresh first start with CONTRAST_SCENARIOS=monday, which leaves friday out: stage
                   # workspace refuses it, and readiness check mode fails
      echo "F7-monday: CONTRAST_SCENARIOS=monday" >>"$log"
      ( export CONTRAST_SCENARIOS=monday; stack_up "$log" ) ;;
    F0-bare)       # F1, ready, then the base workspace and everything written for it taken away
      fixture_bare "$log" ;;
    F2)            # F1 after the release of the 94 ready orders due now, through POST /releases/preview and
                   # POST /releases, the worker held
      fixture_after_release "$log" ;;
    F5)            # a demo install with two visitors
      fixture_visitors "$log" "" ;;
    F5-max3)       # the same with CONTRAST_MAX_VISITORS=3
      fixture_visitors "$log" 3 ;;
    F5-ahead)      # the same with CONTRAST_MAX_ANALYSES_AHEAD=4: a visitor's workspace has its shortage analysed as it is made
      fixture_visitors "$log" "" 4 ;;
    F9|F9-rules|F9-budget0|F1-key)   # the model's settings: the live branch on the stub, and its variants
      fixture_ai "$log" "$code" ;;
    F1-lastday)    # F1 started with CONTRAST_SHELF_LIFE_LAST_DAY=counts, the other reading: a lot expiring on the
                   # last day of the shelf life may ship
      echo "F1-lastday: CONTRAST_SHELF_LIFE_LAST_DAY=counts" >>"$log"
      ( export CONTRAST_SHELF_LIFE_LAST_DAY=counts; stack_up "$log" ) ;;
    F10)           # a demo start behind the public demo's edge, reached only from a client network
      fixture_edge "$log" ;;
  esac || return 1
  fixture_wait "$wait" "$log" || return 1
  # T-AC52 is the time from up to readiness of a fresh start with every default, so only F1 waiting for readiness records
  # it, and never F1 in test mode.
  if [ "$spec" = F1 ] && [ "$wait" = ready ]; then
    timing_record T-AC52 ready_after_up "$(( $(date +%s) - t0 ))" "$log"
  fi
}

fixture_stop() { if [ -n "$STACK_REMOTE" ]; then STACK_REMOTE=""; echo "F11 is not ours to stop" >>"$1"; else stack_down "$1"; fi; }

# F9: F1 in test mode with the live branch on the stub, the model's test double, which answers only in test mode:
# CONTRAST_AI_MODE=live, CONTRAST_AI_PROVIDER=stub, CONTRAST_AI_MODEL=stub-ranker and a dummy CONTRAST_AI_KEY (a
# placeholder, never a key). F9-rules is F9 with CONTRAST_AI_MODE=rules, F9-budget0 F9 with a daily budget of 0 dollars,
# and F1-key F1 with only a key and a model set, the mode left at its default. The log names each setting, the key by
# whether it is set.
FIXTURE_AI_KEY=dummy-not-a-key
fixture_ai() {
  local log=$1 code=$2 kv=()
  case $code in
    F9|F9-rules|F9-budget0)
      STACK_TEST_MODE=1; echo "test mode: CONTRAST_TEST_MODE=1 (the stub answers only in test mode)" >>"$log"
      kv=(CONTRAST_AI_MODE=live CONTRAST_AI_PROVIDER=stub CONTRAST_AI_MODEL=stub-ranker)
      [ "$code" = F9-rules ] && kv=(CONTRAST_AI_MODE=rules "${kv[@]:1}")
      [ "$code" = F9-budget0 ] && kv+=(CONTRAST_AI_DAILY_BUDGET_USD=0) ;;
    F1-key) kv=(CONTRAST_AI_MODEL=stub-ranker) ;;
  esac
  echo "$code: ${kv[*]} CONTRAST_AI_KEY set (a placeholder, not a key)" >>"$log"
  ( export "${kv[@]}" CONTRAST_AI_KEY="$FIXTURE_AI_KEY"; stack_up "$log" )
}

# F11: the staging host, a known address in CONTRAST_CHECKS_STAGING_URL (https://<hostname>, no path, set by whoever
# runs run.sh and never written in a tracked file). Nothing is made or stopped here: the address is checked, and the
# wait ready reads GET <address>/contrast/api/v1/health/ready until it answers 200. With the address unset the fixture
# is not made; run.sh skips its rows before any start, saying why, and they count as not built.
fixture_staging() {
  local log=$1 url=${CONTRAST_CHECKS_STAGING_URL:-}
  [ -n "$url" ] || { echo "F11 needs the staging host's address: CONTRAST_CHECKS_STAGING_URL is not set" >>"$log"; return 1; }
  [[ $url =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] ||
    { echo "CONTRAST_CHECKS_STAGING_URL must be https://<hostname> with no path, not $url" >>"$log"; return 1; }
  STACK_REMOTE=$url STACK_PROJECT=""
  echo "F11: the staging host at $url; nothing made here" >>"$log"
}

# F10, first form: a demo start (CONTRAST_DEMO=1; the first start generates the administrators' password) with one new
# visitor an hour per address, lowered so that each client's own address is seen to count, and the public demo's edge
# in front of it with no tunnel (edge-compose.yml, edge-f10.conf): the gateway publishes no port, the edge runs
# config/edge/contrast.conf on the gateway's network and on a client network, and readiness is read through the edge
# from a reader on that client network. Every container, network and volume is of the fixture's project.
FIXTURE_EDGE_VISITORS_PER_ADDRESS_HOUR=1
fixture_edge() {
  local log=$1
  [ -f "$ROOT/config/edge/contrast.conf" ] || { echo "F10 needs the edge's file config/edge/contrast.conf" >>"$log"; return 1; }
  STACK_EDGE=1; STACK_FILES+=(-f "$LIB_DIR/edge-compose.yml")
  echo "F10: demo mode: CONTRAST_DEMO=1; visitor limit lowered: CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR=$FIXTURE_EDGE_VISITORS_PER_ADDRESS_HOUR (shipped: ten an hour); the edge in front, files ${STACK_FILES[*]}" >>"$log"
  export CONTRAST_CHECKS_EDGE_ROOT="$ROOT"
  ( export CONTRAST_DEMO=1 CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR=$FIXTURE_EDGE_VISITORS_PER_ADDRESS_HOUR
    stack_up "$log" ) || return 1
  echo "F10: the edge's client network ${STACK_PROJECT}_client; the edge answers there as http://edge/" >>"$log"
}

# AC-2's copy: docker compose create, the image's own salesOrders.csv copied out of the created container, one byte of
# it changed, copied back with docker cp, then start. The file is read from the container, never from the tree, which
# need not hold the data files: the build fetches them.
FIXTURE_DATASET_DIR=/opt/contrast/app/data/dataset
fixture_changed_file() {
  local log=$1 dir f cid rc=0
  stack_create "$log" || return 1
  cid=$(compose ps -a -q contrast)
  [ -n "$cid" ] || { echo "no contrast container was created" >>"$log"; return 1; }
  dir=$(mktemp -d)
  f="$dir/salesOrders.csv"
  if ! docker cp "$cid:$FIXTURE_DATASET_DIR/salesOrders.csv" "$f" >>"$log" 2>&1 || [ ! -s "$f" ]; then
    echo "salesOrders.csv could not be copied out of the container's $FIXTURE_DATASET_DIR" >>"$log"; rm -rf -- "${dir:?}"; return 1
  fi
  cp "$f" "$dir/salesOrders.csv.image"
  # Flip the first digit of the file to another digit: one byte changed, the size kept.
  python3 -I -c '
import sys
p = sys.argv[1]; b = bytearray(open(p, "rb").read())
i = next(i for i, c in enumerate(b) if 48 <= c <= 57)
b[i] = 48 + (b[i] - 48 + 1) % 10
open(p, "wb").write(bytes(b))' "$f" || rc=1
  if [ "$rc" = 0 ] && [ "$(cmp -l "$dir/salesOrders.csv.image" "$f" | wc -l | tr -d ' ')" = 1 ]; then
    echo "changed one byte of the image's salesOrders.csv: $(cmp "$dir/salesOrders.csv.image" "$f" | head -1)" >>"$log"
    docker cp "$f" "$cid:$FIXTURE_DATASET_DIR/salesOrders.csv" >>"$log" 2>&1 || rc=1
  else
    echo "salesOrders.csv could not be changed in exactly one byte" >>"$log"; rc=1
  fi
  rm -rf -- "${dir:?}"
  [ "$rc" = 0 ] || return 1
  stack_up "$log" --no-recreate
}

# F7-readme (S-2): F7 started by the README's start lines, read from README.md as printed: the first fenced block whose
# first line is "git clone <address>" and which holds a "docker compose up" line. The public repository may not exist
# yet, so the clone comes from the tree under test: from CONTRAST_CHECKS_CLONE_URL when it is set, otherwise from a bare
# copy of the tree's commit named as the printed address names its repository, so the printed cd line finds its folder.
# Only that address is changed; every other line runs as printed, in order, in one bash that stops at the first line
# that fails. The project, the port and the profile's switches reach Compose only through the environment
# (COMPOSE_PROJECT_NAME, CONTRAST_WEB_PORT and the switches of stack_env), and CONTRAST_CHECKS_COMPOSE_EXTRA, when set,
# through COMPOSE_FILE. The lines' exit code and seconds are logged; a non-zero exit fails the fixture, after
# ./scripts/preflight.sh has run in the clone and its lines have gone to the log, as the README's reader would run it.
FIXTURE_README=README.md
fixture_readme() {
  local log=$1 lines url name src block start rc t0 extra=""
  have git || { echo "git not found: the README's first line clones the repository" >>"$log"; return 1; }
  lines=$(fixture_readme_lines "$ROOT/$FIXTURE_README")
  [ -n "$lines" ] || { echo "$FIXTURE_README has no fenced block whose first line is git clone <address> and which holds a docker compose up line: its start lines cannot be read as printed" >>"$log"; return 1; }
  echo "the start lines of $FIXTURE_README as printed:" >>"$log"; printf '%s\n' "$lines" | sed 's/^/  /' >>"$log"
  url=$(printf '%s\n' "$lines" | head -1 | awk '{ print $3 }')
  name=${url%/}; name=${name##*/}; name=${name%.git}
  STACK_WORK=$(mktemp -d); stack_live_drop "$STACK_PROJECT"; stack_live_add
  if [ -n "${CONTRAST_CHECKS_CLONE_URL:-}" ]; then
    src=$CONTRAST_CHECKS_CLONE_URL
    echo "the clone's address from CONTRAST_CHECKS_CLONE_URL: $src" >>"$log"
  else
    src="$STACK_WORK/source/$name.git"
    fixture_readme_source "$src" "$log" || return 1
  fi
  block=$(printf 'git clone %q\n' "$src"; printf '%s\n' "$lines" | tail -n +2)
  if [ -n "$STACK_COMPOSE_EXTRA" ]; then
    extra="$(cd "$(dirname "$STACK_COMPOSE_EXTRA")" && pwd)/$(basename "$STACK_COMPOSE_EXTRA")"
    echo "the Compose file laid over the clone's: COMPOSE_FILE=docker-compose.yml:$extra" >>"$log"
  fi
  start="$STACK_WORK/start"; mkdir -p "$start"
  echo "run in $start with COMPOSE_PROJECT_NAME=$STACK_PROJECT CONTRAST_WEB_PORT=$STACK_PORT and the profile's switches:" >>"$log"
  printf '%s\n' "$block" | sed 's/^/  /' >>"$log"
  t0=$(date +%s)
  ( cd "$start" || exit 1
    stack_env; export COMPOSE_PROJECT_NAME="$STACK_PROJECT"
    if [ -n "$extra" ]; then export COMPOSE_FILE="docker-compose.yml:$extra"; else unset COMPOSE_FILE; fi
    bash -e -c "$block" ) >>"$log" 2>&1
  rc=$?
  echo "the start lines exited $rc after $(( $(date +%s) - t0 ))s" >>"$log"
  STACK_FILES=(-f "$start/$name/docker-compose.yml"); [ -z "$extra" ] || STACK_FILES+=(-f "$extra")
  [ "$rc" = 0 ] && return 0
  if [ -f "$start/$name/scripts/preflight.sh" ]; then
    echo "the start failed, so ./scripts/preflight.sh runs next, as the README's reader would run it:" >>"$log"
    ( cd "$start/$name" || exit 1; stack_env; bash ./scripts/preflight.sh ) >>"$log" 2>&1
    echo "./scripts/preflight.sh exited $?" >>"$log"
  else
    echo "the start failed, and the clone holds no scripts/preflight.sh to run next" >>"$log"
  fi
  return 1
}

# fixture_readme_lines FILE: the lines of the first fenced block of FILE whose first line is "git clone <address>" and
# which holds a line starting "docker compose up", without carriage returns; nothing when there is none.
fixture_readme_lines() {
  [ -f "$1" ] || return 0
  tr -d '\r' <"$1" | awk '
    /^```/ { if (!inb) { inb = 1; n = 0; next }
             inb = 0
             if (n > 0 && b[1] ~ /^git clone [^ ]+$/) { up = 0; for (i = 1; i <= n; i++) if (b[i] ~ /^docker compose up/) up = 1
                                                       if (up) { for (i = 1; i <= n; i++) print b[i]; exit } }
             next }
    inb { b[++n] = $0 }'
}

# fixture_readme_source BARE LOG: a bare repository at BARE holding the tree's commit as its branch main. A tree that is
# no git checkout is first committed as it is, evidence/ aside, in a repository of its own under the fixture's folder;
# a checkout with changes gives its commit alone, and the log says so.
fixture_readme_source() {
  local bare=$1 log=$2 from=$ROOT
  if git -C "$ROOT" rev-parse --verify -q HEAD >/dev/null 2>&1; then
    [ -z "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ] ||
      echo "the tree differs from its commit: the clone holds commit $(git -C "$ROOT" rev-parse --short HEAD) without those changes" >>"$log"
  else
    from="$STACK_WORK/tree"
    mkdir -p "$from" && tar -C "$ROOT" --exclude=./evidence --exclude=./.git -cf - . | tar -x -C "$from" &&
      git -C "$from" init -q && git -C "$from" add -A &&
      git -C "$from" -c user.name="contrast checks" -c user.email=checks@localhost commit -q -m "The tree under test." ||
      { echo "the tree, no git checkout, could not be committed for the clone" >>"$log"; return 1; }
    echo "the tree is no git checkout: its files, evidence/ aside, committed in $from for the clone" >>"$log"
  fi
  git init -q --bare "$bare" && git -C "$bare" fetch -q "$from" HEAD:refs/heads/main && git -C "$bare" symbolic-ref HEAD refs/heads/main ||
    { echo "the bare copy of the tree's commit could not be made at $bare" >>"$log"; return 1; }
  echo "the clone's source: a bare copy of commit $(git -C "$bare" rev-parse --short HEAD) at $bare" >>"$log"
}

# plain-failat (AC-54.3): plain-empty in test mode with the fail point before stage workspace set, then the README's
# install with the load on (plain.sh's install, its output kept). Made only when the package manager lists the package,
# stage workspace's row reads failed, readiness answers 503, the point has been cleared and no stage row reads workspace
# done; then the row-count mark, the stage states noted by the instance tests' Contrast.Test.Setup:MarkStoppedStart (for
# TestStoppedStart, which judges what the second install changed), the install again, and the mark again, which must be
# unchanged, as fixture_restart compares it: no second load. Each of plain.sh's steps is called as it is.
FIXTURE_FAILAT_POINT=stage_workspace
fixture_plain_failat() {
  local log=$1 why
  STACK_TEST_MODE=1; echo "test mode: CONTRAST_TEST_MODE=1 (the fail points are read only in test mode)" >>"$log"
  if ! why=$(plain_ready_to_use); then echo "$why" >>"$log"; return 1; fi
  plain_new "$log"
  plain_up "$log" && plain_users "$log" && plain_gateway "$log" && plain_ipm "$log" && plain_module "$log" &&
    plain_counts "$log" empty && plain_nothing_ours "$log" || return 1
  sed "s/@POINT@/$FIXTURE_FAILAT_POINT/g" <<'OS' | plain_session SC "$log" | tr -d '\r' | grep -qx 'FAILAT-SET 1' || { echo "the fail point $FIXTURE_FAILAT_POINT could not be set" >>"$log"; return 1; }
 set ^Contrast.TestFailAt("@POINT@")=1 write !,"FAILAT-SET ",$data(^Contrast.TestFailAt("@POINT@")),! halt
OS
  echo "the fail point set: ^Contrast.TestFailAt(\"$FIXTURE_FAILAT_POINT\")" >>"$log"
  plain_install "$log" 1 || return 1
  fixture_failat_stopped "$log" || return 1
  iris_mark "$log" >"$log.mark-before"; mark_complete "$log.mark-before" "$log" || return 1
  instance_load "$log" || return 1
  iris_run "$log" <<'OS' | tr -d '\r' | grep -q '^NOTED 1' || { echo "Contrast.Test.Setup:MarkStoppedStart did not succeed" >>"$log"; return 1; }
 set sc=##class(Contrast.Test.Setup).MarkStoppedStart() write !,"NOTED ",+$system.Status.IsOK(sc),! if 'sc { write "ERROR ",$system.Status.GetErrorText(sc),! } halt
OS
  echo "the stage states at the stop noted by Contrast.Test.Setup:MarkStoppedStart; the install again:" >>"$log"
  plain_install "$log" 1 || return 1
  iris_mark "$log" >"$log.mark-after"; mark_complete "$log.mark-after" "$log" || return 1
  if cmp -s "$log.mark-before" "$log.mark-after"; then
    echo "no second load: every SC_Data row count and the newest %SQL_Diag row unchanged by the install again" >>"$log"
  else
    echo "SECOND LOAD: the mark changed" >>"$log"; diff "$log.mark-before" "$log.mark-after" >>"$log"; return 1
  fi
}

# fixture_failat_stopped LOG: the first install of plain-failat stopped at the fail point: stage workspace's row reads
# failed (and so not done), readiness answers 503 and the point has been cleared. Each that does not hold is logged,
# and any of them fails the fixture.
fixture_failat_stopped() {
  local log=$1 rows ws code point bad=0
  rows=$(plain_stage_rows product_loop)
  echo "stage rows after the install that stopped: $(printf '%s\n' "$rows" | paste -sd';' -)" >>"$log"
  ws=$(printf '%s\n' "$rows" | awk '$1 == "workspace" { print $2 }')
  [ "$ws" = failed ] || { echo "stage workspace's row reads ${ws:-no row}, not failed: the install did not stop at the fail point" >>"$log"; bad=1; }
  code=$(stack_ready_get "$log.ready.json")
  echo "readiness after the stop answered ${code:-nothing}" >>"$log"
  [ "$code" = 503 ] || { echo "readiness did not fail with 503 after the stop" >>"$log"; bad=1; }
  point=$(sed "s/@POINT@/$FIXTURE_FAILAT_POINT/g" <<'OS' | plain_session SC "$log" | tr -d '\r' | awk '$1 == "FAILAT-LEFT" { print $2 }'
 write !,"FAILAT-LEFT ",$data(^Contrast.TestFailAt("@POINT@")),! halt
OS
)
  [ "$point" = 0 ] || { echo "the fail point $FIXTURE_FAILAT_POINT was not cleared (\$data ${point:-unread})" >>"$log"; bad=1; }
  [ "$bad" = 0 ] && echo "the install stopped at the fail point: workspace failed, readiness 503, the point cleared" >>"$log"
  [ "$bad" = 0 ]
}

# AC-4: F1, then the mark, then docker compose restart contrast, then readiness (T-AC4 measured here).
fixture_restart() {
  local log=$1 t0
  stack_up "$log" && stack_wait_ready "$log" || return 1
  iris_mark "$log" >"$log.mark-before"; mark_complete "$log.mark-before" "$log" || return 1
  t0=$(date +%s)
  compose restart contrast >>"$log" 2>&1 || return 1
  # Readiness after the restart counts only with a checkedAt from after it: the stored answer survives the restart.
  stack_wait_ready "$log" "$(date -u -d "@$t0" +%Y-%m-%dT%H:%M:%SZ)" || return 1
  timing_record T-AC4 ready_after_restart "$(( $(date +%s) - t0 ))" "$log"
  iris_mark "$log" >"$log.mark-after"; mark_complete "$log.mark-after" "$log" || return 1
  if cmp -s "$log.mark-before" "$log.mark-after"; then
    echo "no second load: every SC_Data row count and the newest %SQL_Diag row unchanged" >>"$log"
  else
    echo "SECOND LOAD: the mark changed" >>"$log"; diff "$log.mark-before" "$log.mark-after" >>"$log"; return 1
  fi
}

# AC-54.1's died load, steps 1 to 3. Step 4 (TestDiedLoad, then TestReadiness) is the part's next test rows.
fixture_died_load() {
  local log=$1
  # 1. A fresh F7 with CONTRAST_LOAD_DATA=0, which loads nothing, so all 17 tables are empty; wait until the runner ends.
  CONTRAST_LOAD_DATA=0 stack_up "$log" && stack_wait_stopped "$log" || return 1
  # 2. One row inserted into one of the 17 tables, stage data's row set to running. The method is in the instance tests'
  # classes, so they are loaded first; they stay in the instance's database for the tests after the next start.
  instance_load "$log" || return 1
  iris_run "$log" <<'OS' | grep -q '^PREPARED 1' || { echo "PrepareDiedLoad did not succeed" >>"$log"; return 1; }
 set sc=##class(Contrast.Test.Setup).PrepareDiedLoad() write !,"PREPARED ",+$system.Status.IsOK(sc),! if 'sc { write "ERROR ",$system.Status.GetErrorText(sc),! } halt
OS
  # 3. docker compose up -d again with CONTRAST_LOAD_DATA at its default, which re-creates contrast on the same volume.
  # The row's wait (stopped) then waits until the runner of that start has ended.
  ( unset CONTRAST_LOAD_DATA; stack_up "$log" --force-recreate contrast )
}

# F1-nofigure: F1 once readiness passes, then the base workspace's stored humidity figure deleted, so its plan holds
# fewer than its four figures, as a plan stored before that figure was kept does. The weather pass only updates that
# row, so nothing makes it again. The row's wait then reads readiness once more. The row is counted before the delete
# (one) and after it (none), so a delete that finds nothing does not make the fixture.
fixture_no_figure() {
  local log=$1
  stack_up "$log" && stack_wait_ready "$log" || return 1
  iris_run "$log" <<'OS' | grep -q '^FIGURES 1 0$' || { echo "the humidity figure could not be taken away (one row before, none after)" >>"$log"; return 1; }
 set w="FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity'"
 set b=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) AS n "_w), b=$select(b.%SQLCODE<0:"error",b.%Next():+b.%Get("n"),1:"error")
 set d=##class(%SQL.Statement).%ExecDirect(,"DELETE "_w), c=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) AS n "_w)
 write !,"FIGURES ",b," ",$select(d.%SQLCODE<0:"error",c.%SQLCODE<0:"error",c.%Next():+c.%Get("n"),1:"error"),!
 halt
OS
  echo "the base workspace's stored humidity figure taken away" >>"$log"
}

# F7-badload: a fresh first start with CONTRAST_LOAD_DATA=2, then, once its runner has ended, the proof that it is the
# state its rows ask for: stage data failed saying the value is no load mode, no stage after it wrote a line, and the
# instance holds no base workspace. Anything else fails the fixture, so a load mode 2 that became valid, or a setting
# renamed, never runs the reads before data on a start that went further.
fixture_bad_load() {
  local log=$1 lines
  CONTRAST_LOAD_DATA=2 stack_up "$log" && stack_wait_stopped "$log" || return 1
  lines=$(stack_progress)
  printf '%s\n' "$lines" | grep -q '^contrast stage data failed .*CONTRAST_LOAD_DATA=2 is not a load mode' \
    || { echo "stage data did not stop the start on CONTRAST_LOAD_DATA=2 as no load mode" >>"$log"; return 1; }
  printf '%s\n' "$lines" | grep -Eq '^contrast stage (workspace|product_loop) ' \
    && { echo "a stage after data ran on the start stage data stopped" >>"$log"; return 1; }
  iris_run "$log" <<'OS' | grep -q '^BASE 0$' || { echo "the start stage data stopped holds a base workspace" >>"$log"; return 1; }
 set c=##class(%SQL.Statement).%ExecDirect(,"SELECT COUNT(*) AS n FROM Contrast_Data.Workspace WHERE id = 'base'")
 write !,"BASE ",$select(c.%SQLCODE<0:"error",c.%Next():+c.%Get("n"),1:"error"),!
 halt
OS
  echo "stage data stopped the start on load mode 2; no base workspace" >>"$log"
}

# F0-bare: F1 once readiness passes, then the base workspace taken away with every row and global a publication, its
# shortage step and the audit method write for it, by the engine tests' own RemoveBase (the instance tests' classes are
# loaded first; they stay loaded for the rows), and the reservation mirror's switch that its creation set, which an
# instance holds only once a base workspace has been created. The base row is read before (there) and after (gone),
# and so are the plan rows written for it and the switch. Only stage workspace makes a base workspace, so nothing after
# the start makes it again.
fixture_bare() {
  local log=$1
  stack_up "$log" && stack_wait_ready "$log" || return 1
  instance_load "$log" || return 1
  iris_run "$log" <<'OS' | grep -q '^BARE 1 0 0 0$' || { echo "the base workspace could not be taken away (there before, then no row, no plan rows and no mirror switch)" >>"$log"; return 1; }
 set e="Contrast.Test.Engine", before=$classmethod(e,"BaseRowExists") do $classmethod(e,"RemoveBase") kill ^Contrast.Config("reservationMirrorOff")
 write !,"BARE ",+before," ",+$classmethod(e,"BaseRowExists")," ",$classmethod(e,"Count","SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = 'base'")," ",$data(^Contrast.Config("reservationMirrorOff")),!
 halt
OS
  echo "the base workspace and everything written for it taken away" >>"$log"
}

# fixture_http METHOD PATH BODY LOG OUT [KEY] [JAR] [HEADER]: one call to a route through the gateway's published port,
# sent as the page sends it (X-Contrast-Request: 1, a JSON body), with an Idempotency-Key when KEY is given, a cookie jar
# when JAR is and one more header line when HEADER is; the answer goes to OUT and the status code is printed.
fixture_http() {
  local m=$1 path=$2 body=$3 log=$4 out=$5 key=${6:-} jar=${7:-} header=${8:-} args
  args=(-s -o "$out" -w '%{http_code}' -X "$m" -H 'X-Contrast-Request: 1' -H 'Content-Type: application/json')
  [ -z "$key" ] || args+=(-H "Idempotency-Key: $key")
  [ -z "$jar" ] || args+=(-c "$jar" -b "$jar")
  [ -z "$header" ] || args+=(-H "$header")
  [ -n "$body" ] || body='{}'
  args+=(--data-binary "$body")
  curl "${args[@]}" "$(stack_url "$path")" 2>>"$log"
}

# json_field FILE NAME.NAME...: one field of a JSON answer, or nothing; a number names an item of a list.
json_field() {
  python3 -I -c '
import json, sys
try:
    v = json.load(open(sys.argv[1]))
    for k in sys.argv[2].split("."):
        v = v[int(k)] if isinstance(v, list) else v[k]
except (ValueError, KeyError, IndexError, TypeError, OSError):
    sys.exit(1)
print(str(v).lower() if isinstance(v, bool) else v)' "$1" "$2"
}

# A new Idempotency-Key: a lower-case UUID version 4.
fixture_new_key() { python3 -I -c 'import uuid; print(uuid.uuid4())'; }

# F2 (one recipe, made through the routes and never by a test): a fresh F1 in test mode, ready; the hand-off worker's item
# disabled ("worker held"); POST /releases/preview previews the selection due_now and POST /releases approves it with a
# new key; one pass of the worker's test hook; the release's packing task must then read open. The worker stays held
# for the checks that read F2, so readiness reports the disabled item from then on: F2's rows wait released, which
# takes that one failing check and no other. The worker is held before the preview rather than after the pass, so the live worker never races
# the test hook's one pass; the hook needs test mode, so F2 is always in test mode.
fixture_after_release() {
  local log=$1 code token rel orders state
  have python3 || { echo "python3 not found: the routes' answers are read as JSON" >>"$log"; return 1; }
  STACK_TEST_MODE=1; echo "test mode: CONTRAST_TEST_MODE=1 (F2 makes its hand-off pass with the worker's test hook)" >>"$log"
  stack_up "$log" && stack_wait_ready "$log" || return 1
  iris_run "$log" <<'OS' | grep -q '^HELD 1' || { echo "the item Contrast.BS.HandoffWorker could not be disabled" >>"$log"; return 1; }
 set sc=##class(Ens.Director).EnableConfigItem("Contrast.BS.HandoffWorker",0,1) write !,"HELD ",+$system.Status.IsOK(sc),! halt
OS
  echo "worker held: Contrast.BS.HandoffWorker disabled" >>"$log"
  code=$(fixture_http POST /releases/preview '{"selection": "due_now"}' "$log" "$log.preview.json")
  echo "POST /releases/preview (selection due_now): $code" >>"$log"
  token=$(json_field "$log.preview.json" previewToken)
  [ "$code" = 200 ] && [ -n "$token" ] || { echo "the preview did not answer 200 with a token:" >>"$log"; cat "$log.preview.json" >>"$log" 2>/dev/null; return 1; }
  code=$(fixture_http POST /releases "{\"previewToken\": \"$token\"}" "$log" "$log.release.json" "$(fixture_new_key)")
  rel=$(json_field "$log.release.json" release.releaseId); orders=$(json_field "$log.release.json" release.totals.orders)
  echo "POST /releases: $code, release ${rel:-none} of ${orders:-no} orders" >>"$log"
  [ "$code" = 201 ] && [[ $rel =~ ^rel-[0-9]+-[0-9]+$ ]] || { echo "the approval did not answer 201 with a release:" >>"$log"; cat "$log.release.json" >>"$log" 2>/dev/null; return 1; }
  iris_run "$log" <<'OS' | grep -q '^PASS 1' || { echo "the worker's one pass (Contrast.BS.HandoffWorker.TestRun) failed" >>"$log"; return 1; }
 set sc=##class(Contrast.BS.HandoffWorker).TestRun() write !,"PASS ",+$system.Status.IsOK(sc),! if 'sc { write "ERROR ",$system.Status.GetErrorText(sc),! } halt
OS
  state=$(sed "s/@REL@/$rel/" <<'OS' | iris_run "$log" | tr -d '\r' | awk '$1 == "TASK" { print $2 }' | tail -1
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = 'base' AND releaseId = ?","@REL@") write ! if rs.%Next() { write "TASK ",rs.%Get("state"),! } else { write "TASK none",! } halt
OS
)
  echo "packing task of $rel after one pass: ${state:-unread}" >>"$log"
  [ "$state" = open ] || { echo "the packing task of $rel is ${state:-unread} after one pass, not open: its packing_task_create hand-off was not delivered" >>"$log"; return 1; }
}

# F5, F5-max3 and F5-ahead: a fresh demo install (CONTRAST_DEMO=1) in test mode, ready, then two visitors made through POST /workspace,
# each with a cookie jar of its own in the fixture's work folder on the machine that runs run.sh (removed with the
# fixture). The tests find the two visitors in visitors.json beside the jars (fixture_visitors_file): instance.sh copies
# it into the container and route.sh mounts it for the specs. The tests' fixtures
# run with a raised limit of new visitors per address, so they do not fail on each other's visitors, and say so here; the
# shipped limit of ten an hour is proved by a row of its own. MAX, when given, is CONTRAST_MAX_VISITORS, and AHEAD, when
# given, CONTRAST_MAX_ANALYSES_AHEAD, so the two visitors' workspaces are made with their analysis started. A demo start
# reads a visitor's address only from the X-Forwarded-For header the edge writes, and makes no visitor without one; F5
# has no edge, so each POST /workspace carries that header itself, visitor N from FIXTURE_VISITOR_ADDRESS_PREFIX plus N
# (addresses kept for documentation, never a real client's).
FIXTURE_VISITORS_PER_ADDRESS_HOUR=1000
FIXTURE_VISITOR_ADDRESS_PREFIX=198.51.100.1
fixture_visitors() {
  local log=$1 max=$2 ahead=${3:-} i code ws kind seen=""
  have python3 || { echo "python3 not found: the routes' answers are read as JSON" >>"$log"; return 1; }
  STACK_TEST_MODE=1; echo "test mode: CONTRAST_TEST_MODE=1" >>"$log"
  echo "demo mode: CONTRAST_DEMO=1; visitor limit raised for the tests: CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR=$FIXTURE_VISITORS_PER_ADDRESS_HOUR (shipped: ten an hour)${max:+; CONTRAST_MAX_VISITORS=$max}${ahead:+; analysis started as a workspace is made: CONTRAST_MAX_ANALYSES_AHEAD=$ahead}" >>"$log"
  STACK_WORK=$(mktemp -d); stack_live_drop "$STACK_PROJECT"; stack_live_add
  ( export CONTRAST_DEMO=1 CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR=$FIXTURE_VISITORS_PER_ADDRESS_HOUR
    [ -z "$max" ] || export CONTRAST_MAX_VISITORS="$max"
    [ -z "$ahead" ] || export CONTRAST_MAX_ANALYSES_AHEAD="$ahead"
    stack_up "$log" ) && stack_wait_ready "$log" || return 1
  for i in 1 2; do
    code=$(fixture_http POST /workspace '' "$log" "$STACK_WORK/visitor-$i.json" "" "$STACK_WORK/visitor-$i.cookies" \
      "X-Forwarded-For: $FIXTURE_VISITOR_ADDRESS_PREFIX$i")
    ws=$(json_field "$STACK_WORK/visitor-$i.json" context.workspaceId); kind=$(json_field "$STACK_WORK/visitor-$i.json" context.kind)
    echo "visitor $i: POST /workspace from $FIXTURE_VISITOR_ADDRESS_PREFIX$i (X-Forwarded-For) $code, workspace ${ws:-none} (${kind:-no kind})" >>"$log"
    [ "$code" = 201 ] && [ "$kind" = visitor ] && [ -n "$ws" ] || {
      echo "POST /workspace did not make visitor $i (201, a visitor workspace):" >>"$log"; cat "$STACK_WORK/visitor-$i.json" >>"$log" 2>/dev/null; echo >>"$log"; return 1; }
    [ "$ws" != "$seen" ] || { echo "the two visitors were given one workspace, $ws" >>"$log"; return 1; }
    seen=$ws
  done
  echo "cookie jars of the two visitors: $STACK_WORK/visitor-1.cookies, $STACK_WORK/visitor-2.cookies" >>"$log"
  fixture_visitors_file "$STACK_WORK" "$ahead" >"$STACK_WORK/visitors.json" 2>>"$log" ||
    { echo "visitors.json could not be written from the visitors' answers and cookie jars" >>"$log"; return 1; }
  echo "visitors.json for the tests: $STACK_WORK/visitors.json (workspaces $(json_field "$STACK_WORK/visitors.json" visitors.0.workspaceId), $(json_field "$STACK_WORK/visitors.json" visitors.1.workspaceId))" >>"$log"
}

# fixture_visitors_file DIR [AHEAD]: the two visitors as the tests read them, from DIR's visitor-N.json and
# visitor-N.cookies, in the order they were made: {"visitors": [{"workspaceId": "...", "cookies": [{"name": "...",
# "value": "..."}]}, ...]}, with "analysesAhead": AHEAD when AHEAD is given (F5-ahead's setting, for the specs that read
# it). A visitor with no cookie in its jar fails it.
fixture_visitors_file() {
  python3 -I -c '
import json, os, sys
d, out = sys.argv[1], []
for i in (1, 2):
    ws = json.load(open(os.path.join(d, "visitor-%d.json" % i)))["context"]["workspaceId"]
    cookies = []
    for line in open(os.path.join(d, "visitor-%d.cookies" % i)):
        if line.startswith("#HttpOnly_"):
            line = line[len("#HttpOnly_"):]
        elif line.startswith("#") or not line.strip():
            continue
        f = line.rstrip("\n").split("\t")
        if len(f) == 7:
            cookies.append({"name": f[5], "value": f[6]})
    if not cookies:
        sys.exit("visitor %d has no cookie in its jar" % i)
    out.append({"workspaceId": ws, "cookies": cookies})
doc = {"visitors": out}
if len(sys.argv) > 2 and sys.argv[2]:
    doc["analysesAhead"] = int(sys.argv[2])
print(json.dumps(doc, indent=1))' "$1" "${2:-}"
}

# fixture_visitors_json: the visitors.json of the fixture in use, when it has one.
fixture_visitors_json() { [ -n "$STACK_WORK" ] && [ -s "$STACK_WORK/visitors.json" ] && printf '%s\n' "$STACK_WORK/visitors.json"; }

# F8-after-AC-55: F8-load0 (the product's data loaded, a checksum of every SC_Data table kept, Contrast installed by the
# package manager with no load and its stages run), then the uninstall typed as the install guide gives it,
# zpm "uninstall contrast" in SC. What it printed is kept in the instance at FIXTURE_UNINSTALL_FILE, where the tests of
# the uninstall read it, and in the fixture's log. Made when the package manager has returned, whatever it printed: the
# tests judge that.
FIXTURE_UNINSTALL_FILE=/durable/fixture/uninstall.txt
fixture_after_uninstall() {
  local log=$1 out
  plain_start F8-load0 "$log" || return 1
  echo "uninstall: zpm \"uninstall contrast\" in SC, its output kept at $FIXTURE_UNINSTALL_FILE" >>"$log"
  out=$(printf ' zpm "uninstall contrast"\n write !,"FIXTURE-UNINSTALL returned",!\n halt\n' | plain_session SC "$log" | tr -d '\r')
  printf '%s\n' "$out" | grep -qx 'FIXTURE-UNINSTALL returned' || { echo "the uninstall did not return" >>"$log"; return 1; }
  printf '%s\n' "$out" | compose exec -T contrast sh -c "cat >$FIXTURE_UNINSTALL_FILE" >>"$log" 2>&1 ||
    { echo "the uninstall's output could not be kept at $FIXTURE_UNINSTALL_FILE" >>"$log"; return 1; }
  plain_nothing_ours "$log" || echo "after the uninstall, something of ours is left (the tests say what)" >>"$log"
  return 0
}
