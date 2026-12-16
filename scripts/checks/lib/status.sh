# Running a unit and keeping its status. Sourced by run.sh.
# A run reports one of three statuses: "not built", "failing" or "passing". evidence/STATUS.md may also show "not run"
# for an id whose tests exist and that has no record on the commit the file is headed with: the absence of a run, never a
# pass.
# evidence/<id>/status holds one line: status, UTC time of the run, profile, why, the run's own id, the commit it ran on
# (" with changes" and a hash of the tree's state when the tree differed, untracked files included). evidence/<id>/report.txt says what ran.

unit_dir() { printf '%s/%s\n' "$EVIDENCE" "$(slug "$1")"; }

# The status this run already gave a unit, if any (a gate line and its checks share a run).
status_this_run() {
  local f; f="$(unit_dir "$1")/status"
  [ -f "$f" ] && awk -F'\t' -v t="$RUN_ID" '$5 == t { print $1; found = 1 } END { exit !found }' "$f"
}

set_status() {  # unit status why
  local d; d=$(unit_dir "$1")
  mkdir -p "$d"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$2" "$RUN_AT" "$PROFILE" "$3" "$RUN_ID" "$RUN_COMMIT" >"$d/status"
}

# Combines statuses: failing wins, then not built, then not run; passing only when all pass. In a run only the first
# three reach it; "not run" comes in only from STATUS.md's view of ids without a record on the current commit.
combine() {
  awk '{ s[$0] = 1 } END {
    if ("failing" in s) print "failing"; else if ("not built" in s) print "not built";
    else if ("not run" in s) print "not run"; else if (NR == 0) print "not built"; else print "passing" }'
}

eval_unit() {
  local u=$1 s members
  if s=$(status_this_run "$u"); then printf '%s\n' "$s"; return; fi
  members=$(stands_of "$u")
  if [ -z "$members" ] && [ "$(unit_field "$u" 4)" = parts ]; then members=$(parts_of "$u"); fi
  if [ -n "$members" ]; then
    local m list=""
    for m in $members; do list+="$m $(eval_unit "$m")"$'\n'; done
    s=$(printf '%s' "$list" | sed 's/^[^ ]* //' | combine)
    set_status "$u" "$s" "$(printf '%s' "$list" | tr '\n' ';' | sed 's/;$//')"
    printf '%s\n' "$list" >"$(unit_dir "$u")/report.txt"
    printf '%s\n' "$s"; return
  fi
  if [ "$(unit_row_kind "$u")" = time ]; then
    local d log rc; d=$(unit_dir "$u"); mkdir -p "$d"; log="$d/report.txt"
    printf 'timing %s, %s, profile %s\n' "$u" "$RUN_AT" "$PROFILE" >"$log"
    run_timing "$u" "$log"; rc=$?
    case $rc in 0) s=passing ;; 3) s="not built" ;; *) s=failing ;; esac
    set_status "$u" "$s" "$(tail -1 "$log")"; printf '%s\n' "$s"; return
  fi
  run_leaf "$u"
}

# The integrity line. In a gate, regression or dated run (INTEGRITY_RUN set by run.sh), every fixture whose stage code
# is done runs INTEGRITY_TEST after its unit's last test on it, before it is stopped. Units run in a subshell, so each
# result is a line of evidence/integrity/results.tsv (run id, unit, fixture, status) that integrity_line reads at the end.
INTEGRITY_TEST=Contrast.Test.Integrity:TestReferences
INTEGRITY_RUN=${INTEGRITY_RUN:-}

# stage_code_done LOG: stage code's row reads done, through Contrast.Setup in iris session.
stage_code_done() {
  printf ' do ##class(Contrast.Setup).Recorded("code")\n halt\n' | iris_run "$1" 2>/dev/null | tr -d '\r' | grep -qx 'contrast-state: done'
}

# fixture_log DIR KEY: the log of one fixture of a unit. A row's fixture is keyed by its spelling in the table, and a
# fresh one also by the row's number, so each fresh fixture has its own log.
# test_class NAME: the short class of an instance row's test (Packing for Contrast.Test.Packing:TestStartOnce).
test_class() { local c=${1%%:*}; printf '%s\n' "${c##*.}"; }
# key_fixture KEY: the fixture a sharing key was made from (the key without its #row or @class).
key_fixture() { local k=${1%%#*}; printf '%s\n' "${k%%@*}"; }
fixture_log() { printf '%s/fixture-%s.log\n' "$1" "$(slug "$2")"; }

# fixture_finish KEY DIR UNIT: the integrity test where it applies, then the fixture stopped.
fixture_finish() {
  local fx=$1 d=$2 u=$3 flog idir tlog st why ended=1
  flog=$(fixture_log "$2" "$1")
  # The staging host (F11) is no instance of ours: no integrity test is run there, and nothing is stopped.
  [ -z "$STACK_REMOTE" ] || { fixture_stop "$flog"; return; }
  # A row may have waited for an early stage while the runner went on; the integrity test waits until it has ended, and
  # is not run beside a runner that is still writing: that fixture's integrity is then failing.
  [ -z "$INTEGRITY_RUN" ] || [ -n "$STACK_PLAIN" ] || stack_wait_runner_end "$flog" || ended=0
  if [ -n "$INTEGRITY_RUN" ] && { [ "$ended" = 0 ] || stage_code_done "$flog"; }; then
    idir="$EVIDENCE/integrity"; mkdir -p "$idir"
    tlog="$idir/$(slug "$u")-$(slug "$fx").log"
    if [ "$ended" = 0 ]; then st=failing; echo "failing: the first-start runner had not ended after ${STACK_TIMEOUT}s, so the integrity test was not run beside it" >"$tlog"
    elif ! why=$(test_exists instance "$INTEGRITY_TEST"); then st="not built"; echo "not built: $why" >"$tlog"
    elif run_instance "$INTEGRITY_TEST" "$tlog" </dev/null; then st=passing
    else st=failing; fi
    printf '%s\t%s\t%s\t%s\n' "$RUN_ID" "$u" "$fx" "$st" >>"$idir/results.tsv"
    echo "  integrity on $fx: $st ($(basename "$idir")/$(basename "$tlog"))" >>"$d/report.txt"
  fi
  fixture_stop "$flog"
}

# integrity_line: the one line of this run. passing only when every fixture with stage code done passed; failing when
# any failed; not built when the test does not exist; not run when no fixture of the run had stage code done.
integrity_line() {
  local f="$EVIDENCE/integrity/results.tsv" rows names
  rows=$( [ -f "$f" ] && awk -F'\t' -v r="$RUN_ID" '$1 == r { print $4 "\t" $3 " (" $2 ")" }' "$f")
  if [ -z "$rows" ]; then echo "integrity not run: no fixture of this run had stage code done"; return; fi
  names=$(printf '%s\n' "$rows" | cut -f2 | paste -sd, - | sed 's/,/, /g')
  if printf '%s\n' "$rows" | grep -q '^failing'; then
    echo "integrity failing on $(printf '%s\n' "$rows" | awk -F'\t' '$1 == "failing" { print $2 }' | paste -sd, - | sed 's/,/, /g'); ran on $names"
  elif printf '%s\n' "$rows" | grep -q '^not built'; then
    echo "integrity not built: $INTEGRITY_TEST does not exist; fixtures $names"
  else
    echo "integrity passing on $names"
  fi
}

# The test rows of a unit with their waits: fixture<TAB>kind<TAB>name<TAB>wait, in order (the wait is empty on rows of
# kinds that start no fixture; on a keep row it is the kept file, on a step row empty or alongside).
tests_waits_of() { awk -F'\t' -v u="$1" 'BEGIN { OFS = "\t" } $1 == "test" && $2 == u { print $3, $4, $5, $6 }' "$TABLE"; }

# keep_missing UNIT: one reason per keep row that names no kept file: no row takes that evidence yet, so the id cannot
# pass on it.
keep_missing() {
  awk -F'\t' -v u="$1" '$1 == "test" && $2 == u && $4 == "keep" && $6 == "" { printf "the kept %s: no row takes it yet; ", $5 }' "$TABLE"
}

# keep_absent DIR UNIT: one reason per keep row whose kept file (a name, or a pattern of names) the run did not leave in
# the unit's evidence folder DIR.
keep_absent() {
  local d=$1 fx kind name file
  while IFS=$'\t' read -r fx kind name file; do
    [ "$kind" = keep ] && [ -n "$file" ] || continue
    [ -n "$(find "$d" -type f -name "$file" -size +0 2>/dev/null | head -1)" ] ||
      printf 'the kept %s (%s) is not in evidence/%s/; ' "$name" "$file" "$(basename "$d")"
  done < <(tests_waits_of "$2")
}

# A unit with test rows: every named test must exist, then each runs in order on its fixture. Consecutive rows on one
# fixture share it, unless the row's fixture is written +fresh (a fixture of its own), +class (one shared only by the
# consecutive rows of the same test class, never by the row before them) or +share (one shared only by the consecutive
# rows written +share on that fixture, whatever their class); a row whose wait differs from the one met so far waits
# that way on the same fixture first. A step row runs on the fixture of the row before it, between two titles of one
# spec: alongside, it runs in the background while the next row runs, and its result is counted after that row. An id
# that keeps a file passes only when that file is in its evidence folder. A row on the staging host (F11) while
# CONTRAST_CHECKS_STAGING_URL is unset is skipped before anything starts, saying why, and counts as not built, so its id
# never reads passing on a machine without the staging host's address, and the rows before and after it still run; the
# id's Why in STATUS.md says how many rows were skipped so, and why.
run_leaf() {
  local u=$1 d log missing="" fx kind name why key flog
  d=$(unit_dir "$u")
  rm -rf -- "${d:?}"
  mkdir -p "$d"
  log="$d/report.txt"
  {
    echo "id $u ($(unit_tier "$u"), due $(unit_date "$u"))"
    echo "run $RUN_AT on $(uname -n), profile $PROFILE: $(profile_switches "$PROFILE" | tr '\n' ' ')"
    echo "commit $RUN_COMMIT"
  } >"$log"
  while IFS=$'\t' read -r fx kind name; do
    [ "$kind" = keep ] && { echo "kept with it: $name" >>"$log"; continue; }
    if ! why=$(test_exists "$kind" "$name"); then missing+="$name ($why); "; fi
  done < <(tests_of "$u")
  missing+=$(keep_missing "$u")
  if [ -z "$(tests_of "$u" | awk -F'\t' '$2 != "keep"')" ]; then missing="no test named in the id table; $missing"; fi
  if [ -n "$missing" ]; then
    echo "not built: ${missing%; }" >>"$log"
    set_status "$u" "not built" "${missing%; }"; echo "not built"; return
  fi

  local results="" cur="" curwait="" i=0 rc tlog wait along="" along_log="" skipped=0 started
  STEP_HAND="$d/hand"
  # collect_along: the result of a step that ran alongside, once the row after it has ended.
  collect_along() {
    [ -n "$along" ] || return 0
    wait "$along"; rc=$?
    case $rc in 0) results+="passing"$'\n' ;; *) results+="failing"$'\n' ;; esac
    echo "  step alongside: $(printf '%s' "$results" | tail -1) ($(basename "$along_log"))" >>"$log"
    along="" along_log=""
  }
  while IFS=$'\t' read -r -u 3 fx kind name wait; do
    [ "$kind" = keep ] && continue
    i=$((i + 1)); fx=$(fixture_for_today "$fx"); wait=$(fixture_for_today "${wait:-}")
    tlog="$d/$i-$(slug "${name%% *}").log"
    if [ "$kind" = instance ] || [ "$kind" = route ]; then
      echo "test $i: $kind $name on $fx, wait ${wait:-none}" >>"$log"
      if [ "$(fixture_code "$fx")" = F11 ] && [ -z "${CONTRAST_CHECKS_STAGING_URL:-}" ]; then
        results+="not built"$'\n'; skipped=$((skipped + 1))
        echo "  skipped: F11 needs the staging host's address: CONTRAST_CHECKS_STAGING_URL is not set" >>"$log"
        continue
      fi
      key=$fx
      if fixture_has "$fx" fresh; then key="$fx#$i"; elif fixture_has "$fx" class; then key="$fx@$(test_class "$name")"; elif fixture_has "$fx" share; then key="$fx@share"; fi
      flog=$(fixture_log "$d" "$key")
      if [ "$cur" != "$key" ]; then
        collect_along
        [ -n "$cur" ] && case $cur in BROKEN-*) ;; *) fixture_finish "$cur" "$d" "$u" ;; esac
        cur=$key curwait=$wait
        # One line as each fixture starts and one when it is up, each with the time, on the terminal: a start is the
        # long silent stretch of a run (it builds the images when they are not built yet, then waits for the instance).
        progress "$u: starting fixture $fx"; started=$(date +%s)
        fixture_start "$fx" "$flog" "$wait" >>"$flog" 2>&1; rc=$?
        if [ $rc -ne 0 ]; then
          [ $rc = 3 ] && results+="not built"$'\n' || results+="failing"$'\n'
          echo "  fixture $fx: $([ $rc = 3 ] && echo 'not made by the harness yet' || echo "could not be made or its wait $wait was not met"), see $(basename "$flog")" >>"$log"
          progress "$u: fixture $fx $([ $rc = 3 ] && echo 'is not made by the harness yet' || echo "did not come up after $(( $(date +%s) - started )) s"); its rows are not run"
          fixture_stop "$flog"; cur="BROKEN-$key"; continue
        fi
        progress "$u: fixture $fx is up after $(( $(date +%s) - started )) s; running its tests"
      elif [ "$curwait" != "$wait" ]; then
        curwait=$wait
        if ! fixture_wait "$wait" "$flog" >>"$flog" 2>&1; then
          results+="failing"$'\n'; echo "  fixture $fx: its wait $wait was not met, see $(basename "$flog")" >>"$log"; continue
        fi
      fi
      case $cur in BROKEN-*) results+="failing"$'\n'; echo "  skipped: fixture broken" >>"$log"; continue ;; esac
    elif [ "$kind" = step ]; then
      echo "test $i: step $name on $fx${wait:+, $wait}" >>"$log"
      if [ -z "$cur" ] || [ "$(key_fixture "$cur")" != "$fx" ]; then
        results+="failing"$'\n'; echo "  a step runs on the fixture of the row before it, and that is ${cur:-none}, not $fx" >>"$log"; continue
      fi
      case $cur in BROKEN-*) results+="failing"$'\n'; echo "  skipped: fixture broken" >>"$log"; continue ;; esac
      if [ "$wait" = alongside ]; then
        collect_along
        run_step "$name" "$tlog" "$STEP_HAND" </dev/null & along=$! along_log=$tlog
        echo "  started alongside the next row ($(basename "$tlog"))" >>"$log"
        continue
      fi
    else
      echo "test $i: $kind $name on $fx" >>"$log"
    fi
    case $kind in
      pytest)   run_pytest "$name" "$tlog" ;;
      instance) run_instance "$name" "$tlog" </dev/null ;;
      route)    run_route "$name" "$tlog" "$cur" </dev/null ;;
      step)     run_step "$name" "$tlog" "$STEP_HAND" </dev/null ;;
      ci)       run_job "$name" "$tlog" </dev/null ;;
      manifest) run_manifest "$name" "$tlog" ;;
      file)     # a file passes only when it exists and is not empty
                if [ -s "$ROOT/$name" ]; then echo "present and not empty: $name" >"$tlog"; else echo "empty: $name" >"$tlog"; false; fi ;;
    esac
    rc=$?
    case $rc in 0) results+="passing"$'\n' ;; 3) results+="not built"$'\n' ;; *) results+="failing"$'\n' ;; esac
    echo "  $(printf '%s' "$results" | tail -1) ($(basename "$tlog"))" >>"$log"
    collect_along
  done 3< <(tests_waits_of "$u") </dev/null
  collect_along
  case $cur in ""|BROKEN-*) ;; *) fixture_finish "$cur" "$d" "$u" ;; esac
  local s absent; s=$(printf '%s' "$results" | combine)
  absent=$(keep_absent "$d" "$u")
  if [ "$s" = passing ] && [ -n "$absent" ]; then
    s=failing; echo "failing: ${absent%; }" >>"$log"
    set_status "$u" "$s" "${absent%; }"; echo "$s"; return
  fi
  local n; n=$(printf '%s' "$results" | grep -c '')
  why="$n test(s), see evidence/$(slug "$u")/report.txt"
  # A row skipped on the staging host is said in the Why of STATUS.md too, not only in the report, in one plain
  # sentence a reader of the public STATUS.md can follow without the fixture codes.
  if [ "$skipped" != 0 ]; then
    local tests=tests was=were; [ "$n" = 1 ] && tests=test; [ "$skipped" = 1 ] && was=was
    why="$skipped of $n $tests $was not run, because the staging host's address (CONTRAST_CHECKS_STAGING_URL) is not set; see evidence/$(slug "$u")/report.txt."
  fi
  set_status "$u" "$s" "$why"
  echo "$s"
}

# evidence/STATUS.md: every id, part and timing id of the table. A row shows the status of the newest run only when that
# run was on the commit the file is headed with; otherwise it shows "not built" when a named test is absent and "not run"
# when every test exists, with the older run's status and commit in its Why.
write_status() {
  local f="$EVIDENCE/STATUS.md" u st when prof why rid com now
  now=$(tree_commit)
  {
    echo "# Status"
    echo
    echo "Generated by \`./scripts/checks/run.sh\` at $(stamp), commit $now."
    echo "A status is the one of the newest run of that id on this commit. \"not run\" means its tests exist but no run on"
    echo "this commit has recorded it: it is not a result, and it never counts as passing. A run on another commit is marked"
    echo "\"stale\" and does not count."
    echo
    echo "| Id | Tier | Due | Status | Run (UTC) | Commit | Profile | Why |"
    echo "|---|---|---|---|---|---|---|---|"
    while read -r u; do
      st=$(head_status "$u" "$now")
      if [ -f "$(unit_dir "$u")/status" ]; then
        local old
        IFS=$'\t' read -r old when prof why rid com <"$(unit_dir "$u")/status"
        com=${com:-unknown}
        if [ "$com" != "$now" ]; then why="newest run: $old on $com; $why"; com="$com (stale)"; fi
      else
        when="-"; prof="-"; why="-"; com="-"
      fi
      printf '| %s | %s | %s | %s | %s | %s | %s | %s |\n' "$u" "$(unit_tier "$u")" "$(unit_date "$u")" \
        "$st" "$when" "$com" "$prof" "$(printf '%s' "$why" | sed 's/|/\\|/g')"
    done < <(all_rows)
    if [ -f "$EVIDENCE/integrity/line" ]; then
      local il ia ic; IFS=$'\t' read -r il ia ic <"$EVIDENCE/integrity/line"
      echo
      echo "Integrity line of the newest gate, regression or dated run ($ia, commit $ic$([ "$ic" = "$now" ] || echo ', stale')): $il"
    fi
  } >"$f"
}

# head_status UNIT COMMIT: the status a unit has on that commit. A record of a run on it counts; with none, a gate line
# or split check combines its members, and a check is "not built" when a named test is absent or a row's fixture is one
# the harness does not make yet, otherwise "not run".
head_status() {
  local u=$1 now=$2 members m fx kind name st com
  if [ -f "$(unit_dir "$u")/status" ]; then
    IFS=$'\t' read -r st _ _ _ _ com <"$(unit_dir "$u")/status"
    [ "${com:-unknown}" = "$now" ] && { echo "$st"; return; }
  fi
  members=$(stands_of "$u")
  [ -z "$members" ] && [ "$(unit_field "$u" 4)" = parts ] && members=$(parts_of "$u")
  if [ -n "$members" ]; then
    for m in $members; do head_status "$m" "$now"; done | combine; return
  fi
  if [ "$(unit_row_kind "$u")" = time ]; then
    [ -s "$(unit_dir "$u")/seconds" ] && echo "not run" || echo "not built"; return
  fi
  [ -n "$(tests_of "$u" | awk -F'\t' '$2 != "keep"')" ] || { echo "not built"; return; }
  [ -z "$(keep_missing "$u")" ] || { echo "not built"; return; }
  while IFS=$'\t' read -r fx kind name; do
    [ "$kind" = keep ] && continue
    test_exists "$kind" "$name" >/dev/null || { echo "not built"; return; }
    case $kind in instance|route) fixture_known "$(fixture_for_today "$fx")" || { echo "not built"; return; } ;; esac
  done < <(tests_of "$u")
  echo "not run"
}
