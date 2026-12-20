# Route tests: Playwright specs of tests/route/, type-checked and run in the official Playwright image, against the
# fixture's published port; on F10 from two client containers through the edge, on F11 at the staging host's address.
# Sourced by run.sh.

# The Playwright image, named by digest. Its tag carries the version tests/route/package.json pins, and a run stops
# when the two differ, so the browsers always match the test library.
ROUTE_IMAGE=mcr.microsoft.com/playwright:v1.65.1-noble@sha256:1507cbfc550a63a6b7396791ca4f00df17beb56342d2447b3f106c306f525579

route_version() { sed -n 's/.*"@playwright\/test": *"\([0-9.]*\)".*/\1/p' "$ROOT/tests/route/package.json" | head -1; }
route_image_version() { local t=${ROUTE_IMAGE%%@*}; t=${t##*:v}; printf '%s\n' "${t%%-*}"; }

# The page's address on a fixture's install route: the fixtures of the plain product image, where Contrast is installed
# with the package manager (plain-*, F8*), serve it at /contrast/index.html; the Docker route serves it at /contrast/.
route_page_path() { case $1 in plain-*|F8*) echo /contrast/index.html ;; *) echo /contrast/ ;; esac; }

# run_route 'tests/route/<name>.spec.ts["title"]' LOG [FIXTURE]: exit 0 passed, 1 failed. The title is matched as written:
# Playwright reads -g as a regular expression, so its special characters (a question mark, brackets) are escaped first.
# Each row has an output folder of its own, <log's folder>/route/<log's name>/, because Playwright empties its output
# folder when it starts: a later row of the same id would otherwise remove the screenshots of the one before. What one
# title hands to the next, across a step (run_step), goes in the unit's hand-over folder, <log's folder>/hand/, mounted
# at /hand and named by CONTRAST_ROUTE_HAND: hand.json, which the step reads and adds to, and anything else a title
# keeps for the next, such as the browser's stored state. On a fixture with visitors (F5), its visitors.json is
# mounted read only at /fixture/visitors.json and named by CONTRAST_FIXTURE_VISITORS.
# On F10 two containers run the spec at the same time on the fixture's client network, each its own client with its own
# address: CONTRAST_BASE_URL is the edge's http://edge/contrast/, CONTRAST_CLIENT_INDEX is 1 or 2 and CONTRAST_GATEWAY_URL
# is the gateway's address on the edge's network, as a client would try it straight (route_gateway_url); each writes to
# client-N/ of the row's output folder and log, and the row passes only when both pass. On F11 the one container is
# given CONTRAST_BASE_URL, the staging host's address with /contrast/, once the row's new visitors fit in the hour
# (route_staging_take). Other fixtures keep the published port.
run_route() {
  local name=$1 log=$2 fixture=${3:-} file=${1%% *} title="" v out hand visitors=()
  [[ $name == *' "'*'"' ]] && title=${name#* \"} && title=${title%\"}
  v=$(route_version)
  [ -n "$v" ] || { echo "no @playwright/test version in tests/route/package.json" >>"$log"; return 1; }
  [ "$v" = "$(route_image_version)" ] || {
    echo "tests/route/package.json pins @playwright/test $v, but the image is of version $(route_image_version)" >>"$log"; return 1; }
  [ -f "$ROOT/tests/route/package-lock.json" ] || { echo "tests/route/package-lock.json is missing" >>"$log"; return 1; }
  have docker || { echo "docker not found" >>"$log"; return 1; }
  # The tree is mounted read only; the specs are copied to a work folder inside the container for npm, and
  # tests/reference/ is mounted beside it at /reference, where the specs read their figures. The specs are type-checked
  # before they run. Screenshots, traces and junit.xml go to the row's output folder under evidence/.
  out="$(dirname "$log")/route/$(basename "${log%.log}")" hand="$(dirname "$log")/hand"
  mkdir -p "$out" "$hand"
  out=$(cd "$out" && pwd) hand=$(cd "$hand" && pwd)
  if declare -F fixture_visitors_json >/dev/null && v=$(fixture_visitors_json); then visitors=(-v "$v":/fixture/visitors.json:ro -e CONTRAST_FIXTURE_VISITORS=/fixture/visitors.json); fi
  echo "page path $(route_page_path "$fixture") on fixture ${fixture:-unnamed}; output $out" >>"$log"
  local code=${fixture%%[+@#]*}
  if [ "$code" = F10 ]; then
    local i rc=0 pids=() gateway
    gateway=$(route_gateway_url) || { echo "F10: the gateway's address on the network ${STACK_PROJECT}_edge could not be read" >>"$log"; return 1; }
    echo "F10: CONTRAST_GATEWAY_URL $gateway, the gateway as a client container would try it straight" >>"$log"
    for i in 1 2; do
      mkdir -p "$out/client-$i"
      echo "client $i: on network ${STACK_PROJECT}_client, CONTRAST_BASE_URL http://edge/contrast/, log $(basename "$log" .log)-client-$i.log" >>"$log"
      route_container "$out/client-$i" "$hand" "$file" "$title" "$fixture" --network "${STACK_PROJECT}_client" \
        -e CONTRAST_BASE_URL=http://edge/contrast/ -e CONTRAST_CLIENT_INDEX="$i" -e CONTRAST_GATEWAY_URL="$gateway" >"${log%.log}-client-$i.log" 2>&1 &
      pids+=($!)
    done
    for i in 1 2; do
      if wait "${pids[$((i - 1))]}"; then echo "client $i: passed" >>"$log"; else rc=1; echo "client $i: failed" >>"$log"; fi
    done
    for i in 1 2; do route_log_lines "$out/client-$i" "$log"; done
    return $rc
  fi
  if [ "$code" = F11 ]; then
    [ -n "$STACK_REMOTE" ] || { echo "F11's address is not set" >>"$log"; return 1; }
    route_staging_take "$name" "$log" || return 1
    echo "CONTRAST_BASE_URL $STACK_REMOTE/contrast/; the instance's log lines are not read on F11" >>"$log"
    route_container "$out" "$hand" "$file" "$title" "$fixture" --network host -e CONTRAST_BASE_URL="$STACK_REMOTE/contrast/" >>"$log" 2>&1
    return
  fi
  route_container "$out" "$hand" "$file" "$title" "$fixture" --network host "${visitors[@]}" >>"$log" 2>&1
  local rc=$?
  route_log_lines "$out" "$log"
  return $rc
}

# route_gateway_url: http://<the gateway's address on F10's edge network>:80, the address a client container would try to
# reach the gateway at, missing the edge; read from Docker, so nothing is written in advance. Fails when it cannot be read.
route_gateway_url() {
  local id ip
  id=$(compose ps -q gateway 2>/dev/null | head -1)
  [ -n "$id" ] || return 1
  ip=$(docker inspect -f "{{with index .NetworkSettings.Networks \"${STACK_PROJECT}_edge\"}}{{.IPAddress}}{{end}}" "$id" 2>/dev/null)
  [[ $ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  printf 'http://%s:80\n' "$ip"
}

# The new visitors each route row makes on the staging host, counted in one place, staging-visitors.tsv beside this file,
# and the hour's ledger of them (when, how many, the row), so the runs in any hour stay under the ten new visitors an
# address may make (at most ROUTE_STAGING_HOUR_MAX): the staging host keeps the shipped limit. The ledger is one file for
# every tree on this machine, CONTRAST_CHECKS_STAGING_LEDGER or by default ~/.contrast-checks/staging-visitors.tsv, so
# two checkouts or worktrees running F11 rows in the same hour count each other's visitors. A run from another machine
# that leaves by the same public address is not seen: run the F11 rows from one machine.
# route_staging_take NAME LOG: 0 when NAME is counted and fits, its visitors then written to the ledger before it runs;
# 1, saying why and when to run it again, when it is not counted or would not fit.
ROUTE_STAGING_COUNTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/staging-visitors.tsv"
ROUTE_STAGING_HOUR_MAX=9
route_staging_ledger() { printf '%s\n' "${CONTRAST_CHECKS_STAGING_LEDGER:-$HOME/.contrast-checks/staging-visitors.tsv}"; }
route_staging_take() {
  local name=$1 log=$2 n now used fits ledger
  ledger=$(route_staging_ledger)
  n=$(awk -F'\t' -v r="$name" '$1 == r { print $2; exit }' "$ROUTE_STAGING_COUNTS" 2>/dev/null)
  [[ $n =~ ^[0-9]+$ ]] || { echo "F11: the new visitors $name makes are not counted in lib/staging-visitors.tsv, so it does not run on the staging host" >>"$log"; return 1; }
  [ "$n" -le "$ROUTE_STAGING_HOUR_MAX" ] || { echo "F11: $name makes $n new visitors, more than the $ROUTE_STAGING_HOUR_MAX an hour's runs keep to: it never runs on the staging host" >>"$log"; return 1; }
  now=$(date +%s)
  used=$(awk -F'\t' -v t=$((now - 3600)) '$1 > t { s += $2 } END { print s + 0 }' "$ledger" 2>/dev/null); used=${used:-0}
  if [ $((used + n)) -gt "$ROUTE_STAGING_HOUR_MAX" ]; then
    # The earliest time the row fits: the entries of the hour leave it oldest first, each an hour after it was made,
    # and the row fits once those that have left take away at least what is over the limit.
    fits=$(awk -F'\t' -v t=$((now - 3600)) '$1 > t { print $1 "\t" $2 }' "$ledger" | sort -n |
      awk -F'\t' -v over=$((used + n - ROUTE_STAGING_HOUR_MAX)) '{ gone += $2; if (gone >= over) { print $1 + 3600; exit } }')
    echo "F11: $name makes $n new visitors and $used were made from this machine in the last hour, more than the $ROUTE_STAGING_HOUR_MAX an hour's runs keep to: not run; run it again after $(date -d "@$fits" '+%H:%M') (ledger $ledger)" >>"$log"
    return 1
  fi
  mkdir -p "$(dirname "$ledger")" || { echo "F11: the ledger's folder $(dirname "$ledger") could not be made, so the hour's visitors cannot be counted: not run" >>"$log"; return 1; }
  [ "$n" -eq 0 ] || printf '%s\t%s\t%s\n' "$now" "$n" "$name" >>"$ledger"
  echo "F11: $name makes $n new visitors; $((used + n)) of the $ROUTE_STAGING_HOUR_MAX in this hour from this machine (ledger $ledger)" >>"$log"
}

# route_container OUT HAND FILE TITLE FIXTURE ARGS...: the spec FILE (only its tests titled TITLE when one is given) in
# the Playwright image, with docker run's own ARGS (the network, and what else the fixture passes).
route_container() {
  local out=$1 hand=$2 file=$3 title=$4 fixture=$5; shift 5
  docker run --rm --ipc host "$@" -e CI=true -e CONTRAST_WEB_PORT="$STACK_PORT" \
    -e CONTRAST_PAGE_PATH="$(route_page_path "$fixture")" \
    -v "$out":/out -e CONTRAST_ROUTE_OUTPUT=/out -v "$hand":/hand -e CONTRAST_ROUTE_HAND=/hand \
    -e TITLE="$title" -e SPEC="${file#tests/route/}" -v "$ROOT/tests/route":/src:ro \
    -v "$ROOT/tests/reference":/reference:ro \
    "$ROUTE_IMAGE" sh -c '
      cp -r /src /work && cd /work &&
      npm ci --silent --no-audit --no-fund &&
      npx tsc -p tsconfig.json &&
      if [ -n "$TITLE" ]; then npx playwright test "$SPEC" -g "$(printf "%s" "$TITLE" | sed "s/[][\\.*^\$?+(){}|]/\\\\&/g")"; else npx playwright test "$SPEC"; fi'
}

# route_log_lines OUT LOG: for each NAME-correlation-id.txt a spec saved in its output folder OUT, the instance's own log
# lines that carry that correlation id, read from the Interoperability event log of the namespace (every line Contrast
# writes is there), go to NAME-log-line.txt beside it, so a check keeps the log line of the call it made. A value that
# is not a correlation id of the product's form is not looked up. When no line carries the id, no file is written, and
# a keep row that names the file fails its id. The row's own result is never changed here.
route_log_lines() {
  local out=$1 log=$2 f cid lines
  for f in "$out"/*-correlation-id.txt; do
    [ -f "$f" ] || continue
    cid=$(head -1 "$f" | tr -d '\r\n ')
    if ! [[ $cid =~ ^c-[0-9a-f]{24}$ ]]; then echo "$(basename "$f"): not a correlation id, not looked up" >>"$log"; continue; fi
    lines=$(sed "s/@CID@/$cid/" <<'OS' | iris_run "$log" | tr -d '\r' | sed -n 's/^LOGLINE //p'
 set r=##class(%SQL.Statement).%ExecDirect(,"SELECT TimeLogged, Text FROM Ens_Util.Log WHERE Text [ ? ORDER BY ID","""cid"":""@CID@""") if r.%SQLCODE<0 { write !,"LOGERROR ",r.%SQLCODE,! } else { write ! while r.%Next() { write "LOGLINE ",r.%Get("TimeLogged")," ",r.%Get("Text"),! } }
 halt
OS
)
    if [ -n "$lines" ]; then
      printf '%s\n' "$lines" >"${f%-correlation-id.txt}-log-line.txt"
      echo "$(basename "${f%-correlation-id.txt}")-log-line.txt: $(printf '%s\n' "$lines" | wc -l | tr -d ' ') log lines with $cid" >>"$log"
    else
      echo "no log line carries the correlation id $cid of $(basename "$f")" >>"$log"
    fi
  done
}
