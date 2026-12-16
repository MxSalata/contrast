#!/usr/bin/env bash
# The check of the stage runner, scripts/first-start.sh with Contrast.Setup. Run from anywhere, on a machine with Docker
# and the pinned product image: bash scripts/checks/lib/skeleton/runner.sh
#
# It starts plain containers of the product image, places the tree in them as the image does (the module's part in
# /opt/contrast/app/, first-start.sh and the stage scripts in /opt/contrast/scripts/), with the stubs of runner/ in
# place of the stage bodies, the stage classes and the preflight, and runs first-start.sh by hand as the container's
# user after each start of IRIS, as the image's --after option or a wrapper would. So the runner is driven through
# every path before the real bodies exist. The readiness answer, which needs the real checks, is a stand-in too: the
# tree's Contrast.Health with the body of its method Answer replaced by runner/health-answer.cls.part, whose checks pass
# or fail as a case sets them.
#  (A) one volume:
#   1. a first start in which stage data's body fails: instance, ipm and code done, data failed, the start stops there,
#      IRIS keeps running and the script exits 0; the error line the stage wrote to our log is printed just before its
#      progress line, and the health check's part of the start ends 1 at once; the rows of instance and ipm are written once code has made the table;
#      the install ran its seven steps with the module's folder and stopped after them, after the preflight ran once;
#      instance's verify signed in with the kept password, which ends in a line end as the real stage writes it;
#   2. a restart where data's check report has errors: data failed, its progress line the report's short form and a start from clean,
#      which the closing line repeats, its row the whole report; then the same report of tables the stage found loaded: a start from clean with load mode 1,
#      with load mode 0 the bill of materials' load, since IC-26 is the one failed check; then a sentence far longer than a line, whose wrong part quotes an
#      error holding ": ": what is wrong is cut, and the line keeps to 200 characters and ends with what to do;
#   3. a restart that redoes it: the three done stages skipped, data done on its sixth attempt with the Docker route's
#      load mode and the passing report's short form, workspace and product_loop done, the settings stored, the
#      runner's mark killed and the route kept;
#   4. a restart with every stage done and every verify passing: all six skipped, no body called again, the ready
#      line printed once readiness was asked afresh (no stored answer there when it was), with no line about waiting;
#      then a start whose readiness checks fail for its first two answers: one line saying the start waits, then the
#      ready line after the third; then a start while another process holds the readiness store's lock for 20 s: one
#      line saying the start waits, the answer worked out once, only after the lock is let go, the stored answer kept
#      while it was held and dropped just before, then the ready line; then a start whose checks bi and handoffs keep failing (bi with the real check's
#      detail, handoffs with one the plain words replace): the line saying it waits, after the stated wait one
#      "contrast not ready:" line for each, the closing line before ready, IRIS kept running, the script's exit 0 and the health check's part ending 1; the
#      health check's part of the start blocks while no start of this container has ended, and ends 0 once one is ready;
#      then a start with a setting changed since the earlier start, as a corrected .env gives it: stage code's check,
#      the first stage code that reads it, reads the new value;
#      then a start from an image built from a changed tree (its digest of the application's folder differs from the one
#      recorded): stage code's body runs again, its line saying so, the later stages skipped, the new digest recorded,
#      and the start after it skips stage code; then a start from another changed build in which product_loop's verify
#      fails until its body has run, as when the new build sets a production item otherwise: product_loop's body runs
#      again in that start and the stage ends done, where without a changed build such a verify stops the start; the digest of the application's folder changes when one file of any of
#      its parts changes (module.xml, the classes, the engine, the page, the data, the KPI files and the rest) or a file
#      is added, and is the same again once they are put back; the ready line names the bind address when CONTRAST_BIND_ADDRESS is
#      not a local one or every address (an IPv6 one in brackets), and localhost when it is; then a start from an image
#      with no digest: code failed, naming the file;
#      then a restart where the step after the stages fails: all six skipped, the closing line after the stages with
#      the sentence that step returned, IRIS kept running;
#   5. a restart where workspace's verify fails: marked failed and the start stopped, its body not called;
#   6. a restart after that with product_loop's class removed: workspace redone, product_loop failed, naming its file.
#  (B) a second volume, the classes of workspace and product_loop absent (the tree before those stages are built):
#   1. instance.script absent: instance failed, the file named with what to put back, and nothing after it; then
#      CONTRAST_PRODUCT_API_BASE set to an address where the product does not answer: instance failed, its line naming
#      the setting and its value and to remove that line from .env;
#   2. ipm.script's session cut short before its detail line: failed, pointing to the log, with a log line saying how the
#      session ended; then one that stops on an error: the error printed as a log line just above, the same sentence;
#      then a copy of ipm.script without its detail lines, cut short as before: failed, naming it and what to put back;
#      then one whose detail names a start
#      from clean as its only remedy: the closing line says that one thing; then one whose detail offers a fix that keeps
#      the data or a start from clean: the usual closing line; then one whose detail is far longer than a line and
#      quotes an error holding ": ": what is wrong is cut, and the line keeps to 200 characters and ends with what to do;
#   3. the preflight refusing: code failed with the preflight's message, no install step run, nothing left behind;
#   4. the install's step 3 failing: code failed with the step's own message; the package manager rolls the whole load
#      back, so no class and no stage table is left and no row can be written;
#   5. a restart that redoes it: instance and ipm run again (they have no row), code done, data done, workspace failed,
#      naming its file; the mark stays set;
#   6. ipm's row set back to failed, and its session ending with exit code 0 before its detail line, over a package
#      manager already installed: ipm failed, pointing to the log, with the log line saying how the session ended, though
#      its verify would pass.
#  (C) IRIS not running: the runner waits 60 seconds, prints the timeout line naming what to do and exits 1, and the
#      health check's part of the start ends 1; a start sent TERM while it waits prints the closing line of a start that
#      ended before its last line, and the health check's part ends 1 for it too.
# The first line of every start is "contrast starting". Every progress line has the form "contrast stage <stage> <state>
# <seconds>s <detail>", the stages in their order, one
# closing line ends each start ("contrast ready: open ...", "contrast stopped at stage <stage>: do what the line above
# says, then run docker compose up -d --force-recreate --wait", its start-from-clean form when the stage's line says to
# start again from clean, "contrast stopped after the stages: <sentence>; run docker compose up -d --force-recreate
# --wait", or, after a "contrast not ready: <sentence>" line for each failing readiness check, "contrast stopped before
# ready: do what the line above says, then run docker compose up -d --force-recreate --wait"); at most one line "contrast
# waiting for the readiness checks to pass, up to about <seconds>s" after the last stage and before the closing line; our log lines of a stopped step ("contrast log <level> <event> <detail>") come only just before the line of
# the stage that failed or the closing line after the stages; and every stage the runner reaches writes one log line,
# "<stage> <state> <seconds>s", once its table exists. Every failing line (a failed stage's line, a not-ready line and a
# closing line that says the start stopped) keeps within 200 characters, its prefix included.
#
# CONTRAST_CHECKS_IMAGE names the product image, CONTRAST_CHECKS_PREFIX the prefix of every container and volume made
# (default contrast-runner-check), and CONTRAST_CHECKS_KEEP=1 leaves them for a look afterwards. Exit 0 when every step
# passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
STUBS=$HERE/runner
IMAGE=${CONTRAST_CHECKS_IMAGE:-containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3}
P=${CONTRAST_CHECKS_PREFIX:-contrast-runner-check}
# The check's containers have no gateway: the product's own web server answers inside the container.
API=http://127.0.0.1:52773/api/SC
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
contains() {  # what text part
  case $2 in *"$3"*) ok "$1: $3" ;; *) bad "$1: [$2] does not hold [$3]" ;; esac
}

WORK=$(mktemp -d)
MADE=()
cleanup() {
  if [ "${CONTRAST_CHECKS_KEEP:-0}" != 1 ]; then
    for c in "${MADE[@]}"; do
      docker rm -f "$c" >/dev/null 2>&1
      docker volume rm "$c-durable" >/dev/null 2>&1
    done
  fi
  rm -rf -- "${WORK:?}"
}
trap cleanup EXIT

command -v docker >/dev/null 2>&1 || { echo "runner.sh: docker not found"; exit 2; }
docker image inspect "$IMAGE" >/dev/null 2>&1 || { echo "runner.sh: image $IMAGE is not pulled"; exit 2; }

# ObjectScript lines on standard input, run in namespace SC by iris session as the container's user.
os() { docker exec -i -u irisowner "$1" iris session IRIS -U SC; }
# The value of one ObjectScript expression.
val() { printf '%s\n' "write !,\"contrast-value: \",$2,!" 'halt' | os "$1" | grep -o 'contrast-value: .*' | tail -1 | sed 's/^contrast-value: //'; }
# Sets the stub flags given as ObjectScript set arguments, or kills ^ContrastCheck's flags with "clear".
flags() {
  if [ "$2" = clear ]; then
    printf '%s\n' 'kill ^ContrastCheck("instance"),^ContrastCheck("ipm"),^ContrastCheck("code","step"),^ContrastCheck("data","run"),^ContrastCheck("data","verify"),^ContrastCheck("workspace","run"),^ContrastCheck("workspace","verify"),^ContrastCheck("product_loop","run"),^ContrastCheck("product_loop","verify"),^ContrastCheck("preflight","run"),^ContrastCheck("interval","run"),^ContrastCheck("ready")' 'halt' | os "$1" >/dev/null
  else
    printf '%s\n' "set $2" 'halt' | os "$1" >/dev/null
  fi
}

# The rows of the stage table, one "stage state attempt module product" per line, in the order they were made.
rows() {
  os "$1" <<'OS' | grep -o 'contrast-row: .*' | sed 's/^contrast-row: //'
 if ##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Data.InstallStage") { set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT stage,state,attempt,moduleVersion,productVersion FROM Contrast_Data.InstallStage ORDER BY ID") while rs.%Next() { write !,"contrast-row: ",rs.stage," ",rs.state," ",rs.attempt," ",rs.moduleVersion," ",rs.productVersion,! } }
 halt
OS
}
row_of() { rows "$1" | awk -v s="$2" '$1 == s { print $2, $3 }'; }
# The length of a stage's detail as its row keeps it.
detail_length() { val "$1" "##class(Contrast.Data.InstallStage).KeyIdxOpen(\"$2\").detail.Size"; }
# The stage log lines' detail, one per line, in the order they were written.
logs() {
  os "$1" <<'OS' | grep -o 'contrast-log: .*' | sed 's/^contrast-log: //'
 set rs=##class(%SQL.Statement).%ExecDirect(,"SELECT Text FROM Ens_Util.Log WHERE SourceClass = 'Contrast.Setup' AND SourceMethod = 'stage' ORDER BY ID") while rs.%Next() { set j={}.%FromJSON(rs.Text) write !,"contrast-log: ",j.level," ",j.event," ",j.detail,! }
 halt
OS
}

# new_instance NAME [CLASS...]: a fresh volume and a plain container of the image with IRIS's data on it, the tree and
# the stubs placed; each CLASS named (Workspace, ProductLoop) is left out of the stage classes.
new_instance() {
  local c=$1 cls; shift
  MADE+=("$c")
  docker volume create "$c-durable" >/dev/null
  docker run --rm -u 0 -v "$c-durable:/durable" --entrypoint sh "$IMAGE" -c 'chown 51773:51773 /durable && chmod 750 /durable'
  docker run -d --name "$c" -e ISC_DATA_DIRECTORY=/durable/iris -e CONTRAST_PRODUCT_API_BASE="$API" \
    -v "$c-durable:/durable" "$IMAGE" >/dev/null
  place "$c"
  for cls in "$@"; do docker exec -u 0 "$c" rm -f "/opt/contrast/app/src/Contrast/Stage/$cls.cls"; done
  wait_up "$c"
}

# place NAME: the module's part of the tree in /opt/contrast/app/, the scripts in /opt/contrast/scripts/, then the stubs.
place() {
  local c=$1 parts=() p
  for p in module.xml src preload late python/contrast_engine web/dist data config/kpi vendor/ipm; do
    [ -e "$ROOT/$p" ] && parts+=("$p")
  done
  docker exec -u 0 "$1" mkdir -p /opt/contrast/app /opt/contrast/scripts/stages
  tar -C "$ROOT" -cf - "${parts[@]}" | docker exec -i -u 0 "$c" tar -x -C /opt/contrast/app
  tar -C "$ROOT/scripts" -cf - first-start.sh stages | docker exec -i -u 0 "$c" tar -x -C /opt/contrast/scripts
  tar -C "$STUBS/stages" -cf - . | docker exec -i -u 0 "$c" tar -x -C /opt/contrast/scripts/stages
  tar -C "$STUBS/cls/Contrast/Stage" -cf - . | docker exec -i -u 0 "$c" sh -c 'mkdir -p /opt/contrast/app/src/Contrast/Stage && tar -x -C /opt/contrast/app/src/Contrast/Stage'
  # The stub of stage data carries the tree's own BomInstruction, the remedy data's line names when IC-26 fails alone.
  awk -v real="$ROOT/src/Contrast/Stage/Data.cls" '
    /^}$/ { last = NR }
    { line[NR] = $0 }
    END {
      for (i = 1; i < last; i++) print line[i]
      while ((getline l < real) > 0) {
        if (l ~ /^ClassMethod BomInstruction\(\) As %String$/) copy = 1
        if (copy) print l
        if (copy && l ~ /^}$/) { print ""; break }
      }
      print "}"
    }' "$STUBS/cls/Contrast/Stage/Data.cls" | docker exec -i -u 0 "$c" sh -c 'cat >/opt/contrast/app/src/Contrast/Stage/Data.cls'
  tar -C "$STUBS/cls/Contrast" -cf - Preflight.cls | docker exec -i -u 0 "$c" sh -c 'mkdir -p /opt/contrast/app/preload/Contrast && tar -x -C /opt/contrast/app/preload/Contrast'
  # The tree's Contrast.Health, the body of its method Answer replaced by the stand-in.
  awk -v part="$STUBS/health-answer.cls.part" '
    /^ClassMethod Answer\(\) As %DynamicObject$/ { print; skip = 1; while ((getline l < part) > 0) print l; next }
    skip && /^}$/ { skip = 0; next }
    skip { next }
    { print }' "$ROOT/src/Contrast/Health.cls" | docker exec -i -u 0 "$c" sh -c 'cat >/opt/contrast/app/src/Contrast/Health.cls'
  docker exec -u 0 "$c" sh -c 'rm -f /opt/contrast/scripts/stages/.gitkeep /opt/contrast/app/preload/.gitkeep; chown -R 51773:51773 /opt/contrast; chmod 755 /opt/contrast/scripts/first-start.sh'
  # The digest of the application's folder, as the Dockerfile writes it.
  docker exec -u 0 "$c" sh -c '/opt/contrast/scripts/first-start.sh --digest >/opt/contrast/build-digest'
}

# wait_up NAME: until IRIS answers iris session in namespace SC, for at most 600 seconds.
wait_up() {
  local t=0
  until printf '%s\n' 'write !,"contrast-up",!' 'halt' | os "$1" 2>/dev/null | grep -q '^contrast-up'; do
    [ "$t" -ge 600 ] && { bad "$1: IRIS did not answer in 600 s"; return 1; }
    sleep 5; t=$((t + 5))
  done
}

# start NAME TAG [NAME=VALUE...]: runs first-start.sh as the container's user, with each setting given in its
# environment as a line of .env gives it to the container; its output in $WORK/TAG.out, its exit code in CODE.
start() {
  local c=$1 tag=$2 kv envs=()
  shift 2
  for kv in "$@"; do envs+=(-e "$kv"); done
  docker exec "${envs[@]}" -u irisowner "$c" /opt/contrast/scripts/first-start.sh >"$WORK/$tag.out" 2>&1
  CODE=$?
  sed 's/^/        /' "$WORK/$tag.out"
}
restart() { docker restart -t 120 "$1" >/dev/null && wait_up "$1"; }

# What a start printed: "stage state" per progress line, joined by commas.
states() { grep '^contrast stage ' "$WORK/$1.out" | awk '{ print $3, $4 }' | paste -sd, -; }
detail_of() { grep "^contrast stage $2 " "$WORK/$1.out" | sed -E 's/^contrast stage [a-z_]+ [a-z]+ [0-9]+s ?//'; }
# Every line is a progress line of the right form, one of our log lines just before the line of a failed stage, the
# closing line after the stages or stage data's line after a second load, the closing line, or one of the task lines
# that follow the ready line; the stages come in their order, and the last line but those task lines is the closing
# line: where the start stopped when a stage failed (to start again from clean with --clean, which a case gives when
# that stage's line names a start from clean as its only remedy), the step after the stages and SENTENCE when it is
# given, else the address to open.
AGAIN="docker compose up -d --force-recreate --wait"
form() {
  local bad_lines stray order failed want
  bad_lines=$(grep -vE '^contrast stage (instance|ipm|code|data|workspace|product_loop) (done|failed|skipped) [0-9]+s .+$' "$WORK/$1.out" |
    grep -cvE '^contrast (starting|ready: open http://[^ ]+:[0-9]+/contrast/|stopped at stage [a-z_]+: .+|stopped after the stages: .+|not ready: .+|stopped before ready: .+|waiting for the readiness checks to pass, up to about [0-9]+s|log [a-z]+ [a-z_]+ .*|task [1-4], .+)$')
  expect "$1: lines that are neither progress lines of the form 'contrast stage <stage> <state> <seconds>s <detail>', our log lines nor the closing line" "$bad_lines" 0
  stray=$(awk '/^contrast log / { p++; next } /^contrast stage [a-z_]+ failed / || /^contrast stopped after the stages: / || /^contrast stage data done .*, after a second load / { p = 0; next } { n += p; p = 0 } END { print n + p }' "$WORK/$1.out")
  expect "$1: our log lines anywhere but just before a failed stage's line, the closing line after the stages or stage data's line after a second load" "$stray" 0
  stray=$(awk '/^contrast ready: / { r = 1; next } /^contrast task / { if (!r) n++; next } { r = 0 } END { print n + 0 }' "$WORK/$1.out")
  expect "$1: task lines anywhere but just after the ready line" "$stray" 0
  stray=$(awk '/^contrast not ready: / { p++; next } /^contrast stopped before ready: / { p = 0; next } { n += p; p = 0 } END { print n + p }' "$WORK/$1.out")
  expect "$1: not ready lines anywhere but just before the closing line before ready" "$stray" 0
  stray=$(awk '/^contrast waiting for the readiness checks/ { w++; if (c) bad = 1; next } /^contrast stage / { if (w) bad = 1 } /^contrast (ready|stopped)/ { c = 1 } END { print (w > 1 || bad) ? "misplaced" : "in place" }' "$WORK/$1.out")
  expect "$1: the line saying the start waits for readiness, at most once and before the closing line" "$stray" "in place"
  failed=$(grep -E '^contrast stage [a-z_]+ failed ' "$WORK/$1.out" | awk '{ print $3 }' | tail -1)
  if [ -n "$failed" ] && [ "${2:-}" = --clean ]; then
    want="contrast stopped at stage $failed: start again from clean as the line above says: run docker compose down -v, which removes the data, then docker compose up -d --wait"
  elif [ -n "$failed" ]; then
    want="contrast stopped at stage $failed: do what the line above says, then run $AGAIN"
  elif [ "${2:-}" = --not-ready ]; then
    want="contrast stopped before ready: do what the line above says, then run $AGAIN"
  elif [ "${2:-}" = --address ]; then
    want="contrast ready: open $3"
  elif [ -n "${2:-}" ]; then
    want="contrast stopped after the stages: $2; run $AGAIN"
  else
    want="contrast ready: open http://localhost:8080/contrast/"
  fi
  expect "$1: the closing line, last but the task lines, and once" "$(grep -v '^contrast task ' "$WORK/$1.out" | tail -1) $(grep -cE '^contrast (ready|stopped)' "$WORK/$1.out")" "$want 1"
  order=$(grep '^contrast stage ' "$WORK/$1.out" | awk '
    BEGIN { split("instance ipm code data workspace product_loop", s, " "); for (i in s) n[s[i]] = i }
    { if (n[$3] <= last) { print "out of order"; exit } last = n[$3] } END { print "in order" }' | head -1)
  expect "$1: stages in their order" "$order" "in order"
  expect "$1: the first line, once" "$(head -1 "$WORK/$1.out") $(grep -c '^contrast starting$' "$WORK/$1.out")" "contrast starting 1"
  long=$(grep -E '^contrast (stage [a-z_]+ failed |not ready: |stopped )' "$WORK/$1.out" | awk 'length($0) > 200' | wc -l)
  expect "$1: failing lines longer than 200 characters, their prefix included" "$long" 0
}
# The log lines written since COUNT lines, without their seconds.
new_logs() { logs "$1" | tail -n +"$(( $2 + 1 ))" | sed -E 's/ [0-9]+s$//' | paste -sd, -; }
running() { docker exec "$1" iris qlist 2>/dev/null | grep -q '\^running'; }
# health NAME SECONDS: the health check's part of the start (first-start.sh --health) run as the container's user, given
# at most SECONDS; prints its exit code (124 when it was still waiting) and the seconds it took.
health() {
  local t0=$SECONDS rc
  docker exec -u irisowner "$1" timeout "$2" /opt/contrast/scripts/first-start.sh --health >"$WORK/health.out" 2>&1; rc=$?
  echo "$rc $(( SECONDS - t0 ))"
}

A=$P-a B=$P-b C=$P-c

# ---------------------------------------------------------------- (A)
echo "(A) one volume: $A"
new_instance "$A" || exit 1
flags "$A" '^ContrastCheck("data","run")="fail"'
start "$A" a1
expect "(A1) progress" "$(states a1)" "instance done,ipm done,code done,data failed"
form a1
expect "(A1) data's detail" "$(detail_of a1 data)" "stub data run failed as asked"
expect "(A1) the error line data wrote to our log, just before its progress line" "$(grep -B1 '^contrast stage data failed ' "$WORK/a1.out" | head -1)" \
  "contrast log error stub_data stub data's own reason, as asked"
expect "(A1) data's log lines printed: neither its info line nor the line that repeats its progress line" "$(grep -c '^contrast log ' "$WORK/a1.out")" 1
h=$(health "$A" 30)
expect "(A1) the health check's part of the start, after the stop: exit code" "${h% *}" 1
[ "${h#* }" -le 5 ] && ok "(A1) it ended ${h#* }s after it began" || bad "(A1) it took ${h#* }s"
expect "(A1) what it said" "$(cat "$WORK/health.out")" 'the start stopped: docker compose logs --no-log-prefix contrast | grep "^contrast " says where and what to do'
expect "(A1) exit code after a failed stage" "$CODE" 0
running "$A" && ok "(A1) IRIS still running after the failed stage" || bad "(A1) IRIS is not running after the failed stage"
expect "(A1) rows" "$(rows "$A" | awk '{ print $1, $2, $3 }' | paste -sd, -)" "instance done 1,ipm done 1,code done 1,data failed 1"
expect "(A1) module and product versions on every row" "$(rows "$A" | awk '{ print $4, $5 }' | sort -u)" "0.1.0 1.7.3-202610011325"
expect "(A1) the preflight, run once by the module load" "$(val "$A" '$get(^ContrastCheck("preflight","calls"))')" 1
expect "(A1) the kept password ends in a line end, as stage instance writes it" \
  "$(docker exec -u irisowner "$A" sh -c 'tail -c 1 /durable/contrast/admin-password.txt | od -An -c' | tr -d ' ')" '\n'
expect "(A1) the install's steps, in order" "$(val "$A" '$get(^ContrastCheck("steps"))')" "1234567"
expect "(A1) the folder the install was given" "$(val "$A" '$get(^ContrastCheck("root"))')" "/opt/contrast/app/"
expect "(A1) the runner's mark, set after a failed stage" "$(val "$A" '$get(^Contrast.Install("runner"))')" 1
expect "(A1) the route" "$(val "$A" '$get(^Contrast.Config("route"))')" docker
expect "(A1) data's load mode, the Docker route's default" "$(val "$A" '$get(^ContrastCheck("data","mode"))')" 1
expect "(A1) the early store: CONTRAST_LOAD_DATA" "$(val "$A" '$get(^Contrast.Config("setting","CONTRAST_LOAD_DATA"))')" 1
expect "(A1) the early store: CONTRAST_PRODUCT_API_BASE from the environment" "$(val "$A" '$get(^Contrast.Config("setting","CONTRAST_PRODUCT_API_BASE"))')" "$API"
expect "(A1) no secret stored" "$(val "$A" '$data(^Contrast.Config("setting","CONTRAST_ADMIN_PASSWORD"))+$data(^Contrast.Config("setting","CONTRAST_AI_KEY"))')" 0
expect "(A1) log lines" "$(new_logs "$A" 0)" "info stage instance done,info stage ipm done,info stage code done,info stage data failed"
n=$(logs "$A" | wc -l)

flags "$A" clear
flags "$A" '^ContrastCheck("data","run")="errors"'
restart "$A"
start "$A" a2
expect "(A2) progress with data's check report holding errors" "$(states a2)" \
  "instance skipped,ipm skipped,code skipped,data failed"
form a2 --clean
expect "(A2) data's progress line, the report's short form" "$(detail_of a2 data)" \
  "data/dataset fails 1 of 3 checks (IC-26): run docker compose down -v, which removes the data, then docker compose up -d --wait"
expect "(A2) data's row" "$(row_of "$A" data)" "failed 2"
expect "(A2) data's row keeps the whole report" "$(detail_length "$A" data)" "$(val "$A" '$get(^ContrastCheck("data","length"))')"
[ "$(val "$A" '$get(^ContrastCheck("data","length"))')" -gt 2000 ] && ok "(A2) the report is longer than 2,000 characters" \
  || bad "(A2) the report is not longer than 2,000 characters"
expect "(A2) log lines" "$(new_logs "$A" "$n")" \
  "info stage instance skipped,info stage ipm skipped,info stage code skipped,info stage data failed"
n=$(logs "$A" | wc -l)

flags "$A" clear
flags "$A" '^ContrastCheck("data","run")="existing"'
start "$A" a2x
expect "(A2x) progress with a report of tables the stage found loaded, holding errors" "$(states a2x)" \
  "instance skipped,ipm skipped,code skipped,data failed"
form a2x --clean
expect "(A2x) data's progress line: with load mode 1 a start from clean loads the supplied files" "$(detail_of a2x data)" \
  "the product's tables held rows, so nothing was loaded, and they fail 1 of 3 checks (IC-26): run docker compose down -v, which removes the data"
start "$A" a2y CONTRAST_LOAD_DATA=0
expect "(A2y) progress with the same report and load mode 0" "$(states a2y)" \
  "instance skipped,ipm skipped,code skipped,data failed"
form a2y
expect "(A2y) data's progress line: IC-26 the one failed check, so the bill of materials' load" "$(detail_of a2y data)" \
  "the bill of materials lacks rows for open orders, so 1 of 3 checks fails (IC-26): set CONTRAST_LOAD_DATA=bom in .env, and the next start loads it"
flags "$A" clear
flags "$A" '^ContrastCheck("data","run")="long"'
start "$A" a2z
expect "(A2z) progress with a failing sentence far longer than a line" "$(states a2z)" \
  "instance skipped,ipm skipped,code skipped,data failed"
form a2z
l=$(grep '^contrast stage data failed ' "$WORK/a2z.out")
contains "(A2z) the line cuts what is wrong and keeps what to do" "$l" "...: remove that line from .env, or set it to 1, 0 or bom"
expect "(A2z) and ends with it" "${l##*: }" "remove that line from .env, or set it to 1, 0 or bom"
n=$(logs "$A" | wc -l)

flags "$A" clear
restart "$A"
start "$A" a3
expect "(A3) progress after a restart" "$(states a3)" \
  "instance skipped,ipm skipped,code skipped,data done,workspace done,product_loop done"
form a3
expect "(A3) exit code" "$CODE" 0
expect "(A3) rows" "$(rows "$A" | awk '{ print $1, $2, $3 }' | paste -sd, -)" \
  "instance done 1,ipm done 1,code done 1,data done 6,workspace done 1,product_loop done 1"
expect "(A3) data's body called six times in all" "$(val "$A" '$get(^ContrastCheck("data","calls"))')" 6
expect "(A3) data's progress line, the passing report's short form" "$(detail_of a3 data)" \
  "contest data loaded: 2 of 2 checks passed"
expect "(A3) data's row keeps the whole report" "$(detail_length "$A" data)" "$(val "$A" '$get(^ContrastCheck("data","length"))')"
expect "(A3) the install not run again; AtStart set the credential once more" "$(val "$A" '$get(^ContrastCheck("steps"))')" "12345673"
expect "(A3) AtStart's interval line, called once" "$(val "$A" '$get(^ContrastCheck("interval","calls"))')" 1
expect "(A3) AtStart's outcome, kept" "$(val "$A" '$get(^Contrast.Config("atStart"))')" ok
expect "(A3) the runner's mark, killed after product_loop" "$(val "$A" '$data(^Contrast.Install("runner"))')" 0
expect "(A3) the route, kept" "$(val "$A" '$get(^Contrast.Config("route"))')" docker
expect "(A3) the store after AtStart: CONTRAST_LOAD_DATA" "$(val "$A" '$get(^Contrast.Config("setting","CONTRAST_LOAD_DATA"))')" 1
expect "(A3) the store after AtStart: CONTRAST_LOG_LEVEL" "$(val "$A" '$get(^Contrast.Config("setting","CONTRAST_LOG_LEVEL"))')" info
expect "(A3) log lines" "$(new_logs "$A" "$n")" \
  "info stage instance skipped,info stage ipm skipped,info stage code skipped,info stage data done,info stage workspace done,info stage product_loop done"
n=$(logs "$A" | wc -l)

expect "(A3) the health check's part of the start, after a ready start: exit code" "$(health "$A" 30 | cut -d' ' -f1)" 0

restart "$A"
expect "(A4) the health check's part of the start, before this start of the container has run: still waiting after 5 s" "$(health "$A" 5 | cut -d' ' -f1)" 124
flags "$A" '^Contrast.Health("ready")=$listbuild(0,"{""state"":""ok""}"),^ContrastCheck("ready","calls")=0'
start "$A" a4
expect "(A4) progress with every stage done" "$(states a4)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4
expect "(A4) every skipped stage's line, one form" "$(grep '^contrast stage ' "$WORK/a4.out" | sed -E 's/^contrast stage [a-z_]+ skipped [0-9]+s //' | sort -u)" "already done, checked"
expect "(A4) bodies called (data, workspace, product_loop)" \
  "$(val "$A" '$get(^ContrastCheck("data","calls"))_" "_$get(^ContrastCheck("workspace","calls"))_" "_$get(^ContrastCheck("product_loop","calls"))')" "6 1 1"
expect "(A4) rows unchanged" "$(rows "$A" | awk '{ print $1, $2, $3 }' | paste -sd, -)" \
  "instance done 1,ipm done 1,code done 1,data done 6,workspace done 1,product_loop done 1"
expect "(A4) log lines" "$(new_logs "$A" "$n")" \
  "info stage instance skipped,info stage ipm skipped,info stage code skipped,info stage data skipped,info stage workspace skipped,info stage product_loop skipped"
n=$(logs "$A" | wc -l)
expect "(A4) readiness asked after the start's last step: once, with a stored answer dropped first" \
  "$(val "$A" '$get(^ContrastCheck("ready","calls"))_" "_$get(^ContrastCheck("ready","stored"))')" "1 0"
expect "(A4) no line about waiting for readiness, since its first answer passed" "$(grep -c '^contrast waiting' "$WORK/a4.out")" 0

flags "$A" clear
flags "$A" '^ContrastCheck("ready","fail")="production,mode",^ContrastCheck("ready","until")=2'
start "$A" a4r
expect "(A4r) progress with readiness failing for its first two answers" "$(states a4r)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4r
expect "(A4r) readiness asked three times, the ready line after the third" "$(val "$A" '$get(^ContrastCheck("ready","calls"))')" 3
expect "(A4r) no not ready line" "$(grep -c '^contrast not ready' "$WORK/a4r.out")" 0
expect "(A4r) the line saying the start waits, just after the last stage's" \
  "$(grep -A1 '^contrast stage product_loop ' "$WORK/a4r.out" | tail -1)" "contrast waiting for the readiness checks to pass, up to about 60s"
flags "$A" clear

# Another process holds the readiness store's lock for 20 s while the start ends, as a request to the readiness route
# would: the start must not drop the stored answer under it, and works the answer out only once the lock is free. The
# holder records whether the stored answer was still there when it let the lock go.
flags "$A" clear
printf '%s\n' 'set ^Contrast.Health("ready")="stored before the lock"' 'halt' | os "$A" >/dev/null
docker exec -d -u irisowner "$A" sh -c "printf '%s\n' 'lock +^Contrast.Health(\"ready\"):5 set ^ContrastCheck(\"ready\",\"held\")=\$test hang 20 set ^ContrastCheck(\"ready\",\"kept\")=\$data(^Contrast.Health(\"ready\")) lock -^Contrast.Health(\"ready\")' 'halt' | iris session IRIS -U SC >/dev/null 2>&1"
for _ in $(seq 20); do [ "$(val "$A" '$get(^ContrastCheck("ready","held"))')" = 1 ] && break; sleep 0.5; done
expect "(A4l) another process holds the readiness store's lock" "$(val "$A" '$get(^ContrastCheck("ready","held"))')" 1
t0=$SECONDS
start "$A" a4l
took=$(( SECONDS - t0 ))
expect "(A4l) progress while the lock is held" "$(states a4l)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4l
expect "(A4l) the stored answer kept while the lock was held" "$(val "$A" '$get(^ContrastCheck("ready","kept"))')" 1
expect "(A4l) the answer worked out once, after the lock was let go, the stored answer dropped first" \
  "$(val "$A" '$get(^ContrastCheck("ready","calls"))_" "_$get(^ContrastCheck("ready","stored"))')" "1 0"
expect "(A4l) the line saying the start waits, once" "$(grep -c '^contrast waiting for the readiness checks to pass, up to about 60s$' "$WORK/a4l.out")" 1
expect "(A4l) no not ready line" "$(grep -c '^contrast not ready' "$WORK/a4l.out")" 0
expect "(A4l) the ready line, last" "$(tail -1 "$WORK/a4l.out" | cut -c1-15)" "contrast ready:"
[ "$took" -ge 18 ] && [ "$took" -le 60 ] && ok "(A4l) the start ended after the lock was let go, ${took}s in all" \
  || bad "(A4l) the start took ${took}s, not the lock's 20 s and a little more"
expect "(A4l) exit code" "$CODE" 0
flags "$A" clear

flags "$A" clear
# bi with the detail the real check gives while a cube is not built, which the line passes on as it is; handoffs with
# one the plain words replace.
flags "$A" '^ContrastCheck("ready","fail")="bi,handoffs",^ContrastCheck("ready","detail")="not built",^ContrastCheck("ready","detail","bi")="Cube ContrastHumidityLocation is not built."'
t0=$SECONDS
start "$A" a4n
took=$(( SECONDS - t0 ))
expect "(A4n) progress with checks bi and handoffs failing" "$(states a4n)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4n --not-ready
expect "(A4n) the not ready lines, in plain words" "$(grep '^contrast not ready' "$WORK/a4n.out" | paste -sd'|' -)" \
  "contrast not ready: the analytics dashboards: cube ContrastHumidityLocation is not built: start Contrast again, and its last stage builds it|contrast not ready: the hand-offs to Supply Chain Orchestrator: not in this build"
expect "(A4n) no ready line" "$(grep -c '^contrast ready' "$WORK/a4n.out")" 0
expect "(A4n) the line saying the start waits, once" "$(grep -c '^contrast waiting for the readiness checks to pass, up to about 60s$' "$WORK/a4n.out")" 1
[ "$took" -ge 60 ] && [ "$took" -le 150 ] && ok "(A4n) the start waited the stated 60 s for readiness, ${took}s in all" \
  || bad "(A4n) the start took ${took}s, not 60 s and a little more"
calls=$(val "$A" '$get(^ContrastCheck("ready","calls"))')
[ "$calls" -ge 10 ] && ok "(A4n) readiness asked afresh every 5 s: $calls answers" || bad "(A4n) readiness asked $calls times"
expect "(A4n) exit code" "$CODE" 0
running "$A" && ok "(A4n) IRIS still running" || bad "(A4n) IRIS is not running"
h=$(health "$A" 30)
expect "(A4n) the health check's part of the start: exit code" "${h% *}" 1
[ "${h#* }" -le 5 ] && ok "(A4n) it ended ${h#* }s after it began" || bad "(A4n) it took ${h#* }s"
flags "$A" clear

restart "$A"
start "$A" a4s CONTRAST_SHELF_LIFE_DAYS=28
expect "(A4s) progress with a setting changed since the earlier start" "$(states a4s)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4s
expect "(A4s) the setting stage code's check read: the value of this start, stored before the first stage" \
  "$(val "$A" '$get(^ContrastCheck("code","shelf"))')" 28
n=$(logs "$A" | wc -l)

expect "(A4u) the digest recorded is the image's" "$(val "$A" '$get(^Contrast.Config("buildDigest"))')" \
  "$(docker exec "$A" cat /opt/contrast/build-digest)"
loads=$(val "$A" '$length($get(^ContrastCheck("steps")),"1234567")-1')
NEWER=$(printf '%064d' 7)
docker exec -u 0 "$A" sh -c "echo $NEWER >/opt/contrast/build-digest"
restart "$A"
start "$A" a4u
expect "(A4u) progress from an image built from a changed tree" "$(states a4u)" \
  "instance skipped,ipm skipped,code done,data skipped,workspace skipped,product_loop skipped"
form a4u
expect "(A4u) code's line" "$(detail_of a4u code)" "the build changed: application loaded again, data kept"
expect "(A4u) the install's seven steps run once more" "$(val "$A" '$length($get(^ContrastCheck("steps")),"1234567")-1')" "$((loads + 1))"
expect "(A4u) code's row, its second attempt" "$(row_of "$A" code)" "done 2"
expect "(A4u) the new digest recorded" "$(val "$A" '$get(^Contrast.Config("buildDigest"))')" "$NEWER"
expect "(A4u) data's body not called again" "$(val "$A" '$get(^ContrastCheck("data","calls"))')" 6
expect "(A4u) log lines" "$(new_logs "$A" "$n")" \
  "info stage instance skipped,info stage ipm skipped,info stage code done,info stage data skipped,info stage workspace skipped,info stage product_loop skipped"
restart "$A"
start "$A" a4v
expect "(A4v) progress from the same image again" "$(states a4v)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4v
expect "(A4v) the install's steps not run again" "$(val "$A" '$length($get(^ContrastCheck("steps")),"1234567")-1')" "$((loads + 1))"
calls=$(val "$A" '$get(^ContrastCheck("product_loop","calls"))')
flags "$A" '^ContrastCheck("product_loop","verify")="until-run"'
docker exec -u 0 "$A" sh -c "echo $(printf '%064d' 8) >/opt/contrast/build-digest"
restart "$A"
start "$A" a4t
expect "(A4t) progress from a changed build whose product_loop verify fails" "$(states a4t)" \
  "instance skipped,ipm skipped,code done,data skipped,workspace skipped,product_loop done"
form a4t
expect "(A4t) product_loop's body run once more" "$(val "$A" '$get(^ContrastCheck("product_loop","calls"))')" "$((calls + 1))"
expect "(A4t) product_loop's row, its second attempt" "$(row_of "$A" product_loop)" "done 2"
flags "$A" clear
for pair in "192.168.1.20 192.168.1.20" "fd00::5 [fd00::5]" "0.0.0.0 localhost" "127.0.0.1 localhost" "::1 localhost"; do
  set -- $pair
  start "$A" a4a CONTRAST_BIND_ADDRESS="$1" CONTRAST_WEB_PORT=8090
  form a4a --address "http://$2:8090/contrast/"
done
# The digest covers the whole application folder: one file changed in each of its parts, then one file added, each
# gives another digest; with everything put back it is the first again.
d0=$(docker exec -u 0 "$A" /opt/contrast/scripts/first-start.sh --digest)
for part in module.xml src preload late python/contrast_engine web/dist data config/kpi vendor/ipm; do
  f=$(docker exec -u 0 "$A" sh -c "find /opt/contrast/app/$part -type f | sort | tail -1")
  [ -n "$f" ] || { echo "note  (A4d) $part has no file in this tree"; continue; }
  d=$(docker exec -u 0 "$A" sh -c 'cp -p "$0" /tmp/digest-kept && printf "\n" >>"$0" && /opt/contrast/scripts/first-start.sh --digest; mv /tmp/digest-kept "$0"' "$f")
  [ -n "$d" ] && [ "$d" != "$d0" ] && ok "(A4d) one changed file under $part changes the digest" \
    || bad "(A4d) a changed file under $part (${f#/opt/contrast/app/}) leaves the digest as it was"
done
d=$(docker exec -u 0 "$A" sh -c 'printf "{}\n" >/opt/contrast/app/config/kpi/added-by-the-check.json && /opt/contrast/scripts/first-start.sh --digest; rm -f /opt/contrast/app/config/kpi/added-by-the-check.json')
[ -n "$d" ] && [ "$d" != "$d0" ] && ok "(A4d) one added file changes the digest" || bad "(A4d) an added file leaves the digest as it was"
expect "(A4d) with everything put back, the digest is the first" "$(docker exec -u 0 "$A" /opt/contrast/scripts/first-start.sh --digest)" "$d0"
docker exec -u 0 "$A" mv /opt/contrast/build-digest /opt/contrast/build-digest.kept
start "$A" a4w
expect "(A4w) progress from an image with no digest" "$(states a4w)" "instance skipped,ipm skipped,code failed"
form a4w
expect "(A4w) code's detail" "$(detail_of a4w code)" \
  "/opt/contrast/build-digest is missing from the image: build the image again from the repository's Dockerfile with docker compose build"
expect "(A4w) code's row, recorded failed, so readiness cannot read it done" "$(row_of "$A" code | cut -d' ' -f1)" failed
docker exec -u 0 "$A" mv /opt/contrast/build-digest.kept /opt/contrast/build-digest
start "$A" a4x
expect "(A4x) the digest back: stage code, recorded failed, runs again" "$(states a4x)" \
  "instance skipped,ipm skipped,code done,data skipped,workspace skipped,product_loop skipped"
n=$(logs "$A" | wc -l)

flags "$A" '^ContrastCheck("interval","run")="fail"'
restart "$A"
start "$A" a4b
expect "(A4b) progress with the step after the stages failing" "$(states a4b)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace skipped,product_loop skipped"
form a4b "stub interval failed as asked"
expect "(A4b) exit code" "$CODE" 0
running "$A" && ok "(A4b) IRIS still running" || bad "(A4b) IRIS is not running"
expect "(A4b) AtStart's outcome, kept as failed" "$(val "$A" '$get(^Contrast.Config("atStart"))="ok"')" 0
expect "(A4b) the health check's part of the start: exit code" "$(health "$A" 30 | cut -d' ' -f1)" 1
n=$(logs "$A" | wc -l)
flags "$A" clear

flags "$A" '^ContrastCheck("workspace","verify")="fail"'
restart "$A"
start "$A" a5
expect "(A5) progress with workspace's verify failing" "$(states a5)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace failed"
form a5
expect "(A5) workspace's detail" "$(detail_of a5 workspace)" "stub workspace verify failed as asked"
expect "(A5) exit code" "$CODE" 0
expect "(A5) workspace's body not called again" "$(val "$A" '$get(^ContrastCheck("workspace","calls"))')" 1
expect "(A5) workspace's row" "$(row_of "$A" workspace)" "failed 1"
expect "(A5) log lines" "$(new_logs "$A" "$n")" \
  "info stage instance skipped,info stage ipm skipped,info stage code skipped,info stage data skipped,info stage workspace failed"
running "$A" && ok "(A5) IRIS still running" || bad "(A5) IRIS is not running"

flags "$A" clear
printf '%s\n' 'set sc=$system.OBJ.Delete("Contrast.Stage.ProductLoop","-d")' 'halt' | os "$A" >/dev/null
restart "$A"
start "$A" a6
expect "(A6) progress with product_loop's class removed" "$(states a6)" \
  "instance skipped,ipm skipped,code skipped,data skipped,workspace done,product_loop failed"
form a6
expect "(A6) workspace redone" "$(row_of "$A" workspace)" "done 2"
expect "(A6) product_loop's detail" "$(detail_of a6 product_loop)" "src/Contrast/Stage/ProductLoop.cls is missing or incomplete in this build: put it back as the repository has it, then run docker compose build"
expect "(A6) product_loop's row" "$(row_of "$A" product_loop)" "failed 2"

# ---------------------------------------------------------------- (B)
echo "(B) a second volume, without the classes of workspace and product_loop: $B"
new_instance "$B" Workspace ProductLoop || exit 1
docker exec -u 0 "$B" rm -f /opt/contrast/scripts/stages/instance.script
start "$B" b1
expect "(B1) progress with instance.script absent" "$(states b1)" "instance failed"
form b1
expect "(B1) instance's detail" "$(detail_of b1 instance)" "scripts/stages/instance.script is missing from the image: put it back as the repository has it, then run docker compose build"
expect "(B1) exit code" "$CODE" 0
expect "(B1) no stage table yet" "$(val "$B" '##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Data.InstallStage")')" 0

docker cp "$STUBS/stages/instance.script" "$B:/opt/contrast/scripts/stages/instance.script"
docker exec -u 0 "$B" chown 51773:51773 /opt/contrast/scripts/stages/instance.script
WRONG=http://127.0.0.1:52773/api/no-such-product
start "$B" b1a "CONTRAST_PRODUCT_API_BASE=$WRONG"
expect "(B1a) progress with CONTRAST_PRODUCT_API_BASE at an address where the product does not answer" "$(states b1a)" "instance failed"
form b1a
expect "(B1a) instance's detail: the address and what to change" "$(detail_of b1a instance | sed -E 's/HTTP [0-9]+/HTTP <code>/')" \
  "the product's API answered HTTP <code> at $WRONG: remove CONTRAST_PRODUCT_API_BASE from .env, or set it to the product's address"
flags "$B" '^ContrastCheck("ipm","run")="nodetail"'
start "$B" b2
expect "(B2) progress with ipm.script ending without its detail line" "$(states b2)" "instance done,ipm failed"
form b2
expect "(B2) ipm's detail" "$(detail_of b2 ipm)" "scripts/stages/ipm.script stopped before it reported its result: read why in docker compose logs contrast"
contains "(B2) the log line above it says how the session ended" "$(grep '^contrast log error stage_ipm_script ' "$WORK/b2.out")" \
  "contrast log error stage_ipm_script iris session ended with exit code"

flags "$B" clear
flags "$B" '^ContrastCheck("ipm","run")="error"'
start "$B" b2e
expect "(B2e) progress with ipm.script stopping on an error" "$(states b2e)" "instance done,ipm failed"
form b2e
expect "(B2e) ipm's detail" "$(detail_of b2e ipm)" "scripts/stages/ipm.script stopped before it reported its result: read why in docker compose logs contrast"
contains "(B2e) the error is printed as a log line just above it" "$(grep '^contrast log error stage_ipm_script ' "$WORK/b2e.out")" \
  "contrast log error stage_ipm_script <DIVIDE>"

flags "$B" clear
flags "$B" '^ContrastCheck("ipm","run")="nodetail"'
docker exec -u 0 "$B" sh -c "grep -v 'contrast-detail: ' /opt/contrast/scripts/stages/ipm.script >/tmp/ipm.script && cp /opt/contrast/scripts/stages/ipm.script /tmp/ipm.script.kept && cp /tmp/ipm.script /opt/contrast/scripts/stages/ipm.script"
start "$B" b2t
expect "(B2t) progress with a copy of ipm.script that has no detail line, whose session is cut short" "$(states b2t)" "instance done,ipm failed"
form b2t
expect "(B2t) ipm's detail" "$(detail_of b2t ipm)" "scripts/stages/ipm.script has no line that reports its result: put it back as the repository has it, then run docker compose build"
docker exec -u 0 "$B" cp /tmp/ipm.script.kept /opt/contrast/scripts/stages/ipm.script

flags "$B" clear
flags "$B" '^ContrastCheck("ipm","run")="clean"'
start "$B" b2c
expect "(B2c) progress with ipm's line naming a start from clean as its only remedy" "$(states b2c)" "instance done,ipm failed"
form b2c --clean
expect "(B2c) the closing line says that one thing" "$(tail -1 "$WORK/b2c.out")" \
  "contrast stopped at stage ipm: start again from clean as the line above says: run docker compose down -v, which removes the data, then docker compose up -d --wait"
flags "$B" '^ContrastCheck("ipm","run")="either"'
start "$B" b2d
expect "(B2d) progress with ipm's line offering a fix that keeps the data, or a start from clean" "$(states b2d)" "instance done,ipm failed"
form b2d
flags "$B" '^ContrastCheck("ipm","run")="long"'
start "$B" b2l
expect "(B2l) progress with ipm's line far longer than a line" "$(states b2l)" "instance done,ipm failed"
form b2l
l=$(grep '^contrast stage ipm failed ' "$WORK/b2l.out")
contains "(B2l) the line cuts what is wrong and keeps what to do" "$l" "...: remove CONTRAST_IMAGE from .env, then run docker compose build"
expect "(B2l) and ends with it" "${l##*: }" "remove CONTRAST_IMAGE from .env, then run docker compose build"

flags "$B" clear
flags "$B" '^ContrastCheck("preflight","run")="fail"'
start "$B" b3
expect "(B3) progress with the preflight refusing" "$(states b3)" "instance done,ipm done,code failed"
form b3
contains "(B3) code's detail carries the preflight's message" "$(detail_of b3 code)" "stub preflight refused as asked"
expect "(B3) no install step run" "$(val "$B" '$get(^ContrastCheck("steps"))')" ""
expect "(B3) Contrast.Setup and the stage table, never loaded" \
  "$(val "$B" '##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup")_" "_##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Data.InstallStage")')" "0 0"

flags "$B" clear
flags "$B" '^ContrastCheck("code","step")=3'
start "$B" b4
expect "(B4) progress with the install's step 3 failing" "$(states b4)" "instance done,ipm done,code failed"
form b4
contains "(B4) code's detail carries the step's message" "$(detail_of b4 code)" "Step3: stub step failed as asked"
expect "(B4) what the install's steps wrote, rolled back with the load" "$(val "$B" '$get(^ContrastCheck("steps"))')" ""
expect "(B4) Contrast.Setup and the stage table, rolled back with the load" \
  "$(val "$B" '##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Setup")_" "_##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Data.InstallStage")')" "0 0"
expect "(B4) the module not registered" "$(val "$B" '$isobject(##class(%IPM.Storage.Module).NameOpen("contrast"))')" 0
nb=$(logs "$B" | wc -l)

flags "$B" clear
restart "$B"
start "$B" b5
expect "(B5) progress after a restart" "$(states b5)" \
  "instance done,ipm done,code done,data done,workspace failed"
form b5
expect "(B5) workspace's detail" "$(detail_of b5 workspace)" "src/Contrast/Stage/Workspace.cls is missing or incomplete in this build: put it back as the repository has it, then run docker compose build"
expect "(B5) rows" "$(rows "$B" | awk '{ print $1, $2, $3 }' | paste -sd, -)" \
  "instance done 1,ipm done 1,code done 1,data done 1,workspace failed 1"
expect "(B5) the install ran its seven steps" "$(val "$B" '$get(^ContrastCheck("steps"))')" "1234567"
expect "(B5) the runner's mark stays set after the failed stage" "$(val "$B" '$get(^Contrast.Install("runner"))')" 1
expect "(B5) log lines" "$(new_logs "$B" "$nb")" \
  "info stage instance done,info stage ipm done,info stage code done,info stage data done,info stage workspace failed"

printf '%s\n' 'do ##class(Contrast.Setup).End("ipm","failed","set back by the check")' 'halt' | os "$B" >/dev/null
flags "$B" clear
flags "$B" '^ContrastCheck("ipm","run")="silent"'
start "$B" b6
expect "(B6) progress with ipm's session ending with exit code 0 and no detail line, over a package manager already installed" "$(states b6)" \
  "instance skipped,ipm failed"
form b6
expect "(B6) ipm's detail" "$(detail_of b6 ipm)" "scripts/stages/ipm.script stopped before it reported its result: read why in docker compose logs contrast"
expect "(B6) the log line just above it" "$(grep -B1 '^contrast stage ipm failed ' "$WORK/b6.out" | head -1)" \
  "contrast log error stage_ipm_script iris session ended with exit code 0 and printed no error"
expect "(B6) ipm's row" "$(rows "$B" | awk '$1 == "ipm" { print $2 }')" failed

# ---------------------------------------------------------------- (C)
echo "(C) IRIS not running: $C"
MADE+=("$C")
docker run -d --name "$C" --entrypoint sleep "$IMAGE" 900 >/dev/null
place "$C"
start "$C" c1
expect "(C1) the timeout line and the closing line" "$(paste -sd'|' "$WORK/c1.out")" \
  "contrast starting|contrast stage instance failed 60s IRIS did not answer in 60 s: give Docker at least 4 GB of memory for Contrast (docker compose logs contrast holds the lines of IRIS itself)|contrast stopped at stage instance: do what the line above says, then run docker compose up -d --force-recreate --wait"
expect "(C1) exit code" "$CODE" 1
expect "(C1) the health check's part of the start: exit code" "$(health "$C" 30 | cut -d' ' -f1)" 1
# A start ended by a TERM signal while it waits for IRIS still closes, and the health check's part ends.
docker exec -u irisowner "$C" sh -c 'rm -f /tmp/contrast-start-stopped /tmp/contrast-start-ready'
docker exec -u irisowner "$C" /opt/contrast/scripts/first-start.sh >"$WORK/c2.out" 2>&1 &
c2=$!
sleep 6
docker exec -u irisowner "$C" sh -c 'for p in /proc/[0-9]*; do tr "\0" " " <"$p/cmdline" 2>/dev/null | grep -q "first-start\.sh *$" && kill -TERM "${p#/proc/}"; done'
wait "$c2"
sed 's/^/        /' "$WORK/c2.out"
expect "(C2) a start sent TERM: its last line" "$(tail -1 "$WORK/c2.out")" \
  "contrast stopped at stage instance: the start ended before its last line; docker compose logs contrast shows why, then run docker compose up -d --force-recreate --wait"
expect "(C2) the health check's part of the start: exit code" "$(health "$C" 30 | cut -d' ' -f1)" 1

echo
if [ "$FAILS" -eq 0 ]; then echo "runner.sh: all $STEPS steps passed"; exit 0; fi
echo "runner.sh: $FAILS of $STEPS steps failed"; exit 1
