#!/usr/bin/env bash
# The check of run.sh itself. Run from anywhere: bash scripts/checks/lib/skeleton/run-sh.sh
#  (a) In a fixture tree, a fake id whose test is absent, then failing, then passing reads "not built", "failing",
#      "passing", and evidence/STATUS.md follows; the same for a fake gate line that stands on it. A run reports only
#      those three; STATUS.md shows "not run" for an id whose tests exist and that has no record on its commit, and
#      that never counts as passing. A test of kind file passes only on a file that exists and is not empty. A second
#      fake id with a pytest test does the same in the harness's pytest container where Docker is present. An id with
#      one test counts 1 test. A record made on an uncommitted tree is labelled with a hash of that state: the same
#      state, the same label; a different state, a different label. A timing id counts only a measurement on the
#      hardware the table names and on the commit under test: one within its limit from another commit reads not built.
#  (b) In this tree: --due 2026-12-06 lists exactly the ids and parts due on 6 Dec; gate lists G-1 to G-38;
#      regression the ids of the regression suite; T-AC15 is known; an unknown id and an unknown profile exit non-zero; the table
#      holds 138 ids, 30 parts and 8 timing ids; AC-66 and G-27 stay "not built" with docs/LICENSES.md present and
#      job secrets passing, until the licence check has a test of its own.
#  (c) The fixture waits: every instance and route row of the table names a wait (stage:NAME, ready or stopped, or two
#      of them around a date), no row of another kind does, and every row waits as the rule gives it for its id and
#      fixture (stopped, a stage, or ready for every other row); with stand-ins for the progress lines, stage:NAME is met
#      only when that stage is done before any stage fails, stopped takes a failed start, a container gone before its
#      first progress line ends either wait at once, and a row with no wait or an unknown one makes no fixture; a
#      readiness wait gives up as soon as a stage has failed, read on a plain fixture from its stage rows; only F1
#      waiting ready records T-AC52. A readiness wait on a fixture of our own image takes only 200 with state ok, as our
#      start prints its ready line only then; a plain fixture before 10 Dec also takes a 503 whose one failing check is
#      bi saying a part of the dashboards is not there yet ("not built", "Cube <name> is not built.", "KPI <name> is not
#      posted."), and no other sentence of bi, nor any of them while another check fails beside bi.
#  (d) The stack's settings, with docker replaced by a recorder: by default every project is contrast-checks-... on
#      docker-compose.yml; CONTRAST_CHECKS_PREFIX names every project, the build's and the plain fixtures' too;
#      CONTRAST_CHECKS_COMPOSE_FILE replaces the Compose file of our own fixtures, and CONTRAST_CHECKS_COMPOSE_EXTRA is
#      laid over it; a plain fixture runs on plain-compose.yml with a file naming the exported CONTRAST_* settings, and
#      stack_down removes that file's folder.
#  (e) The new rows of this table parse, and the integrity line, in a fixture tree with a stand-in docker on PATH that
#      plays a first start whose stage code is done: a dated run prints "integrity passing" naming the fixture when the
#      integrity test passes, and exits 1 under "integrity failing" when it fails although the id passes, and under
#      "integrity not built" when the test is absent; a run of the id alone prints no integrity line. Two rows on one
#      fixture with different waits make it once and wait again before the second test, which does not run when that
#      second wait is not met.
#  (f) The reference's files reach the tests, with docker replaced by a recorder: an instance test gets
#      tests/reference/extras.json and board.json copied to /tmp/contrast-reference/ before it runs, and a route test's
#      container mounts tests/reference/ read only at /reference.
#  (g) The board's rows, AC-16 to AC-20, with AC-17's two rows on F2, and the fixtures of the classes' own tests under
#      them, the order value's three tests among AC-19's on F1; a row naming a fixture the harness does not make reads
#      "not built" in a run and in STATUS.md, never passing and never a crash, also beside a row that passes.
#  (h) The test-mode switch: a fixture written +test starts with CONTRAST_TEST_MODE=1, a profile that names it does the
#      same, and the next fixture without it starts with the run's own setting; +fresh gives each row a fixture of its
#      own; +class gives the consecutive rows of one test class one fixture, never the one of the row before them nor of
#      the next class, and +fresh wins over it; +share gives the consecutive rows written with it one fixture whatever
#      their class, and +fresh wins over it too; +debug starts the fixture with CONTRAST_LOG_LEVEL=debug, and the next one
#      without it with the run's own log level; an unknown modifier makes the fixture one the harness does not make; F1 in test mode records no T-AC52; every
#      modifier in the table is known; AC-36's five rows, each on a fresh F1 in test mode, read "not built" while their
#      methods are absent.
#  (i) The splits: S-4, AC-16, AC-25, AC-53 and AC-72 are each two parts and AC-44 three, with their own dates and rows, run
#      whole by their id and listed by date; G-6 stands on AC-16.1; AC-44's parts are TestRulesMode on F1, F1-key and
#      F9-rules, and AC-46's fallbacks run on F9 and then on F9-budget0; AC-49 runs the late callback's test on F1 in test
#      mode, where it makes its own state, then the worker's late work on the worker's own F1; AC-65.2's rows on F0-bare
#      are the resolve test and then the error shape with no workspace, one after the other, so the two share one
#      instance.
#  (j) Interrupts and leftovers, with the stand-in docker: a run sent TERM while its fixture starts ends at once with exit
#      143, removes that project's container, network and volume and leaves no file of its own; a run names the projects
#      an earlier run left under its prefix and removes none of them; before the integrity test a fixture waits until the
#      first-start runner has ended (not on a plain fixture, which has none), and a runner still running at the timeout
#      makes that fixture's integrity failing without the test run beside it; INT ends a run as TERM does, with exit 130;
#      a run interrupted while a plain fixture starts removes its project and its folder; stack_down drops its project's
#      entry and folder.
#  (k) The decision loop's rows: AC-32 is two parts (the first episode on 8 Dec, the KPI on 10 Dec), AC-32.1, AC-33, AC-35
#      and S-1 on F1 waiting ready, T-AC35's limit; every F1 row of an id that calls a test hook starts in test mode, and
#      those that release or decide each on a fresh F1 (a class's own rows, written +class, aside); no profile sets the
#      reservation mirror.
#  (l) tests/route/package.json names @axe-core/playwright and every other package at one exact version, and the lock
#      file holds the same: its root lists the same packages and versions, and it resolves @axe-core/playwright to it.
#  (m) The fixtures F2, F5 and F5-max3, with stand-ins for the stack, the gateway and iris session: F2 starts in test
#      mode, holds the worker before it previews due_now and approves with a new key, makes one pass, and is made only
#      when the packing task reads open (a pending task, a refused preview, or an approval that answers 409 or 200 fails
#      it, saying why); the wait released is met only on F2, by a 503 whose one failing check is production; F5 starts in
#      demo and test mode at a raised visitor limit its log states, makes two visitors with two cookie jars (one jar for
#      both is not made, since POST /workspace then answers with the first visitor's workspace), each sent from an address
#      of its own in X-Forwarded-For as the edge would send it (with none, a demo start makes no visitor and F5 is not
#      made), and writes them to visitors.json, and fails when POST /workspace makes none; F5-max3 adds CONTRAST_MAX_VISITORS=3, F5 does not; AC-50 runs on F5-max3.
#      F5-ahead adds CONTRAST_MAX_ANALYSES_AHEAD=4 and its log says so; F5 and F5-max3 leave it unset.
#      F7-badload starts with CONTRAST_LOAD_DATA=2 and is made only when stage data failed saying it is no load mode, no
#      later stage wrote a line and no base workspace exists; F0-bare is F1, ready, with the instance tests loaded and the
#      base workspace taken away, made only when the base row was there before and neither it, a plan row of it nor the
#      mirror's switch is after; F1-nofigure is made only when its delete took the one humidity figure row away.
#  (n) The step kind and kept files, in the fixture tree with the stand-in docker: a title, a step and the next title run
#      in order on one fixture, the step given hand.json (an empty object at first) and what it leaves written back; a
#      step alongside runs while the next row runs; each route row has an output folder of its own and all share one
#      hand-over folder; a failing step fails the id, a step with no row before it fails, one whose method is absent is
#      not built; an id passes only when the file its keep row names was left in its evidence folder, and a keep row that
#      names no file makes the id not built, in a run and in a status read without one; every file a keep row of the
#      table names is one its specs save. AC-37's supersede spec: its two titles with the harness's own step alongside the
#      second, on one F1 in test mode with every request logged, its keep row the screenshot the second title saves; the
#      step's class is in lib/steps/, which only a fixture that runs a step loads beside tests/instance/cls, and with it
#      taken out of a copy of the tree AC-37 reads not built, naming it; the step moves the date to 12 Dec, waits longer
#      than the title's four minutes, and reads the date back; a step's log shows the hand.json it left.
#  (o) The skeleton's own checks: every check the README's table names is in skeleton/, parses with bash -n, and
#      has its usage line; ipm-pin.sh, preflight-port.sh, preflight-cases.sh, rebuild.sh and dispatch.sh are among them.
#  (p) The rows of the import's and the install's newer tests, in a copy of this tree: TestMap, TestBomRefusals under
#      AC-1.1, TestVerifyFails under AC-4, TestLoadModes on F8-load0 and the three Contrast.Test.Install methods under
#      AC-55.2. While a method is absent its row and its id read "not built", never passing; with stand-in methods laid
#      in, the same rows are found and AC-1.1 and AC-4 read "not run"; F8-load0 is a fixture the harness makes.
#  (q) The thin slice's switches on a row, and timings a test measures: AC-35's row is on F1+slice; a fixture written
#      +slice starts with profile thin-slice's switches under any profile, and the next fixture without it gets each
#      switch back as the run was started with; a passed instance test's "timing T-ACn NAME SECONDS" log message is
#      written as that id's measurement when the table names the limit, and only then; AC-22's route row on a fresh F1
#      leaves the screenshot its keep row names; every timing an instance test logs names a limit the table has, and
#      TestAnalysis logs T-AC35's.
#  (r) The log line of a call a route test made: for each NAME-correlation-id.txt a spec saves, the instance's lines with
#      that id are written to NAME-log-line.txt (the query names the id, the lines lose their marker); a value that is
#      not a correlation id is never looked up; an id no line carries leaves no file; the row's own result stands;
#      AC-33's keep row names the file made from the id decision.spec.ts saves.
#  (s) The board's stock-lots test under AC-43: the row runs after the dashboard's, and while the method is absent the
#      id's report names it among what is not built.
#  (t) ipm-pin.sh removes its plain container with the container's volumes, before the run and when the check ends.
#  (u) The test classes that run on an instance of their own: the packing process's, the release routes', the worker's newer tests, the analysis at the
#      planner's choice, the decision's cancel, the KPI definitions', the weather service's and the rules' proposal
#      lines', and the packing sender's registration, each under the id it proves and on the fixture its class needs
#      (one fixture of its own for a class, written +class, after the id's other rows; the issue API's route where the
#      class needs it); every method
#      of those classes in one row and named in tests/instance/cls; with a method taken out, its id names it as not built.
#  (v) The install fixtures of the plain image, with stand-ins for its steps and the instance: plain-install installs on
#      the empty instance with the load on, F8-install on F8 with the load on, F8-load0 on F8 with no load parameter, each
#      by the README's line from a filesystem repository registered on the module's folder, then the waiting command,
#      then the stage rows are read; the log says where the README's line ran from; an install the package manager does
#      not list, or a waiting command that does not return, fails the fixture; for plain-install an error the install
#      prints or a stage row that is not done fails it too, while F8-install's stage that refuses does not.
#  (w) Every test method of every class the table names has a row: every Method Test* of each class that an instance
#      or step row names, in tests/instance/cls (or src), is named by a row; a method planted in a copy of the tree is
#      named as one without a row, and once it is taken out again none is; the integrity test a dated run runs on each
#      fixture needs none. The plan refresh's test has the harness's own gate G-31 on a fresh F1; F1-nofigure,
#      F7-badload and F0-bare are fixtures the harness makes. Every class file of tests/instance/cls/Contrast/Test with a
#      Method Test* and no row is listed in the table's header with why ("# no row yet: CLASS: why"), and no listed class
#      has a row: a planted class with no row, and a listed class given one, are each named; none is listed now. The
#      sixteen classes that had no row each run under their id, on their fixtures, every method in file order, and the
#      column test under the harness's own gate G-32 on F1. A method listed in the header as "method with no row" needs
#      no row; two are listed now, the AI tests that need a TLS stand-in server no fixture makes yet, each with that
#      reason; a helper planted and listed in a copy asks none and is named once its line goes, and a listed method that
#      its class no longer holds is named, so its line goes with it. Every test of every spec of tests/route has a row
#      that runs it (the spec alone, or a title its own title holds) or is listed in the header with why ("# route test
#      with no row: SPEC "TITLE": why"): a test planted in a copy of a spec and a planted spec are each named, a row for
#      the planted test clears it, and a listed test that has a row or is gone from its spec is named; the humidity
#      panel is the one listed now. The workflow view's spec runs under the harness's own gate G-36 (its list on F1, a
#      decision on a fresh F1, the list on F2, the step that lets F2's hand-off worker go, packing started, two visitors
#      on F5), the open picture's under G-37 and the layout's under G-38, each on F1. G-35, the list's line for the
#      README's table of claims, is checked by hand: its one row reads its record in the release manifest.
#  (x) F10 and F11, with stand-ins for docker and curl: F11 makes nothing, fails saying why when its address is unset or
#      not https://<hostname> with no path, reads readiness at that address and stops nothing; in a run, an F11 row with
#      the address unset is skipped before anything starts, its report line and its id's Why saying why, and its id reads
#      not built while the rows before it run, and with an address of the wrong form the row starts and fails, saying why; F10 starts the demo with
#      one new visitor an hour per address, as its log says, with the edge's Compose file laid over ours, reads readiness
#      through the edge from the reader on its client network, and takes the edge down with the stack; a route row on F10
#      runs two client containers on that network, each with the edge's address, its own number and the gateway's address
#      on the edge's network (read from Docker; unread, no client runs and the row fails), and fails when either fails;
#      on F11 one container is given the staging host's address and no gateway address, once the row's new visitors,
#      counted in lib/staging-visitors.tsv, fit with those made from this machine in the last hour under ten, in one
#      ledger under the home folder for every tree (more: not run, saying the first time at which the row fits; a row
#      not counted does not run); every F11 row whose spec exists is counted. The edge's Compose file publishes no port
#      and names the edge's image by digest; the host lines include contrast.conf and are, line by line, the edge's
#      F10 form with the connector's stand-in filled in (the guard defaulting to 0); F11 refuses a plain http address.
#  (y) F9 and its variants, with docker recorded: F9 starts in test mode with the live branch on the stub, F9-rules the
#      same in Rules mode, F9-budget0 with a daily budget of 0, F1-key with a key and a model and no mode; the log never
#      holds the key's value.
#  (z) F7-readme, plain-failat and AC-2's changed file, with stand-ins: this tree's README.md gives its three start lines
#      as printed; in a fake tree whose README holds a block that clones and starts after one that only clones,
#      F7-readme builds nothing first, clones a bare copy of the tree's commit named as the printed address names its
#      repository, runs the other lines as printed in a fresh folder with the project and port only from the environment
#      (test mode on +test, the extra Compose file only through COMPOSE_FILE, and a COMPOSE_FILE of the caller's never),
#      logs the lines, the address used, the exit code and the seconds, and then waits; a start that fails fails it,
#      with ./scripts/preflight.sh run next in the clone and its lines logged, and never after a start that passes;
#      CONTRAST_CHECKS_CLONE_URL replaces the bare copy; a tree that is no git checkout is committed as it is first; a
#      README with no block that clones and starts is refused, saying why. plain-failat runs plain-empty's steps in test
#      mode, sets the point, installs, and is made only when stage workspace's row reads failed, readiness answers 503
#      (not 200, 500 or no answer) and the point was cleared, then the mark, the stage states noted, the install again
#      and the mark again, unchanged; each of those that does not hold (a snapshot that answers 0 or nothing among
#      them), a second load, or a row with no wait leaves it unmade. F0-changed copies the container's own
#      salesOrders.csv out, puts it back changed in one byte with its size kept, and fails when the container gives
#      none; fixtures.sh reads no data file of the tree.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CHECKS=$(cd "$HERE/../.." && pwd)
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}

WORK=$(mktemp -d)
trap 'rm -rf -- "${WORK:?}"' EXIT

# ---------------------------------------------------------------- (a)
T="$WORK/tree"
mkdir -p "$T/scripts/checks" "$T/.github/workflows" "$T/python/tests" "$T/docs"
cp "$CHECKS/run.sh" "$T/scripts/checks/run.sh"
cp -r "$CHECKS/lib" "$T/scripts/checks/lib"
# A stand-in for the fetcher of the contest's data files: the stand-in tree's tests read no data file, and this check
# makes no request, so the step that puts the files in place before pytest finds a fetcher that has nothing to do.
mkdir -p "$T/python/contrast_dataset"
printf 'import sys\nsys.exit(0)\n' >"$T/python/contrast_dataset/fetch.py"
rm -f "$T/scripts/checks/lib/jobs/"*.sh
# Fake ids: X-1 with a CI job, X-2 with a pytest test, X-3 with a test of kind file, G-90 a gate line on X-1, T-X9 a limit.
printf 'id\tX-1\tregression\t2026-12-06\n' >"$T/scripts/checks/ids.tsv"
printf 'test\tX-1\tCI\tci\tfake-job\n' >>"$T/scripts/checks/ids.tsv"
printf 'id\tX-2\tregression\t2026-12-06\n' >>"$T/scripts/checks/ids.tsv"
printf 'test\tX-2\tF3\tpytest\tpython/tests/test_fake.py::test_fake\n' >>"$T/scripts/checks/ids.tsv"
printf 'id\tX-3\tregression\t2026-12-06\n' >>"$T/scripts/checks/ids.tsv"
printf 'test\tX-3\tRepository\tfile\tdocs/fake.md\n' >>"$T/scripts/checks/ids.tsv"
printf 'id\tG-90\tgate\t2026-12-06\n' >>"$T/scripts/checks/ids.tsv"
printf 'stands\tG-90\tX-1\n' >>"$T/scripts/checks/ids.tsv"
printf 'time\tT-X9\tregression\t2026-12-06\tthe CI runner\n' >>"$T/scripts/checks/ids.tsv"
printf 'limit\tT-X9\tfake_limit\t10\n' >>"$T/scripts/checks/ids.tsv"
RUN="$T/scripts/checks/run.sh"

status_md() { awk -F'|' -v id="$1" '{ g = $2; gsub(/ /, "", g) } g == id { s = $5; gsub(/^ +| +$/, "", s); print s }' "$T/evidence/STATUS.md"; }
commit_md() { awk -F'|' -v id="$1" '{ g = $2; gsub(/ /, "", g) } g == id { s = $7; gsub(/^ +| +$/, "", s); print s }' "$T/evidence/STATUS.md"; }
reported() { "$RUN" "$1" 2>/dev/null | awk -v id="$1" '$1 == id { $1 = ""; sub(/^ +/, ""); print }'; }

stage_x1() {  # absent | failing | passing
  case $1 in
    absent) rm -f "$T/.github/workflows/fake-job.yml" "$T/scripts/checks/lib/jobs/fake-job.sh" ;;
    failing) echo 'name: fake-job' >"$T/.github/workflows/fake-job.yml"; echo 'exit 1' >"$T/scripts/checks/lib/jobs/fake-job.sh" ;;
    passing) echo 'name: fake-job' >"$T/.github/workflows/fake-job.yml"; echo 'exit 0' >"$T/scripts/checks/lib/jobs/fake-job.sh" ;;
  esac
}
for st in absent failing passing; do
  stage_x1 "$st"
  want=$st; [ "$st" = absent ] && want="not built"
  expect "(a) X-1 with its test $st, run.sh X-1" "$(reported X-1)" "$want"
  expect "(a) X-1 with its test $st, STATUS.md" "$(status_md X-1)" "$want"
  expect "(a) G-90 standing on X-1, run.sh G-90" "$(reported G-90)" "$want"
  expect "(a) G-90 standing on X-1, STATUS.md" "$(status_md G-90)" "$want"
done
"$RUN" X-1 >/dev/null 2>&1; expect "(a) exit code when passing" "$?" 0
stage_x1 failing; "$RUN" X-1 >/dev/null 2>&1; expect "(a) exit code when failing" "$?" 1
[ -f "$T/evidence/X-1/report.txt" ] && ok "(a) evidence/X-1/report.txt written" || bad "(a) no evidence/X-1/report.txt"

# A test of kind file passes only on a file that exists and is not empty.
expect "(a) X-3 with its file absent" "$(reported X-3)" "not built"
: >"$T/docs/fake.md"
expect "(a) X-3 with its file empty" "$(reported X-3)" "failing"
expect "(a) X-3 with its file empty, STATUS.md" "$(status_md X-3)" "failing"
echo 'text' >"$T/docs/fake.md"
expect "(a) X-3 with its file not empty" "$(reported X-3)" "passing"
expect "(a) X-3, an id with one test, counts 1 test" "$(cut -f4 "$T/evidence/X-3/status" | sed 's/ test(s).*//')" 1

# A run reports only the three statuses; "not run" is STATUS.md's word for an id with tests and no record, never passing.
rm -rf -- "${T:?}/evidence"
stage_x1 passing
out=$("$RUN" X-1 2>/dev/null | awk '{ $1 = ""; sub(/^ +/, ""); print }' | sort -u | tr '\n' ' ' | sed 's/ $//')
expect "(a) run.sh X-1 on fresh evidence prints only its own status" "$out" "passing"
expect "(a) X-3, its file present and never run, STATUS.md" "$(status_md X-3)" "not run"
expect "(a) X-2, its test absent and never run, STATUS.md" "$(status_md X-2)" "not built"
expect "(a) T-X9, no measurement and never run, STATUS.md" "$(status_md T-X9)" "not built"
bad_words=$(for u in X-1 X-2 X-3 G-90 T-X9; do "$RUN" "$u" 2>/dev/null; done | awk '{ $1 = ""; sub(/^ +/, "") } !/^(passing|failing|not built)$/' | wc -l | tr -d ' ')
expect "(a) run.sh lines with a status other than the three" "$bad_words" 0

# A timing id counts only measurements on the hardware the table names, made on the commit under test: the label the
# harness writes with a measurement, worked out here as run.sh does ("none" in this stand-in tree, no git checkout yet).
TC=$(CHECKS_DIR="$T/scripts/checks" ROOT="$T" bash -c '. "$1/scripts/checks/lib/common.sh"; tree_commit | tr " " "_"' _ "$T")
mkdir -p "$T/evidence/T-X9"
printf 'fake_limit 3 laptop 2026-11-28T00:00:00Z %s\n' "$TC" >"$T/evidence/T-X9/seconds"
expect "(a) T-X9 measured only on another machine" "$(reported T-X9)" "not built"
printf 'fake_limit 3 the_CI_runner 2026-11-28T00:00:30Z abc1234\n' >>"$T/evidence/T-X9/seconds"
expect "(a) T-X9 within its limit on the CI runner, but on another commit" "$(reported T-X9)" "not built"
printf 'fake_limit 3 the_CI_runner 2026-11-28T00:01:00Z %s\nfake_limit 2 laptop 2026-11-28T00:02:00Z %s\n' "$TC" "$TC" >>"$T/evidence/T-X9/seconds"
expect "(a) T-X9 within its limit on the CI runner" "$(reported T-X9)" "passing"
printf 'fake_limit 30 laptop 2026-11-28T00:03:00Z %s\n' "$TC" >>"$T/evidence/T-X9/seconds"
expect "(a) T-X9 ignores a later over-limit line from another machine" "$(reported T-X9)" "passing"
printf 'fake_limit 30 the_CI_runner 2026-11-28T00:04:00Z %s\n' "$TC" >>"$T/evidence/T-X9/seconds"
expect "(a) T-X9 over its limit on the CI runner" "$(reported T-X9)" "failing"

# Each STATUS.md row names the commit of its run, " with changes" for untracked files too, and marks older ones stale.
if command -v git >/dev/null 2>&1; then
  stage_x1 passing
  echo 'evidence/' >"$T/.gitignore"
  g() { git -C "$T" -c user.name=check -c user.email=check@example.invalid "$@" >/dev/null 2>&1; }
  g init -q; g add -A; g commit -q -m one
  c1=$(git -C "$T" rev-parse --short HEAD)
  reported X-1 >/dev/null
  expect "(a) STATUS.md commit of X-1 on a clean tree" "$(commit_md X-1)" "$c1"
  echo new >"$T/untracked.txt"
  reported X-1 >/dev/null
  l1=$(commit_md X-1)
  expect "(a) STATUS.md commit of X-1 with an untracked file" "$(printf '%s' "$l1" | sed 's/ [0-9a-f]\{12\}$/ <state>/')" "$c1 with changes <state>"
  reported X-1 >/dev/null
  expect "(a) the same uncommitted state gives the same label" "$(commit_md X-1)" "$l1"
  echo other >"$T/untracked.txt"
  reported X-1 >/dev/null; l2=$(commit_md X-1)
  [ "$l2" != "$l1" ] && ok "(a) a changed untracked file gives a new label: $l2" || bad "(a) a changed untracked file keeps the label $l1"
  echo '# a tracked change' >>"$T/.gitignore"
  reported X-1 >/dev/null; l3=$(commit_md X-1)
  [ "$l3" != "$l2" ] && [ "$l3" != "$l1" ] && ok "(a) a changed tracked file gives a new label: $l3" \
    || bad "(a) a changed tracked file keeps an earlier label $l3"
  sed -i '$d' "$T/.gitignore"; echo new >"$T/untracked.txt"
  reported X-1 >/dev/null
  expect "(a) going back to the first uncommitted state gives its label again" "$(commit_md X-1)" "$l1"
  g add -A; g commit -q -m two
  "$RUN" G-90 >/dev/null 2>&1
  c2=$(git -C "$T" rev-parse --short HEAD)
  expect "(a) STATUS.md row of a run outside any commit is stale" "$(commit_md T-X9)" "none (stale)"
  expect "(a) STATUS.md status of T-X9, measured but run outside any commit" "$(status_md T-X9)" "not run"
  expect "(a) STATUS.md row of the newest run, on the newest commit" "$(commit_md G-90)" "$c2"
  g commit -q --allow-empty -m three; "$RUN" T-X9 >/dev/null 2>&1
  expect "(a) STATUS.md row of X-1, run on an earlier commit, is stale" "$(commit_md X-1)" "$c2 (stale)"
  expect "(a) STATUS.md status of X-1, passing on an earlier commit, is not run" "$(status_md X-1)" "not run"
  expect "(a) STATUS.md status of G-90, standing on X-1 with no run on this commit" "$(status_md G-90)" "not run"
  stage_x1 absent; "$RUN" T-X9 >/dev/null 2>&1
  expect "(a) STATUS.md status of X-1, passing earlier, its test now absent" "$(status_md X-1)" "not built"
  expect "(a) STATUS.md status of G-90, standing on X-1 whose test is absent" "$(status_md G-90)" "not built"
  rm -rf -- "${T:?}/.git"; rm -f "$T/.gitignore" "$T/untracked.txt"
else
  echo "skip  (a) commit column: no git here"
fi

# The proof that no second load ran compares only complete marks (17 SC_Data tables with rows, and the %SQL_Diag line).
mark_check() { ( ROOT=$T; . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; mark_complete "$1" /dev/null ); echo $?; }
M="$WORK/mark"
LOADED="Location Carrier Product Customer Supplier InventoryThreshold ProductInventory SalesOrder SalesOrderLine SalesShipment SalesShipmentLine PurchaseOrder PurchaseOrderLine SupplyShipment SupplyShipmentLine DemandPlan BOM"
: >"$M"; expect "(a) an empty mark is refused" "$(mark_check "$M")" 1
n=0; for t in $LOADED; do n=$((n+1)); echo "MARK $t $n"; done >"$M"; echo 'MARK %SQL_Diag.Result 0' >>"$M"
expect "(a) a mark of the 17 loaded tables and the %SQL_Diag line is taken" "$(mark_check "$M")" 0
sed -i '1d' "$M"; expect "(a) a mark of 16 of them is refused" "$(mark_check "$M")" 1
echo 'MARK Location 0' >>"$M"; expect "(a) a mark with an empty table is refused" "$(mark_check "$M")" 1
n=0; for t in $LOADED; do n=$((n+1)); echo "MARK $t $n"; done >"$M"; echo 'MARK %SQL_Diag.Result error' >>"$M"
expect "(a) a mark whose %SQL_Diag query failed is refused" "$(mark_check "$M")" 1
expect "(a) the mark's tables are the 17 that Contrast.Import.Check.Files() lists" \
  "$( ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; echo $MARK_TABLES ) | tr ' ' '\n' | sort | paste -sd' ')" \
  "$(grep -o '"table": "[A-Za-z]*"' "$CHECKS/../../src/Contrast/Import/Check.cls" | sed 's/.*: "//; s/"//' | sort | paste -sd' ')"
{ n=0; for t in $LOADED; do n=$((n+1)); echo "MARK $t $n"; done; for i in $(seq 1 16); do echo "MARK Other$i 0"; done; echo 'MARK %SQL_Diag.Result 4'; } >"$M"
expect "(a) a mark of 33 tables, the 17 loaded ones with rows and 16 others empty, is taken" "$(mark_check "$M")" 0
grep -v '^MARK BOM ' "$M" >"$M.less"; echo 'MARK Other17 5' >>"$M.less"
expect "(a) one of the 17 missing is refused, whatever other table stands in for it" "$(mark_check "$M.less")" 1
sed 's/^MARK DemandPlan .*/MARK DemandPlan 0/' "$M" >"$M.less"
expect "(a) one of the 17 empty is refused" "$(mark_check "$M.less")" 1
sed 's/^MARK Carrier .*/MARK Carrier error/' "$M" >"$M.less"
expect "(a) one of the 17 whose count failed is refused" "$(mark_check "$M.less")" 1
fake_iris() { ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; iris_run() { cat >"$WORK/mark-script"; printf 'MARK Zed 1\nnoise\nMARK Abc 2\n'; }; iris_mark /dev/null ); }
expect "(a) the mark keeps only MARK lines, sorted" "$(fake_iris | paste -sd,)" "MARK Abc 2,MARK Zed 1"
grep -q "^ set tables=\"$LOADED\"\$" "$WORK/mark-script" && ok "(a) the mark's script counts the 17 loaded tables and no others" || bad "(a) the mark's script does not name the 17 loaded tables"

# Readiness after a restart counts only with a checkedAt from after it.
ready_check() { ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; ready_answer_ok 200 0 "$2" <<<"$1" ); echo $?; }
if command -v python3 >/dev/null 2>&1; then
  body='{"state": "ok", "checkedAt": "2026-12-11T14:05:02Z", "checks": []}'
  expect "(a) a ready answer checked before the restart is not taken" "$(ready_check "$body" 2026-12-11T14:06:00Z)" 1
  expect "(a) a ready answer checked after the restart is taken" "$(ready_check "$body" 2026-12-11T14:05:00Z)" 0
  expect "(a) a ready answer with no time limit is taken" "$(ready_check "$body" "")" 0
fi

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  printf 'import pytest\n\ndef test_fake():\n    pytest.skip("not yet")\n' >"$T/python/tests/test_fake.py"
  expect "(a) X-2 pytest with every test skipped" "$(reported X-2)" "not built"
  grep -q '1 skipped' "$T/evidence/X-2/"*.log && ok "(a) X-2 log records the skip" || bad "(a) X-2 log does not record the skip"
  rm -f "$T/python/tests/test_fake.py"
  expect "(a) X-2 pytest absent" "$(reported X-2)" "not built"
  printf 'def test_fake():\n    assert 1 == 2\n' >"$T/python/tests/test_fake.py"
  expect "(a) X-2 pytest failing, in the pinned container" "$(reported X-2)" "failing"
  expect "(a) X-2 STATUS.md" "$(status_md X-2)" "failing"
  printf 'import sys\n\ndef test_fake():\n    assert sys.version_info[:3] == (3, 12, 3)\n' >"$T/python/tests/test_fake.py"
  expect "(a) X-2 pytest passing, in the pinned container (Python 3.12.3)" "$(reported X-2)" "passing"
  expect "(a) X-2 STATUS.md" "$(status_md X-2)" "passing"
  grep -q 'Python 3.12.3 pytest 9.2.0' "$T/evidence/X-2/"*.log && ok "(a) X-2 ran in Python 3.12.3 with pytest 9.2.0" \
    || bad "(a) X-2 log does not show Python 3.12.3 with pytest 9.2.0"
else
  echo "skip  (a) X-2: no Docker here, the pytest container is not tried"
fi

# ---------------------------------------------------------------- (b)
R="$CHECKS/run.sh"
export EVIDENCE="$WORK/evidence-b"
list() { "$R" --list "$@" 2>/dev/null | tr '\n' ' ' | sed 's/ $//'; }
sorted() { tr ' ' '\n' | sort | tr '\n' ' ' | sed 's/ $//'; }

# The list of acceptance checks: the ids and parts due on 6 Dec.
expect "(b) --due 2026-12-06" "$(list --due 2026-12-06 | sorted)" "$(echo G-2 AC-1.1 AC-2 AC-3.1 AC-5 AC-54.1 AC-65.1 | sorted)"
expect "(b) gate" "$(list gate)" "$(for i in $(seq 1 38); do printf 'G-%s ' "$i"; done | sed 's/ $//')"
# The list of acceptance checks: the regression suite, and every timing limit but T-AC15.
expect "(b) regression" "$(list regression | sorted)" "$(echo AC-2 AC-3 AC-13 AC-14 AC-21 AC-22 AC-25 AC-28 AC-29 AC-35 AC-37 AC-38 \
  AC-39 AC-46 AC-49 AC-50 AC-53 AC-56.2 AC-59 AC-60.1 AC-64 AC-65 AC-67 AC-71 AC-72 AC-77 AC-78 AC-79 AC-82 AC-84 T-AC4 T-AC52 T-AC24 T-AC35 T-AC63 T-AC58 T-AC80 | sorted)"
expect "(b) T-AC15 is known" "$(list T-AC15)" "T-AC15"
out=$("$R" T-AC15 2>/dev/null | awk '$1 == "T-AC15" { $1 = ""; sub(/^ +/, ""); print }')
expect "(b) run.sh T-AC15 with no measurement" "$out" "not built"
# --help prints the whole comment at the head of run.sh, its last line included, and nothing after it.
expect "(b) --help ends on the last line of the head's comment" "$("$R" --help 2>/dev/null | tail -1)" \
  "$(awk 'NR > 1 && !/^#/ { exit } { last = $0 } END { sub(/^# ?/, "", last); print last }' "$CHECKS/run.sh")"
expect "(b) --help starts on the head's first line of text" "$("$R" --help 2>/dev/null | head -1)" "The one command for every check of the list of acceptance checks."
"$R" --list AC-999 >/dev/null 2>&1; rc=$?
[ "$rc" -ne 0 ] && ok "(b) unknown id AC-999 exits $rc" || bad "(b) unknown id AC-999 exits 0"
"$R" --list due:x >/dev/null 2>&1; rc=$?
[ "$rc" -ne 0 ] && ok "(b) a target due:x exits $rc" || bad "(b) a target due:x exits 0"
"$R" --list --profile no-such-profile AC-5 >/dev/null 2>&1; rc=$?
[ "$rc" -ne 0 ] && ok "(b) unknown profile exits $rc" || bad "(b) unknown profile exits 0"
TB="$CHECKS/ids.tsv"
expect "(b) ids in the table" "$(awk -F'\t' '$1 == "id"' "$TB" | wc -l | tr -d ' ')" 139
expect "(b) ids AC-1 to AC-90, G-1 to G-38, J-1 to J-7, S-1 to S-4" \
  "$(awk -F'\t' '$1 == "id" { print $2 }' "$TB" | sort -V | tr '\n' ' ' | sed 's/ $//')" \
  "$( { seq 1 90 | sed 's/^/AC-/'; seq 1 38 | sed 's/^/G-/'; seq 1 7 | sed 's/^/J-/'; seq 1 4 | sed 's/^/S-/'; } | sort -V | tr '\n' ' ' | sed 's/ $//')"
expect "(b) parts" "$(awk -F'\t' '$1 == "part" { print $2 }' "$TB" | tr '\n' ' ' | sed 's/ $//')" \
  "S-4.1 S-4.2 AC-1.1 AC-1.2 AC-3.1 AC-3.2 AC-16.1 AC-16.2 AC-25.1 AC-25.2 AC-32.1 AC-32.2 AC-72.1 AC-72.2 AC-44.1 AC-44.2 AC-44.3 AC-53.1 AC-53.2 AC-54.1 AC-54.2 AC-54.3 AC-55.1 AC-55.2 AC-56.1 AC-56.2 AC-60.1 AC-60.2 AC-65.1 AC-65.2"
expect "(b) timing ids" "$(awk -F'\t' '$1 == "time" { print $2 }' "$TB" | sorted)" "$(echo T-AC15 T-AC4 T-AC52 T-AC24 T-AC35 T-AC63 T-AC58 T-AC80 | sorted)"

# AC-66 and G-27: not built while the licence check has no test of its own, even with the file there and job secrets passing.
T2="$WORK/tree2"
mkdir -p "$T2/scripts/checks" "$T2/.github/workflows" "$T2/docs"
cp "$CHECKS/run.sh" "$CHECKS/ids.tsv" "$T2/scripts/checks/"
cp -r "$CHECKS/lib" "$T2/scripts/checks/lib"
echo 'name: secrets' >"$T2/.github/workflows/secrets.yml"
echo 'exit 0' >"$T2/scripts/checks/lib/jobs/secrets.sh"
printf '# Licences\n\nEvery part and its licence.\n' >"$T2/docs/LICENSES.md"
r2() { EVIDENCE="$WORK/evidence-t2" "$T2/scripts/checks/run.sh" "$1" 2>/dev/null | awk -v id="$1" '$1 == id { $1 = ""; sub(/^ +/, ""); print }'; }
expect "(b) AC-66 with docs/LICENSES.md present and job secrets passing" "$(r2 AC-66)" "not built"
expect "(b) G-27 standing on AC-66" "$(r2 G-27)" "not built"

# ---------------------------------------------------------------- (c)
STAGES="instance ipm code data workspace product_loop"
wait_ok() {  # one side of a wait
  case $1 in ready|released|stopped) return 0 ;; stage:*) case " $STAGES " in *" ${1#stage:} "*) return 0 ;; esac ;; esac
  return 1
}
badwait=0 nwait=0 stray=0
while IFS=$'\t' read -r _ u fx kind name w extra; do
  case $kind in
    instance|route)
      nwait=$((nwait + 1))
      case $w in
        *~*~*) a=${w%%~*} r=${w#*~} dd=${r%%~*} b=${r#*~}
               { wait_ok "$a" && wait_ok "$b" && [[ $dd =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; } || { badwait=$((badwait + 1)); echo "      $u $fx: wait [$w]"; } ;;
        *) wait_ok "$w" || { badwait=$((badwait + 1)); echo "      $u $fx: wait [$w]"; } ;;
      esac ;;
    step) case ${w:-} in ""|alongside) ;; *) stray=$((stray + 1)); echo "      $u step: [$w], neither empty nor alongside" ;; esac ;;
    keep) ;;
    *) [ -z "${w:-}" ] || { stray=$((stray + 1)); echo "      $u $kind: a wait [$w] on a row that starts no fixture"; } ;;
  esac
  [ -z "${extra:-}" ] || { stray=$((stray + 1)); echo "      $u: a field after the wait"; }
done < <(awk -F'\t' '$1 == "test"' "$TB")
[ "$nwait" -gt 0 ] && ok "(c) $nwait instance and route rows read" || bad "(c) no instance or route rows read"
expect "(c) instance and route rows without a valid wait" "$badwait" 0
expect "(c) rows of other kinds with a wait (a step's alongside and a keep row's file aside), or with a field after it" "$stray" 0
# The rule, row by row over the whole column: the rows that judge a start's own records wait stopped (every part of AC-54
# but the rows of test classes on an instance of their own, which wait as their fixture does; AC-68, AC-2's changed half), and so do the rows on the fixtures that carry no first start of ours (plain-empty, F8, F8-install,
# F8-after-AC-55, F8-load0) and on the starts that stop (F7-died, F7-badload); the rows on F0-bare wait for stage data; AC-1, AC-3, AC-65.1 and AC-2's unchanged half wait for a stage; every row on F2 waits released, since F2
# holds the worker; every other row waits ready, the rows of the worker, the decision loop, a release and readiness among
# them. A new row has to fit one of these on purpose.
want_wait() {  # UNIT FIXTURE
  case $1 in
    AC-54.*) case $2 in *+class|*+class+*|*+share|*+share+*) ;; *) echo stopped; return ;; esac ;;
    AC-68) echo stopped; return ;;
    AC-2) case $2 in *changed*) echo stopped ;; *) echo "stage:data~2026-12-07~stage:workspace" ;; esac; return ;;
    AC-1.1|AC-3.1|AC-65.1) echo "stage:data~2026-12-07~stage:workspace"; return ;;
    AC-1.2|AC-3.2) echo stage:workspace; return ;;
  esac
  case $2 in
    plain-empty|F8|F8-install|F8-after-AC-55|F8-load0|F7-died|F7-died+*|F7-badload|F7-badload+*) echo stopped ;; F0-bare|F0-bare+*) echo stage:data ;;
    F2|F2+*) echo released ;; *) echo ready ;;
  esac
}
offrule=0 nrule=0 nstopped=0
while IFS=$'\t' read -r _ u fx kind _ w _; do
  nrule=$((nrule + 1)); [ "$w" = stopped ] && nstopped=$((nstopped + 1))
  ww=$(want_wait "$u" "$fx")
  [ "$w" = "$ww" ] || { offrule=$((offrule + 1)); echo "      $u $fx: wait [$w], the rule says [$ww]"; }
done < <(awk -F'\t' '$1 == "test" && ($4 == "instance" || $4 == "route")' "$TB")
expect "(c) instance and route rows read against the rule" "$nrule" "$nwait"
expect "(c) rows whose wait is not the rule's" "$offrule" 0
[ "$nstopped" -gt 0 ] && [ "$nstopped" -lt "$nrule" ] && ok "(c) $nstopped of $nrule rows wait stopped, the rest a stage or ready" \
  || bad "(c) $nstopped of $nrule rows wait stopped"

# T-AC52 is recorded only by F1 waiting ready, never by F1 under another wait or by another fixture; stand-ins for the start.
ta52() {  # CODE WAIT: what fixture_start records
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    stack_ready_to_use() { :; }; stack_build() { :; }; stack_new() { :; }; stack_up() { :; }; fixture_wait() { :; }
    timing_record() { printf 'recorded %s' "$1"; }
    fixture_start "$1" /dev/null "$2" ) 2>/dev/null
}
expect "(c) F1 waiting ready records" "$(ta52 F1 ready)" "recorded T-AC52"
expect "(c) F1 waiting stage:workspace records" "$(ta52 F1 stage:workspace)" ""
expect "(c) F1 waiting stopped records" "$(ta52 F1 stopped)" ""
expect "(c) F0 waiting ready records" "$(ta52 F0 ready)" ""

# The waits on stand-ins: progress lines from a file, the runner ended, readiness never asked.
L="$WORK/lines"
verdict() { printf '%b' "$1" | ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; stage_verdict "$2" ); }
expect "(c) data done, workspace failed: stage data" "$(verdict 'contrast stage data done 8s x\ncontrast stage workspace failed 0s y\n' data)" done
expect "(c) data done, workspace failed: stage workspace" "$(verdict 'contrast stage data done 8s x\ncontrast stage workspace failed 0s y\n' workspace)" failed
expect "(c) ipm failed: stage data" "$(verdict 'contrast stage instance done 4s x\ncontrast stage ipm failed 1s y\n' data)" failed
expect "(c) code skipped as already done" "$(verdict 'contrast stage code skipped 0s x\n' code)" done
expect "(c) data still running" "$(verdict 'contrast stage code done 6s x\n' data)" ""
waited() {  # LINES WAIT RUNNER: the exit code of fixture_wait on stand-ins
  printf '%b' "$1" >"$L"
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    STACK_TIMEOUT=5
    stack_progress() { cat "$L"; }; stack_runner() { echo "$RUNNER"; }; stack_wait_fresh_answer() { :; }; sleep() { :; }
    RUNNER=$3 fixture_wait "$2" /dev/null ); echo $?
}
FAILED='contrast stage instance done 4s a\ncontrast stage ipm done 20s b\ncontrast stage code done 6s c\ncontrast stage data done 8s d\ncontrast stage workspace failed 0s e\n'
expect "(c) wait stage:data on a start that failed at workspace" "$(waited "$FAILED" stage:data ended)" 0
expect "(c) wait stage:workspace on that start" "$(waited "$FAILED" stage:workspace ended)" 1
expect "(c) wait stopped on that start" "$(waited "$FAILED" stopped ended)" 0
expect "(c) wait stage:workspace while the runner is still at data" "$(waited 'contrast stage data done 8s d\n' stage:workspace running)" 1
expect "(c) wait stage:data, the runner ended before data" "$(waited 'contrast stage code done 6s c\n' stage:data ended)" 1
expect "(c) a row with no wait" "$(waited "$FAILED" "" ended)" 1
expect "(c) a row with an unknown wait" "$(waited "$FAILED" started ended)" 1
waited_why() {  # LINES WAIT RUNNER: the last line fixture_wait logs, with a timeout long enough to tell an early end
  printf '%b' "$1" >"$L"; : >"$WORK/wlog"
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    STACK_TIMEOUT=60
    stack_progress() { cat "$L"; }; stack_runner() { echo "$RUNNER"; }; stack_wait_fresh_answer() { :; }; sleep() { :; }
    RUNNER=$3 fixture_wait "$2" "$WORK/wlog" ) >/dev/null 2>&1
  grep -v '^$' "$WORK/wlog" | tail -1
}
expect "(c) wait stage:data, the container gone before any progress line" "$(waited_why '' stage:data gone)" \
  "the first-start runner ended (or the container stopped) before stage data was done"
expect "(c) wait stopped, the container gone before any progress line" "$(waited_why '' stopped gone)" "the contrast container is not running"
expect "(c) wait stage:data, no progress line yet and the runner not begun" "$(waited_why '' stage:data ended)" \
  "timed out after 60s waiting for stage data"
expect "(c) wait stopped, no progress line yet and the runner not begun" "$(waited_why '' stopped ended)" \
  "timed out after 60s waiting for the first-start runner to end"

# A readiness wait ends early when a stage has failed: on our stack from the progress lines, on a plain fixture from
# the stage rows read through Contrast.Setup (stand-in iris session answers), which no progress line replaces.
start_failed() {  # PLAIN LINES ROWS: the exit code of stack_start_failed
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    STACK_PLAIN=$1 LINES=$2 ROWS=$3
    stack_progress() { printf '%b' "$LINES"; }; compose() { cat >/dev/null; printf '%b' "$ROWS"; }
    stack_start_failed ) >/dev/null 2>&1; echo $?
}
ROWS_FAILED='\nPLAIN-STAGE instance \ncontrast-state: done\nPLAIN-STAGE ipm \ncontrast-state: done\nPLAIN-STAGE code \ncontrast-state: failed\n'
ROWS_DONE='\nPLAIN-STAGE instance \ncontrast-state: done\nPLAIN-STAGE ipm \ncontrast-state: running\n'
expect "(c) our stack, a progress line says failed" "$(start_failed '' "$FAILED" '')" 0
expect "(c) our stack, no stage failed" "$(start_failed '' 'contrast stage data done 8s d\n' "$ROWS_FAILED")" 1
expect "(c) a plain fixture, a stage row says failed" "$(start_failed 1 '' "$ROWS_FAILED")" 0
expect "(c) a plain fixture, no stage row failed" "$(start_failed 1 "$FAILED" "$ROWS_DONE")" 1
expect "(c) a plain fixture without Contrast.Setup" "$(start_failed 1 '' '\nPLAIN-STAGE instance \n<CLASS DOES NOT EXIST>\n')" 1
ready_why() {  # the last line stack_wait_ready logs on a plain fixture whose code stage failed, readiness never ok
  : >"$WORK/rlog"
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    STACK_PLAIN=1 STACK_TIMEOUT=20
    curl() { echo 503; }; compose() { cat >/dev/null; printf '%b' "$ROWS_FAILED"; }; sleep() { :; }
    stack_wait_ready "$WORK/rlog"; echo "exit $?" >>"$WORK/rlog" ) >/dev/null 2>&1
  grep -v '^$' "$WORK/rlog" | tr '\n' ' ' | sed 's/ $//'
}
if command -v python3 >/dev/null 2>&1; then
  expect "(c) a plain fixture's readiness wait after a failed stage" "$(ready_why)" "a stage of the first start failed not ready; last answer 503 exit 1"
fi

# ---------------------------------------------------------------- (d)
CALLS="$WORK/calls"
# Runs a few stack functions with docker recorded, not run; prints the recorded calls, one per line.
recorded() {  # ENV-ASSIGNMENTS... -- SHELL-CODE
  : >"$CALLS"
  ( for v in $(compgen -e | grep '^CONTRAST_'); do unset "$v"; done
    while [ "$1" != -- ]; do export "${1?}"; shift; done; shift
    . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    docker() { printf '%s\n' "$*" >>"$CALLS"; }
    eval "$1" ) >/dev/null 2>&1
  cat "$CALLS"
}
c=$(recorded -- 'stack_new /dev/null; compose ps')
expect "(d) default project and Compose file" "$(printf '%s' "$c" | sed -E 's/-[0-9]+-[0-9]+ / /')" "compose -p contrast-checks -f $(cd "$CHECKS/../.." && pwd)/docker-compose.yml ps"
c=$(recorded CONTRAST_CHECKS_PREFIX=c50x -- 'stack_new /dev/null; compose ps')
expect "(d) CONTRAST_CHECKS_PREFIX names the project" "$(printf '%s' "$c" | awk '{ print $3 }' | sed -E 's/-[0-9]+-[0-9]+$//')" c50x
c=$(recorded CONTRAST_CHECKS_PREFIX=c50x -- 'stack_build /dev/null')
expect "(d) CONTRAST_CHECKS_PREFIX names the build's project" "$(printf '%s' "$c" | awk '{ print $3 }')" c50x-build
c=$(recorded CONTRAST_CHECKS_COMPOSE_FILE=/srv/other.yml CONTRAST_CHECKS_COMPOSE_EXTRA=/srv/names.yml -- 'stack_new /dev/null; compose ps')
expect "(d) CONTRAST_CHECKS_COMPOSE_FILE with CONTRAST_CHECKS_COMPOSE_EXTRA over it" "$(printf '%s' "$c" | cut -d' ' -f4-)" "-f /srv/other.yml -f /srv/names.yml ps"
c=$(recorded CONTRAST_CHECKS_COMPOSE_FILE=sub/other.yml -- 'stack_new /dev/null; compose ps')
expect "(d) a relative CONTRAST_CHECKS_COMPOSE_FILE is read from the tree's root" "$(printf '%s' "$c" | cut -d' ' -f5)" "$(cd "$CHECKS/../.." && pwd)/sub/other.yml"
c=$(recorded CONTRAST_CHECKS_PREFIX=c50x CONTRAST_DEMO=0 CONTRAST_CHECKS_PORT=18999 -- 'plain_new /dev/null; compose ps; cat "$STACK_WORK/settings.yml" >>"$CALLS"; echo "WORK $STACK_WORK" >>"$CALLS"; stack_down /dev/null; [ -d "${STACK_WORK:-x}" ] || echo "WORK GONE" >>"$CALLS"')
expect "(d) a plain fixture's project" "$(printf '%s\n' "$c" | awk 'NR == 1 { print $3 }' | sed -E 's/-[0-9]+-[0-9]+$//')" c50x
expect "(d) a plain fixture's first Compose file" "$(printf '%s\n' "$c" | awk 'NR == 1 { print $5 }')" "$CHECKS/lib/plain-compose.yml"
expect "(d) the settings file names CONTRAST_DEMO and the port" "$(printf '%s\n' "$c" | grep -E '^ +- CONTRAST_' | tr -d ' -' | tr '\n' ' ' | sed 's/ $//')" "CONTRAST_DEMO CONTRAST_WEB_PORT"
expect "(d) the settings file names no harness setting" "$(printf '%s\n' "$c" | grep -c 'CONTRAST_CHECKS_')" 0
expect "(d) stack_down of a plain fixture takes the project down, removing no image by Compose's own rule, and removes its folder" \
  "$(printf '%s\n' "$c" | grep -c -e 'down -v --remove-orphans$' -e '^WORK GONE$')" 2
expect "(d) and asks which images the project built" \
  "$(printf '%s\n' "$c" | grep -c -E '^image ls --filter label=com\.docker\.compose\.project=c50x-[0-9]+-[0-9]+ --format ')" 1
d=$(printf '%s\n' "$c" | awk '$1 == "WORK" { print $2 }')
[ -n "$d" ] && [ ! -e "$d" ] && ok "(d) the plain fixture's folder is gone" || bad "(d) the plain fixture's folder $d is left"
# Of the images a project built, only the one Compose named after the project goes: an image the Compose file names
# stays, and so does another project's.
c=$(recorded CONTRAST_CHECKS_PREFIX=c50x -- 'docker() { printf "%s\n" "$*" >>"$CALLS"; case "$1 $2" in "image ls") printf "%s\n" "$STACK_PROJECT-gateway:latest" "mxsalata/contrast:1.0.0" "c50x-other-1-2-gateway:latest" ;; esac; }; plain_new /dev/null; stack_down /dev/null')
expect "(d) of the images the project built, stack_down removes only the one Compose named after the project" \
  "$(printf '%s\n' "$c" | grep '^image rm ' | sed -E 's/c50x-[0-9]+-[0-9]+/c50x-N-N/' | paste -sd, -)" "image rm c50x-N-N-gateway:latest"

# ---------------------------------------------------------------- (e)
row_of() { awk -F'\t' -v u="$1" -v n="$2" '$1 == "test" && $2 == u { i++; if (i == n) { $1 = $1; print; exit } }' OFS=' ' "$TB"; }
expect "(e) S-2's first row" "$(row_of S-2 1)" "test S-2 F7-readme instance Contrast.Test.Slice:TestDockerStart ready"
expect "(e) S-2's second row, the first screen on the same fixture" "$(row_of S-2 2)" "test S-2 F7-readme route tests/route/first-screen.spec.ts ready"
expect "(e) S-2's third row, on the same fixture" "$(row_of S-2 3)" "test S-2 F7-readme route tests/route/thin-slice.spec.ts ready"
expect "(e) AC-55.1's row" "$(row_of AC-55.1 1)" "test AC-55.1 plain-install instance Contrast.Test.Slice:TestIpmInstall ready"
expect "(e) AC-55.1's second row, the first screen on the same fixture" "$(row_of AC-55.1 2)" "test AC-55.1 plain-install route tests/route/first-screen.spec.ts ready"
# The route tests: the page's address by install route, the image by digest and of the version the specs pin, a lock file.
TREE=$(cd "$CHECKS/../.." && pwd)
expect "(e) the page path on the Docker route's fixture" "$(ROOT=$TREE; source "$CHECKS/lib/route.sh"; route_page_path F7-readme)" "/contrast/"
expect "(e) the page path on the IPM route's fixture" "$(ROOT=$TREE; source "$CHECKS/lib/route.sh"; route_page_path plain-install)" "/contrast/index.html"
expect "(e) the Playwright image is named by digest" "$(ROOT=$TREE; source "$CHECKS/lib/route.sh"; [[ $ROUTE_IMAGE =~ @sha256:[0-9a-f]{64}$ ]] && echo yes)" yes
expect "(e) the Playwright image's version is the one tests/route/package.json pins" \
  "$(ROOT=$TREE; source "$CHECKS/lib/route.sh"; route_image_version)" "$(ROOT=$TREE; source "$CHECKS/lib/route.sh"; route_version)"
expect "(e) tests/route has a lock file" "$([ -s "$TREE/tests/route/package-lock.json" ] && echo yes)" yes
expect "(e) AC-54.2's rows" "$(row_of AC-54.2 1); $(row_of AC-54.2 2)" \
  "test AC-54.2 F7 instance Contrast.Test.Setup:TestWorkspaceStage stopped; test AC-54.2 F7 instance Contrast.Test.Setup:TestReadiness stopped"
expect "(e) AC-54.3's rows" "$(row_of AC-54.3 1); $(row_of AC-54.3 2); $(row_of AC-54.3 3)" \
  "test AC-54.3 plain-failat instance Contrast.Test.Setup:TestStoppedStart stopped; test AC-54.3 CI ci resume; test AC-54.3 F7-monday instance Contrast.Test.Setup:TestScenarioWithoutFriday stopped"
expect "(e) AC-53.1's row: the preflight's cases in job instance" "$(row_of AC-53.1 1)" "test AC-53.1 CI ci instance"
expect "(e) AC-53.2's row: the README's statements in job readme" "$(row_of AC-53.2 1)" "test AC-53.2 CI ci readme"
expect "(e) AC-4's second row: the install the harness types on F8" "$(row_of AC-4 2)" "test AC-4 F8-install instance Contrast.Test.Import:TestRefuseNonEmpty stopped"
expect "(e) no profile sets the reservation mirror, so it runs at the product's default" \
  "$(awk -F'\t' '!/^#/ { for (i = 2; i <= NF; i++) if ($i ~ /^CONTRAST_RESERVATION_MIRROR=/) print $1, $i }' "$CHECKS/lib/profiles.tsv")" ""
# The slice's ids report not built while their tests are absent. A copy of the harness with no tests and no workflows
# keeps this true whichever of those tests the tree holds today; no fixture is made, as no row's test exists there.
T4="$WORK/tree4"
mkdir -p "$T4/scripts/checks"
cp "$CHECKS/run.sh" "$CHECKS/ids.tsv" "$T4/scripts/checks/"
cp -r "$CHECKS/lib" "$T4/scripts/checks/lib"
for u in S-2 AC-55.1 AC-54.2 AC-54.3 AC-53.1 AC-53.2 S-4.1 S-4.2 AC-25.1 AC-25.2 AC-49; do
  expect "(e) run.sh $u while its tests are absent" \
    "$(EVIDENCE="$WORK/evidence-t4" "$T4/scripts/checks/run.sh" "$u" 2>/dev/null | awk -v id="$u" '$1 == id { $1 = ""; sub(/^ +/, ""); print }')" "not built"
done

# The stand-in docker: Compose commands succeed; logs print a first start whose stage code and data are done; iris session
# answers what each harness script asks, with the integrity test's result taken from FAKE_INTEGRITY.
T3="$WORK/tree3" FB="$WORK/bin"
mkdir -p "$T3/scripts/checks" "$T3/tests/instance/cls/Contrast/Test" "$T3/tests/reference" "$FB"
cp "$CHECKS/run.sh" "$T3/scripts/checks/run.sh"; cp -r "$CHECKS/lib" "$T3/scripts/checks/lib"
printf 'id\tX-4\tregression\t2026-12-06\ntest\tX-4\tF0\tinstance\tContrast.Test.Fake:TestFake\tstage:data\n' >"$T3/scripts/checks/ids.tsv"
# X-5 and X-6: two rows on one F0, the first waiting stage:data, the second ready; due after the dated run above.
for u in X-5 X-6; do
  printf 'id\t%s\tregression\t2026-12-20\n' "$u"
  printf 'test\t%s\tF0\tinstance\tContrast.Test.Fake:TestFake\t%s\n' "$u" stage:data "$u" ready
done >>"$T3/scripts/checks/ids.tsv"
printf 'Class Contrast.Test.Fake Extends %%UnitTest.TestCase\n{\nMethod TestFake()\n{\n}\n}\n' >"$T3/tests/instance/cls/Contrast/Test/Fake.cls"
printf 'Class Contrast.Test.Integrity Extends %%UnitTest.TestCase\n{\nMethod TestReferences()\n{\n}\n}\n' >"$T3/tests/instance/cls/Contrast/Test/Integrity.cls"
echo '{}' >"$T3/tests/reference/extras.json"
printf 'services: {}\n' >"$T3/docker-compose.yml"
cat >"$FB/docker" <<'FAKE'
#!/usr/bin/env bash
[ -n "${FAKE_CALLS:-}" ] && [ "$1" != compose ] && echo "$*" >>"$FAKE_CALLS"
if [ "$1" != compose ]; then
  # Outside Compose: the projects already on this Docker (FAKE_LEFT), and one container, network and volume per project.
  a="$*"
  case $a in
    "ps -a --filter label=com.docker.compose.project --format"*) printf '%b' "${FAKE_LEFT:-}" ;;
    "ps -aq --filter label=com.docker.compose.project="*) echo "cid-${a##*=}" ;;
    "network ls -q --filter label=com.docker.compose.project="*) echo "net-${a##*=}" ;;
    "volume ls -q --filter label=com.docker.compose.project="*) echo "vol-${a##*=}" ;;
    run\ *) # a route test's container: FAKE_SHOT names a file it leaves in its output folder
      [ -n "${FAKE_ORDER:-}" ] && echo route >>"$FAKE_ORDER"
      if [ -n "${FAKE_SHOT:-}" ]; then
        for v in "$@"; do case $v in *:/out) printf 'png' >"${v%:/out}/$FAKE_SHOT" ;; esac; done
      fi ;;
  esac
  exit 0
fi
shift
while [ $# -gt 0 ]; do case $1 in -p|-f) shift 2 ;; *) break ;; esac; done
[ -n "${FAKE_CALLS:-}" ] && [ "$1" = up ] && echo "up TEST_MODE=${CONTRAST_TEST_MODE-unset}" >>"$FAKE_CALLS"
[ "${FAKE_HANG:-0}" = 1 ] && [ "$1" = up ] && sleep 30
[ -n "${FAKE_CPS:-}" ] && [ "$1" = cp ] && echo "cp $2 $3" >>"$FAKE_CPS"
case $1 in
  version|build|up|create|down|cp|restart|ps|top) exit 0 ;;
  logs) printf 'contrast stage instance done 4s a\ncontrast stage ipm done 9s b\ncontrast stage code done 6s c\ncontrast stage data done 8s d\n'
        [ "${FAKE_FAILED:-0}" = 1 ] && printf 'contrast stage workspace failed 0s e\n' ;;
  exec)
    case "$*" in *"iris session"*) ;; *) exit 0 ;; esac
    in=$(cat)
    case $in in
      *LoadDir*) [ -n "${FAKE_LOADS:-}" ] && printf '%s\n' "$in" >>"$FAKE_LOADS"; printf '\nLOADED 1\n' ;;
      *'Recorded("code")'*) printf '\ncontrast-state: done\n' ;;
      *TestReferences*) printf '\nRESULT %s\n' "${FAKE_INTEGRITY:-1}" ;;
      *'(hand)'*) [ -n "${FAKE_ORDER:-}" ] && echo "step start" >>"$FAKE_ORDER"
                  sleep "${FAKE_STEP_SLEEP:-0}"
                  [ -n "${FAKE_ORDER:-}" ] && echo "step end" >>"$FAKE_ORDER"
                  printf '\nSTEP %s\n' "${FAKE_STEP:-1}"; [ "${FAKE_STEP:-1}" = 1 ] || printf 'ERROR stub step failed\n'
                  printf '\nHAND {"visitorId":"v-1-friday","stepped":true}\n' ;;
      *DebugRunTestCase*) [ -n "${FAKE_ORDER:-}" ] && echo test >>"$FAKE_ORDER"; printf '\nRESULT 1\n' ;;
    esac ;;
esac
exit 0
FAKE
# The stand-in curl answers readiness: ok, or (FAKE_FAILED=1) failing.
cat >"$FB/curl" <<'FAKE'
#!/usr/bin/env bash
out=/dev/null
while [ $# -gt 0 ]; do case $1 in -o) out=$2; shift 2 ;; *) shift ;; esac; done
if [ "${FAKE_FAILED:-0}" = 1 ]; then
  printf '{"state": "failing", "checkedAt": "2026-12-01T00:00:00Z", "checks": [{"id": "workspace", "state": "fail"}]}' >"$out"; printf 503
else
  printf '{"state": "ok", "checkedAt": "2026-12-01T00:00:00Z", "checks": []}' >"$out"; printf 200
fi
FAKE
chmod +x "$FB/docker" "$FB/curl"
r3() { ( export PATH="$FB:$PATH" EVIDENCE="$WORK/evidence-t3" CONTRAST_CHECKS_START_TIMEOUT=5 FAKE_INTEGRITY=$1; shift
         "$T3/scripts/checks/run.sh" "$@" 2>/dev/null; echo "exit $?" ); }
out=$(r3 1 --due 2026-12-06)
expect "(e) a dated run, the integrity test passing: X-4" "$(printf '%s\n' "$out" | awk '$1 == "X-4" { print $2 }')" passing
expect "(e) a dated run, the integrity test passing: the line" "$(printf '%s\n' "$out" | grep '^integrity ')" "integrity passing on F0 (X-4)"
expect "(e) a dated run, the integrity test passing: exit" "$(printf '%s\n' "$out" | tail -1)" "exit 0"
grep -q 'Integrity line of the newest gate, regression or dated run .*: integrity passing on F0 (X-4)' "$WORK/evidence-t3/STATUS.md" \
  && ok "(e) STATUS.md carries the integrity line" || bad "(e) STATUS.md has no integrity line"
out=$(r3 0 --due 2026-12-06)
expect "(e) a dated run, the integrity test failing: X-4 still" "$(printf '%s\n' "$out" | awk '$1 == "X-4" { print $2 }')" passing
expect "(e) a dated run, the integrity test failing: the line" "$(printf '%s\n' "$out" | grep '^integrity ')" "integrity failing on F0 (X-4); ran on F0 (X-4)"
expect "(e) a dated run, the integrity test failing: exit" "$(printf '%s\n' "$out" | tail -1)" "exit 1"
out=$(r3 0 X-4)
expect "(e) the id alone: no integrity line" "$(printf '%s\n' "$out" | grep -c '^integrity ')" 0
expect "(e) the id alone: exit" "$(printf '%s\n' "$out" | tail -1)" "exit 0"
rm -f "$T3/tests/instance/cls/Contrast/Test/Integrity.cls"
out=$(r3 1 --due 2026-12-06)
expect "(e) a dated run, the integrity test absent: the line" "$(printf '%s\n' "$out" | grep '^integrity ' | cut -d: -f1)" "integrity not built"
expect "(e) a dated run, the integrity test absent: exit" "$(printf '%s\n' "$out" | tail -1)" "exit 1"

# Two rows on one fixture with different waits: the fixture is made once, waited for stage data, then waited again for
# readiness before the second test; when that second wait is not met, the second test does not run and the id fails.
out=$(r3 1 X-5)
expect "(e) two waits on one F0: X-5" "$(printf '%s\n' "$out" | awk '$1 == "X-5" { print $2 }')" passing
expect "(e) two waits on one F0: the fixture's waits, in order" \
  "$(grep '^wait ' "$WORK/evidence-t3/X-5/fixture-F0.log" | tr '\n' ' ' | sed 's/ $//')" "wait stage:data wait ready"
expect "(e) two waits on one F0: made once" "$(grep -c '^project ' "$WORK/evidence-t3/X-5/fixture-F0.log")" 1
expect "(e) two waits on one F0: readiness met before the second test" "$(grep -c '^ready (200)' "$WORK/evidence-t3/X-5/fixture-F0.log")" 1
out=$(FAKE_FAILED=1 r3 1 X-6)
expect "(e) the second wait not met: X-6" "$(printf '%s\n' "$out" | awk '$1 == "X-6" { print $2 }')" failing
expect "(e) the second wait not met: the report" "$(grep -c 'its wait ready was not met' "$WORK/evidence-t3/X-6/report.txt")" 1
expect "(e) the second wait not met: tests run" "$(grep -c '^  passing' "$WORK/evidence-t3/X-6/report.txt")" 1

# ---------------------------------------------------------------- (f)
c=$(recorded -- '. "$CHECKS/lib/instance.sh"; instance_load() { :; }; STACK_PROJECT=p; run_instance Contrast.Test.Board:TestMatchesPlan /dev/null')
for f in extras.json board.json; do
  expect "(f) an instance test gets tests/reference/$f in /tmp/contrast-reference/" \
    "$(printf '%s\n' "$c" | grep -c -- " cp $TREE/tests/reference/$f contrast:/tmp/contrast-reference/$f\$")" 1
done
mkdir -p "$WORK/route-log"
c=$(recorded -- '. "$CHECKS/lib/route.sh"; ROOT='"$TREE"'; run_route "tests/route/board.spec.ts \"summary\"" "'"$WORK"'/route-log/1.log" F1')
expect "(f) a route test's container mounts tests/reference/ at /reference, read only" \
  "$(printf '%s\n' "$c" | grep '^run ' | grep -c -- "-v $TREE/tests/reference:/reference:ro ")" 1

# ---------------------------------------------------------------- (g)
rows_of() { awk -F'\t' -v u="$1" '$1 == "test" && $2 == u { $1 = $1; print }' OFS=' ' "$TB" | paste -sd';' - | sed 's/;/; /g'; }
# The rows the list of acceptance checks names for AC-16 to AC-20; the board's, the evidence's and the workspace routes' own tests under them
# are read apart, by the fixtures they take.
OWN_G='instance Contrast\.Test\.(Workspace:|OrderValue:|Board:Test(TagFollowsBody|Pages|StaleCursor|ForeignCursor|BadQuery|ScenarioNotListed|FigureMissing|NotReadyBeforeData|OrderEvidenceRoute|PartRoute) |Evidence:Test(ReadyOrder|UnknownOrder|PartWithLots|EveryPart|ContextHeld|ContextMoves|PartWithoutLots|CaneShipmentCostByPart|OptionEffects|FreesThisOrder|ShortageRows|InboundNoEta|NoLastingStock|Receipts|ReceiptsInOrder) )'
listed_of() { rows_of "$1" | tr ';' '\n' | sed 's/^ //' | grep -vE "$OWN_G" | paste -sd';' - | sed 's/;/; /g'; }
own_g() { rows_of "$1" | tr ';' '\n' | sed 's/^ //' | grep -E "$OWN_G" | awk '{ print $3 }' | uniq | paste -sd' ' -; }
expect "(g) AC-16.1's rows" "$(listed_of AC-16.1)" 'test AC-16.1 F1 route tests/route/board.spec.ts "header" ready; test AC-16.1 F1 keep screenshot a-16-header.png; test AC-16.1 F1 route tests/route/header.spec.ts "header words" ready; test AC-16.1 F1+fresh route tests/route/header.spec.ts "header released row" ready; test AC-16.1 F1+fresh route tests/route/header.spec.ts "header more" ready; test AC-16.1 F1 route tests/route/header.spec.ts "header facts as one grey line" ready; test AC-16.1 F1 route tests/route/worklist-sign-in.spec.ts ready'
expect "(g) AC-16.2's row: the header's humidity status" "$(rows_of AC-16.2)" 'test AC-16.2 F1 route tests/route/humidity.spec.ts "chip" ready'
expect "(g) AC-17's rows" "$(listed_of AC-17)" 'test AC-17 F1 route tests/route/board.spec.ts "summary" ready; test AC-17 F1 route tests/route/board.spec.ts "finds" ready; test AC-17 F1 instance Contrast.Test.Board:TestMatchesPlan ready; test AC-17 F2 route tests/route/board.spec.ts "after release" released; test AC-17 F2 instance Contrast.Test.Board:TestMatchesPlanAfterRelease released; test AC-17 F1 route tests/route/phone-board.spec.ts "tabs" ready; test AC-17 F2 route tests/route/phone-board.spec.ts "released" released; test AC-17 F1 route tests/route/due-dates.spec.ts ready; test AC-17 F2 route tests/route/route-end.spec.ts released; test AC-17 F1 route tests/route/phone-first-screen.spec.ts ready'
expect "(g) AC-18's rows" "$(listed_of AC-18)" 'test AC-18 F1 route tests/route/board.spec.ts "start here" ready; test AC-18 F1 keep screenshot a-18-start-here-*.png; test AC-18 F1 route tests/route/board.spec.ts "contest tasks" ready; test AC-18 F1 route tests/route/tasks-answers.spec.ts ready'
expect "(g) AC-19's rows" "$(listed_of AC-19)" 'test AC-19 F1 route tests/route/evidence.spec.ts "lakeview" ready; test AC-19 F1 route tests/route/evidence.spec.ts "puts "What if this order went first?" on the first sheet of a phone" ready; test AC-19 F1 instance Contrast.Test.Evidence:TestLakeviewBundle ready; test AC-19 F1 route tests/route/why-not-place.spec.ts ready; test AC-19 F1 instance Contrast.Test.InboundOrder:TestPartAnswer ready; test AC-19 F1 instance Contrast.Test.InboundOrder:TestPartRoute ready; test AC-19 F1 instance Contrast.Test.InboundOrder:TestUnmatchedLines ready; test AC-19 F1 route tests/route/phone-board.spec.ts "why not" ready'
expect "(g) AC-20's rows" "$(listed_of AC-20)" 'test AC-20 F1 route tests/route/evidence.spec.ts "no lasting stock" ready'
expect "(g) AC-16.1: the workspace routes' own tests on an F1 in test mode of their own, the read before data on a start stage data stopped" "$(own_g AC-16.1)" "F1+test+class F7-badload+class"
expect "(g) AC-17: the board's reads on AC-17's F1, the plan short of a figure on F1-nofigure, the read before data on a start stage data stopped" "$(own_g AC-17)" "F1 F1-nofigure F7-badload+class"
expect "(g) AC-19: the evidence's and the board's answers on AC-19's F1, the moved context in test mode" "$(own_g AC-19)" "F1 F1+test"
expect "(g) AC-19: the order value's three tests on AC-19's F1" "$(rows_of AC-19 | tr ';' '\n' | grep -o 'Contrast\.Test\.OrderValue:Test[A-Za-z]* [a-z]*' | sed 's/^Contrast\.Test\.OrderValue://' | paste -sd' ' -)" "TestValueSum ready TestBoardShortValue ready TestShortageValues ready"
expect "(g) AC-20: the server side of no lasting stock on AC-20's F1" "$(own_g AC-20)" "F1"
# X-7: a row on F0 that passes, then one on F99, a fixture the harness does not make; X-8: only the F99 row.
{ printf 'id\tX-7\tregression\t2026-12-21\n'
  printf 'test\tX-7\tF0\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'test\tX-7\tF99\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'id\tX-8\tregression\t2026-12-21\n'
  printf 'test\tX-8\tF99\tinstance\tContrast.Test.Fake:TestFake\tready\n'; } >>"$T3/scripts/checks/ids.tsv"
st3() { awk -F'|' -v id="$1" '{ g = $2; gsub(/ /, "", g) } g == id { s = $5; gsub(/^ +| +$/, "", s); print s }' "$WORK/evidence-t3/STATUS.md"; }
out=$(r3 1 X-8)
expect "(g) an id whose only row names a fixture the harness does not make" "$(printf '%s\n' "$out" | awk '$1 == "X-8" { $1 = ""; sub(/^ +/, ""); print }')" "not built"
expect "(g) its exit" "$(printf '%s\n' "$out" | tail -1)" "exit 1"
expect "(g) its report names the fixture" "$(grep -c 'fixture F99: not made by the harness yet' "$WORK/evidence-t3/X-8/report.txt")" 1
out=$(r3 1 X-7)
expect "(g) a passing row beside one on a fixture the harness does not make" "$(printf '%s\n' "$out" | awk '$1 == "X-7" { $1 = ""; sub(/^ +/, ""); print }')" "not built"
expect "(g) the passing row ran" "$(grep -c '^  passing' "$WORK/evidence-t3/X-7/report.txt")" 1
expect "(g) STATUS.md of X-7 after its run" "$(st3 X-7)" "not built"
rm -rf -- "${WORK:?}/evidence-t3/X-7" "${WORK:?}/evidence-t3/X-8"
r3 1 X-4 >/dev/null
expect "(g) STATUS.md of X-8, never run on this tree" "$(st3 X-8)" "not built"

# ---------------------------------------------------------------- (h)
unset CONTRAST_TEST_MODE
known() { ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; fixture_known "$1" ) && echo yes || echo no; }
expect "(h) F1+test+fresh is a fixture the harness makes" "$(known F1+test+fresh)" yes
expect "(h) plain-empty+test is one" "$(known plain-empty+test)" yes
expect "(h) F1+later, an unknown modifier, is not" "$(known F1+later)" no
expect "(h) F99+test is not" "$(known F99+test)" no
mode_after() {  # OUTER(unset|value) CODE: CONTRAST_TEST_MODE as stack_env leaves it after the shell code CODE
  ( for v in $(compgen -e | grep '^CONTRAST_'); do unset "$v"; done
    [ "$1" = unset ] || export CONTRAST_TEST_MODE="$1"
    . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"
    eval "$2"; echo "${CONTRAST_TEST_MODE-unset}" )
}
expect "(h) a row in test mode" "$(mode_after unset 'STACK_TEST_MODE=1; stack_env')" 1
expect "(h) a row in test mode, the run started with 0" "$(mode_after 0 'STACK_TEST_MODE=1; stack_env')" 1
expect "(h) the next fixture without it" "$(mode_after unset 'STACK_TEST_MODE=1; stack_env; STACK_TEST_MODE=; stack_env')" unset
expect "(h) the next fixture without it, the run started with 0" "$(mode_after 0 'STACK_TEST_MODE=1; stack_env; STACK_TEST_MODE=; stack_env')" 0
expect "(h) a profile that names CONTRAST_TEST_MODE=1" "$(mode_after unset 'profile_switches() { echo CONTRAST_TEST_MODE=1; }; stack_env')" 1
expect "(h) F1+test waiting ready records" "$(ta52 F1+test ready)" ""
level_after() {  # OUTER(unset|value) CODE: CONTRAST_LOG_LEVEL as stack_env leaves it after the shell code CODE
  ( for v in $(compgen -e | grep '^CONTRAST_'); do unset "$v"; done
    [ "$1" = unset ] || export CONTRAST_LOG_LEVEL="$1"
    . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"
    eval "$2"; echo "${CONTRAST_LOG_LEVEL-unset}" )
}
expect "(h) F1+test+debug is a fixture the harness makes" "$(known F1+test+debug)" yes
expect "(h) a row with every request logged" "$(level_after unset 'STACK_DEBUG=1; stack_env')" debug
expect "(h) the next fixture without it" "$(level_after unset 'STACK_DEBUG=1; stack_env; STACK_DEBUG=; stack_env')" unset
expect "(h) the next fixture without it, the run started with warn" "$(level_after warn 'STACK_DEBUG=1; stack_env; STACK_DEBUG=; stack_env')" warn
dbg_starts() {  # FIXTURE...: the log level each fixture_start brings up, the fixtures started one after another
  ( for v in $(compgen -e | grep '^CONTRAST_'); do unset "$v"; done
    . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    stack_ready_to_use() { :; }; stack_build() { :; }; stack_new() { :; }; fixture_wait() { :; }; timing_record() { :; }
    stack_up() { stack_env; printf '%s ' "${CONTRAST_LOG_LEVEL-unset}"; }
    : >"$WORK/dbg.log"; for f in "$@"; do fixture_start "$f" "$WORK/dbg.log" ready; done ) 2>/dev/null | sed 's/ $//'
}
expect "(h) fixture_start: F1+test+debug, then F1" "$(dbg_starts F1+test+debug F1)" "debug unset"
expect "(h) and the fixture's log says every request is logged" "$(grep -c '^every request logged: CONTRAST_LOG_LEVEL=debug$' "$WORK/dbg.log")" 1
badmod=0
while read -r f; do
  for side in ${f//\~/ }; do
    [[ $side =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && continue
    ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; fixture_modifiers_known "$side" ) ||
      { badmod=$((badmod + 1)); echo "      unknown modifier in $side"; }
  done
done < <(awk -F'\t' '$1 == "test" && ($4 == "instance" || $4 == "route") { print $3 }' "$TB" | sort -u)
expect "(h) fixtures in the table with an unknown modifier" "$badmod" 0
{ for u in X-10 X-11; do printf 'id\t%s\tregression\t2026-12-21\n' "$u"; done
  printf 'test\tX-10\tF0+test+fresh\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'test\tX-10\tF0+test+fresh\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'test\tX-10\tF0\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'test\tX-11\tF0+test\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'test\tX-11\tF0+test\tinstance\tContrast.Test.Fake:TestFake\tready\n'; } >>"$T3/scripts/checks/ids.tsv"
: >"$WORK/upcalls"
out=$(FAKE_CALLS="$WORK/upcalls" r3 1 X-10)
expect "(h) X-10, two fresh rows in test mode and a plain one" "$(printf '%s\n' "$out" | awk '$1 == "X-10" { print $2 }')" passing
expect "(h) each fresh row its own fixture, then the plain one: the starts" "$(grep '^up ' "$WORK/upcalls" | tr '\n' ' ' | sed 's/ $//')" \
  "up TEST_MODE=1 up TEST_MODE=1 up TEST_MODE=unset"
expect "(h) each fresh fixture has its own log" "$(ls "$WORK/evidence-t3/X-10/" | grep -c '^fixture-.*\.log$')" 3
expect "(h) a fixture's log says it is in test mode" "$(cat "$WORK/evidence-t3/X-10/"fixture-F0_test_fresh_*.log | grep -c '^test mode: CONTRAST_TEST_MODE=1$')" 2
: >"$WORK/upcalls"
FAKE_CALLS="$WORK/upcalls" r3 1 X-11 >/dev/null
expect "(h) two rows on F0+test share one fixture" "$(grep '^up ' "$WORK/upcalls" | tr '\n' ' ' | sed 's/ $//')" "up TEST_MODE=1"
printf 'Class Contrast.Test.FakeA Extends %%UnitTest.TestCase\n{\nMethod TestOne()\n{\n}\nMethod TestTwo()\n{\n}\n}\n' >"$T3/tests/instance/cls/Contrast/Test/FakeA.cls"
sed 's/FakeA/FakeB/' "$T3/tests/instance/cls/Contrast/Test/FakeA.cls" >"$T3/tests/instance/cls/Contrast/Test/FakeB.cls"
{ printf 'id\tX-12\tregression\t2026-12-21\n'
  printf 'test\tX-12\t%s\tinstance\tContrast.Test.%s\tready\n' F0+test Fake:TestFake F0+test+class FakeA:TestOne F0+test+class FakeA:TestTwo \
    F0+test+class FakeB:TestOne F0+test+class+fresh FakeB:TestTwo F0+test Fake:TestFake; } >>"$T3/scripts/checks/ids.tsv"
: >"$WORK/upcalls"
out=$(FAKE_CALLS="$WORK/upcalls" r3 1 X-12)
expect "(h) X-12, a class's rows after a row in test mode" "$(printf '%s\n' "$out" | awk '$1 == "X-12" { print $2 }')" passing
expect "(h) +class: the row before, one class's two rows, the next class, its +fresh row, the row after: the starts" \
  "$(grep -c '^up ' "$WORK/upcalls")" 5
expect "(h) +class: one fixture log per fixture written, the two F0+test starts in one" "$(ls "$WORK/evidence-t3/X-12/" | grep -c '^fixture-.*\.log$')" 4
expect "(h) +class: the two rows of one class on one fixture, the next class on its own" \
  "$(ls "$WORK/evidence-t3/X-12/" | grep '^fixture-F0_test_class_Fake.*\.log$' | paste -sd' ' -)" "fixture-F0_test_class_FakeA.log fixture-F0_test_class_FakeB.log"
{ printf 'id\tX-13\tregression\t2026-12-21\n'
  printf 'test\tX-13\t%s\tinstance\tContrast.Test.%s\tready\n' F0+test Fake:TestFake F0+test+share FakeA:TestOne F0+test+share FakeA:TestTwo \
    F0+test+share FakeB:TestOne F0+test+share+fresh FakeB:TestTwo F0+test Fake:TestFake; } >>"$T3/scripts/checks/ids.tsv"
: >"$WORK/upcalls"
out=$(FAKE_CALLS="$WORK/upcalls" r3 1 X-13)
expect "(h) X-13, two classes' rows written +share after a row in test mode" "$(printf '%s\n' "$out" | awk '$1 == "X-13" { print $2 }')" passing
expect "(h) +share: the row before, two classes' rows on one fixture, a +fresh row, the row after: the starts" \
  "$(grep -c '^up ' "$WORK/upcalls")" 4
expect "(h) +share: one fixture log per fixture written, the rows of both classes in one" \
  "$(ls "$WORK/evidence-t3/X-13/" | grep -c '^fixture-.*\.log$') $(ls "$WORK/evidence-t3/X-13/" | grep -c '^fixture-F0_test_share_share\.log$')" "3 1"
expect "(h) F1+test+share is a fixture the harness makes" "$(known F1+test+share)" yes
expect "(h) AC-36's rows of its loop tests" "$(rows_of AC-36 | tr ';' '\n' | sed 's/^ //' | grep ' Contrast.Test.Loop:' | paste -sd';' - | sed 's/;/; /g')" "$(for m in TestDecisionGuards TestDecideWhileDeciding TestDecideSuperseded TestDecideWhileRaising TestDecideOptionNotLegal; do
  printf 'test AC-36 F1+test+fresh instance Contrast.Test.Loop:%s ready; ' "$m"; done | sed 's/; $//')"
expect "(h) run.sh AC-36 while its methods are absent" \
  "$(EVIDENCE="$WORK/evidence-t4" "$T4/scripts/checks/run.sh" AC-36 2>/dev/null | awk '$1 == "AC-36" { $1 = ""; sub(/^ +/, ""); print }')" "not built"

# ---------------------------------------------------------------- (i)
dates_of() { awk -F'\t' -v u="$1" '($1 == "id" || $1 == "part") && index($2, u) == 1 { printf "%s %s %s; ", $2, $3, $4 }' "$TB" | sed 's/; $//'; }
expect "(i) S-4 and its parts" "$(dates_of S-4)" "S-4 slice parts; S-4.1 slice 2026-12-09; S-4.2 slice 2026-12-10"
expect "(i) AC-25 and its parts" "$(dates_of AC-25)" "AC-25 regression parts; AC-25.1 regression 2026-12-09; AC-25.2 regression 2026-12-10"
expect "(i) AC-53 and its parts" "$(dates_of AC-53)" "AC-53 regression parts; AC-53.1 regression 2026-12-09; AC-53.2 regression 2026-12-11"
expect "(i) AC-16 and its parts" "$(dates_of AC-16)" "AC-16 gate parts; AC-16.1 gate 2026-12-09; AC-16.2 gate 2026-12-10"
expect "(i) AC-44 and its parts" "$(dates_of AC-44)" "AC-44 gate parts; AC-44.1 gate 2026-12-10; AC-44.2 gate 2026-12-10; AC-44.3 gate 2026-12-10"
expect "(i) AC-72 and its parts" "$(dates_of AC-72)" "AC-72 regression parts; AC-72.1 regression 2026-12-10; AC-72.2 regression 2026-12-11"
expect "(i) G-6 stands on AC-16.1 and AC-17" "$(awk -F'\t' '$1 == "stands" && $2 == "G-6" { $1 = $1; print }' OFS=' ' "$TB")" "stands G-6 AC-16.1 AC-17"
expect "(i) AC-44.1's first row: Rules mode on F1" "$(rows_of AC-44.1 | cut -d';' -f1)" 'test AC-44.1 F1 instance Contrast.Test.AI:TestRulesMode ready'
expect "(i) AC-44.2's row: a key and a model and no provider" "$(rows_of AC-44.2)" 'test AC-44.2 F1-key instance Contrast.Test.AI:TestRulesMode ready'
expect "(i) AC-44.3's row: switched to rules" "$(rows_of AC-44.3)" 'test AC-44.3 F9-rules instance Contrast.Test.AI:TestRulesMode ready'
expect "(i) AC-46's fallbacks on F9, then on a budget of 0" "$(rows_of AC-46 | tr ';' '\n' | sed 's/^ //' | grep ':TestFallbacks ' | paste -sd';' - | sed 's/;/; /g')" \
  'test AC-46 F9 instance Contrast.Test.AI:TestFallbacks ready; test AC-46 F9-budget0 instance Contrast.Test.AI:TestFallbacks ready'
expect "(i) AC-72.1's first row: the route per issue in test mode, on an instance of its own" "$(rows_of AC-72.1 | cut -d';' -f1)" 'test AC-72.1 F1+test+fresh instance Contrast.Test.Loop:TestRoutePerIssue ready'
expect "(i) AC-72.2's first row: the KPI issues forgotten, in test mode on an instance of its own" "$(rows_of AC-72.2 | cut -d';' -f1)" 'test AC-72.2 F1+test+fresh instance Contrast.Test.Loop:TestForgetKpiIssues ready'
bare_rows() {  # TABLE ID: the id's F0-bare rows in order, "(not one after the other)" when another row comes between
  awk -F'\t' -v u="$2" '$1 == "test" && $2 == u { i++; if ($3 ~ /^F0-bare/) { if (last && i != last + 1) gap = 1; last = i
    printf "%s%s %s %s", (n++ ? "; " : ""), $3, $5, $6 } } END { if (gap) printf " (not one after the other)" }' "$1"
}
expect "(i) AC-65.2's rows on F0-bare: the resolve test, then the error shape with no workspace, one after the other" "$(bare_rows "$TB" AC-65.2)" \
  "F0-bare+class Contrast.Test.API:TestResolve stage:data; F0-bare+class Contrast.Test.API:TestErrorShapeNoWorkspace stage:data"
awk -F'\t' -v OFS='\t' '$1 == "test" && $2 == "AC-65.2" && $5 == "Contrast.Test.API:TestErrorShapeNoWorkspace" { held = $0; next } { print }
  $1 == "test" && $2 == "AC-65.2" && $5 == "Contrast.Test.API:TestStepsNeedTheRow" { print held }' "$TB" >"$WORK/ids-a652.tsv"
expect "(i) with the error shape moved to the end of AC-65.2 in a copy of the table, the gap is named" "$(bare_rows "$WORK/ids-a652.tsv" AC-65.2)" \
  "F0-bare+class Contrast.Test.API:TestResolve stage:data; F0-bare+class Contrast.Test.API:TestErrorShapeNoWorkspace stage:data (not one after the other)"
expect "(i) S-4.1's rows" "$(rows_of S-4.1)" 'test S-4.1 F11 route tests/route/staging-smoke.spec.ts "paths" ready; test S-4.1 F10 route tests/route/staging-smoke.spec.ts "paths" ready'
expect "(i) S-4.2's rows" "$(rows_of S-4.2)" 'test S-4.2 F1 instance Contrast.Test.ClientAddress:TestLocalIgnoresHeader ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestDemoOneAddress ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestDemoMissingHeader ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestDemoNotAnAddress ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestDemoTwoAddresses ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestIPv6ByItsFirst64Bits ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestDemoLoopback ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestCanonical ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestAddressOfRunningStart ready; test S-4.2 F1 instance Contrast.Test.ClientAddress:TestAddressInEachMode ready; test S-4.2 F11 route tests/route/staging-smoke.spec.ts "two visitors" ready; test S-4.2 F10 instance Contrast.Test.ClientAddress:TestAddressOfRunningStart ready; test S-4.2 F10 route tests/route/staging-smoke.spec.ts "client address" ready'
expect "(i) AC-25.1's first row" "$(rows_of AC-25.1 | cut -d';' -f1)" 'test AC-25.1 F2 instance Contrast.Test.Release:TestReservationMirror released'
expect "(i) AC-25.2's row" "$(rows_of AC-25.2)" 'test AC-25.2 F5 instance Contrast.Test.Workspace:TestVisitorReservesNoLot ready'
expect "(i) AC-49's rows" "$(rows_of AC-49)" 'test AC-49 F1+test instance Contrast.Test.Shortage:TestLateWorkNamesTask ready; test AC-49 F1+test+class instance Contrast.Test.Worker:TestLateWork ready'
expect "(i) no row is left on the split ids themselves" "$(awk -F'\t' '$1 == "test" && ($2 == "S-4" || $2 == "AC-16" || $2 == "AC-25" || $2 == "AC-44" || $2 == "AC-53" || $2 == "AC-72")' "$TB" | wc -l | tr -d ' ')" 0
expect "(i) run.sh --list S-4 names the id" "$(list S-4)" "S-4"
expect "(i) --due 2026-12-09 lists S-4.1, AC-16.1, AC-25.1 and AC-53.1 and none of their later parts" \
  "$(list --due 2026-12-09 | tr ' ' '\n' | grep -E '^(S-4|AC-16|AC-25|AC-44|AC-53|AC-72)' | tr '\n' ' ' | sed 's/ $//')" "S-4.1 AC-16.1 AC-25.1 AC-53.1"
expect "(i) --due 2026-12-10 adds AC-16.2, AC-72.1 and AC-44's three parts, not AC-72.2" \
  "$(list --due 2026-12-10 | tr ' ' '\n' | grep -E '^(AC-16|AC-44|AC-72)' | tr '\n' ' ' | sed 's/ $//')" "AC-16.1 AC-16.2 AC-72.1 AC-44.1 AC-44.2 AC-44.3"
expect "(i) --due 2026-12-11 lists every part" \
  "$(list --due 2026-12-11 | tr ' ' '\n' | grep -E '^(S-4|AC-16|AC-25|AC-44|AC-53|AC-72)' | tr '\n' ' ' | sed 's/ $//')" "S-4.1 S-4.2 AC-16.1 AC-16.2 AC-25.1 AC-25.2 AC-72.1 AC-72.2 AC-44.1 AC-44.2 AC-44.3 AC-53.1 AC-53.2"
out=$(EVIDENCE="$WORK/evidence-t4" "$T4/scripts/checks/run.sh" S-4 AC-25 AC-53 2>/dev/null | awk '{ printf "%s %s %s; ", $1, $2, $3 }' | sed 's/ *; $//; s/  */ /g')
expect "(i) run.sh S-4 AC-25 AC-53 while their tests are absent" "$out" "S-4 not built; AC-25 not built; AC-53 not built"
grep -q '^S-4.1 not built;S-4.2 not built' "$WORK/evidence-t4/S-4/report.txt" 2>/dev/null || tr '\n' ';' <"$WORK/evidence-t4/S-4/report.txt" | grep -q '^S-4.1 not built;S-4.2 not built' \
  && ok "(i) S-4's report names its two parts" || bad "(i) S-4's report does not name its two parts"

# ---------------------------------------------------------------- (j)
mkdir -p "$WORK/tmp-int"; : >"$WORK/calls-int"
( export PATH="$FB:$PATH" EVIDENCE="$WORK/evidence-int" CONTRAST_CHECKS_START_TIMEOUT=60 FAKE_HANG=1 FAKE_CALLS="$WORK/calls-int" \
    TMPDIR="$WORK/tmp-int" CONTRAST_CHECKS_PREFIX=c50selftest
  exec "$T3/scripts/checks/run.sh" X-4 ) >/dev/null 2>"$WORK/int-err" &
pid=$!
for _ in $(seq 1 150); do grep -q '^up TEST_MODE' "$WORK/calls-int" && break; sleep 0.1; done
t0=$(date +%s); kill -TERM "$pid"; wait "$pid"; rc=$?; t1=$(date +%s)
expect "(j) a run sent TERM while its fixture starts: exit" "$rc" 143
[ $((t1 - t0)) -lt 10 ] && ok "(j) it ended $((t1 - t0))s after the signal" || bad "(j) it took $((t1 - t0))s to end"
proj=$(grep -o 'label=com.docker.compose.project=c50selftest-[0-9-]*' "$WORK/calls-int" | head -1 | cut -d= -f3)
[ -n "$proj" ] && ok "(j) it looked up its fixture project $proj" || bad "(j) it looked up no fixture project"
expect "(j) it removed that project's container, network and volume" \
  "$(grep -c -x -e "rm -f cid-$proj" -e "network rm net-$proj" -e "volume rm vol-$proj" "$WORK/calls-int")" 3
expect "(j) it said so" "$(grep -c "removing fixture project $proj" "$WORK/int-err")" 1
expect "(j) it left no file of its own" "$(ls -A "$WORK/tmp-int" | wc -l | tr -d ' ')" 0
: >"$WORK/calls-int"
( export PATH="$FB:$PATH" EVIDENCE="$WORK/evidence-int" CONTRAST_CHECKS_START_TIMEOUT=5 FAKE_CALLS="$WORK/calls-int" \
    FAKE_LEFT='c50selftest-11-22\nc50selftest-build\nother-33\nc50selftest-11-22\n' CONTRAST_CHECKS_PREFIX=c50selftest
  "$T3/scripts/checks/run.sh" X-4 ) >"$WORK/left-out" 2>"$WORK/left-err"
expect "(j) a run names what an earlier run left under its prefix" \
  "$(grep -o 'left under the prefix c50selftest, not removed (a run may still be using them): [^;]*' "$WORK/left-err")" \
  "left under the prefix c50selftest, not removed (a run may still be using them): c50selftest-11-22"
expect "(j) and removes none of it" "$(grep -c -e 'c50selftest-11-22' -e 'other-33' "$WORK/calls-int")" 0
expect "(j) the run itself goes on" "$(awk '$1 == "X-4" { print $2 }' "$WORK/left-out")" passing
fin() {  # PLAIN: how many times the runner was read before the integrity test's stage check
  echo 0 >"$WORK/fin-n"; : >"$WORK/fin-out"; mkdir -p "$WORK/fin"
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; . "$CHECKS/lib/instance.sh"; . "$CHECKS/lib/status.sh"
    INTEGRITY_RUN=1 STACK_TIMEOUT=60 STACK_PLAIN=$1
    stack_runner() { local n; n=$(( $(cat "$WORK/fin-n") + 1 )); echo "$n" >"$WORK/fin-n"; [ "$n" -lt 3 ] && echo running || echo ended; }
    sleep() { :; }; fixture_stop() { :; }
    stage_code_done() { echo "after $(cat "$WORK/fin-n")" >>"$WORK/fin-out"; return 1; }
    fixture_finish F0 "$WORK/fin" X-1 ) >/dev/null 2>&1
  cat "$WORK/fin-out"
}
expect "(j) the integrity test waits until the runner has ended" "$(fin '')" "after 3"
expect "(j) a plain fixture does not wait" "$(fin 1)" "after 0"
# A runner that never ends within the start timeout: the integrity test is not run beside it, and the fixture's
# integrity reads failing, saying why.
rm -rf "$WORK/fin-ev"
( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; . "$CHECKS/lib/instance.sh"; . "$CHECKS/lib/status.sh"
  INTEGRITY_RUN=1 STACK_TIMEOUT=15 STACK_PLAIN="" EVIDENCE="$WORK/fin-ev" RUN_ID=r1
  stack_runner() { echo running; }; sleep() { :; }; fixture_stop() { :; }
  stage_code_done() { return 0; }; run_instance() { echo ran >>"$WORK/fin-ev/ran"; return 0; }
  mkdir -p "$WORK/fin-ev/x"; fixture_finish F0 "$WORK/fin-ev/x" X-1 ) >/dev/null 2>&1
expect "(j) a runner still running at the timeout: the fixture's integrity" "$(cut -f4 "$WORK/fin-ev/integrity/results.tsv" 2>/dev/null)" failing
expect "(j) and why" "$(grep -c 'the first-start runner had not ended after 15s' "$WORK/fin-ev/integrity/X-1-F0.log" 2>/dev/null)" 1
expect "(j) and the integrity test was not run beside it" "$([ -f "$WORK/fin-ev/ran" ] && echo ran || echo "not run")" "not run"
# Ctrl-C (INT) as TERM: exit 130 and the same removals. The run is started with INT at its default, as a terminal starts
# it: a newer bash starts a background command with INT ignored, and so does any shell that started this check in the
# background, and a script cannot trap a signal ignored at its start.
: >"$WORK/calls-int"
( export PATH="$FB:$PATH" EVIDENCE="$WORK/evidence-int" CONTRAST_CHECKS_START_TIMEOUT=60 FAKE_HANG=1 FAKE_CALLS="$WORK/calls-int" \
    TMPDIR="$WORK/tmp-int" CONTRAST_CHECKS_PREFIX=c50selftest
  exec env --default-signal=INT "$T3/scripts/checks/run.sh" X-4 ) >/dev/null 2>"$WORK/int-err" &
pid=$!
for _ in $(seq 1 150); do grep -q '^up TEST_MODE' "$WORK/calls-int" && break; sleep 0.1; done
kill -INT "$pid"; wait "$pid"; rc=$?
expect "(j) a run sent INT while its fixture starts: exit" "$rc" 130
proj=$(grep -o 'label=com.docker.compose.project=c50selftest-[0-9-]*' "$WORK/calls-int" | head -1 | cut -d= -f3)
expect "(j) INT: it removed that project's container, network and volume" \
  "$(grep -c -x -e "rm -f cid-$proj" -e "network rm net-$proj" -e "volume rm vol-$proj" "$WORK/calls-int")" 3
expect "(j) INT: it left no file of its own" "$(ls -A "$WORK/tmp-int" | wc -l | tr -d ' ')" 0
# An interrupt while a plain fixture starts: its project is removed and so is its folder (the settings file).
printf 'id\tX-20\tregression\t2026-12-20\ntest\tX-20\tplain-empty\tinstance\tContrast.Test.Fake:TestFake\tstopped\n' >>"$T3/scripts/checks/ids.tsv"
: >"$WORK/calls-int"
( export PATH="$FB:$PATH" EVIDENCE="$WORK/evidence-int" CONTRAST_CHECKS_START_TIMEOUT=60 FAKE_HANG=1 FAKE_CALLS="$WORK/calls-int" \
    TMPDIR="$WORK/tmp-int" CONTRAST_CHECKS_PREFIX=c50selftest
  exec "$T3/scripts/checks/run.sh" X-20 ) >/dev/null 2>"$WORK/int-err" &
pid=$!
for _ in $(seq 1 150); do grep -q '^up TEST_MODE' "$WORK/calls-int" && break; sleep 0.1; done
pw=$(ls -d "$WORK/tmp-int"/tmp.* 2>/dev/null | while read -r f; do [ -f "$f/settings.yml" ] && echo "$f"; done | head -1)
[ -n "$pw" ] && ok "(j) the plain fixture's folder is there while it starts" || bad "(j) no plain fixture folder while it starts"
kill -TERM "$pid"; wait "$pid"; rc=$?
expect "(j) a run sent TERM while a plain fixture starts: exit" "$rc" 143
proj=$(grep -o 'label=com.docker.compose.project=c50selftest-[0-9-]*' "$WORK/calls-int" | head -1 | cut -d= -f3)
[ -n "$proj" ] && ok "(j) it looked up the plain fixture's project $proj" || bad "(j) it looked up no plain fixture project"
expect "(j) it removed the plain project's container, network and volume" \
  "$(grep -c -x -e "rm -f cid-$proj" -e "network rm net-$proj" -e "volume rm vol-$proj" "$WORK/calls-int")" 3
expect "(j) and its folder, leaving no file of its own" "$([ -n "$pw" ] && [ ! -e "$pw" ] && ls -A "$WORK/tmp-int" | wc -l | tr -d ' ')" 0
# stack_down drops the project's entry and removes its folder; another project's entry stays.
mkdir -p "$WORK/sd/fx1"; printf 'other\t\n' >"$WORK/sd/live"
( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; STACK_LIVE_FILE="$WORK/sd/live"
  compose() { :; }; STACK_PROJECT=p1 STACK_WORK="$WORK/sd/fx1"; stack_live_add; stack_down /dev/null ) >/dev/null 2>&1
expect "(j) stack_down drops its entry, and keeps the other" "$(cut -f1 "$WORK/sd/live" | tr '\n' ' ' | sed 's/ $//')" other
expect "(j) stack_down removes the fixture's folder" "$([ -e "$WORK/sd/fx1" ] && echo there || echo gone)" gone

# ---------------------------------------------------------------- (k)
expect "(k) AC-32 and its parts" "$(dates_of AC-32)" "AC-32 gate parts; AC-32.1 gate 2026-12-08; AC-32.2 gate 2026-12-10"
expect "(k) AC-32.1's row" "$(rows_of AC-32.1)" "test AC-32.1 F1 instance Contrast.Test.Shortage:TestFirstEpisode ready"
expect "(k) AC-32.2's row" "$(rows_of AC-32.2)" "test AC-32.2 F1 instance Contrast.Test.Shortage:TestPartsShortKpi ready"
expect "(k) AC-33's route row" "$(rows_of AC-33 | cut -d';' -f1)" 'test AC-33 F1 route tests/route/decision.spec.ts "thin slice" ready'
expect "(k) S-1's row" "$(rows_of S-1)" "test S-1 F1 route tests/route/thin-slice.spec.ts ready"
expect "(k) T-AC35's limit" "$(awk -F'\t' '$1 == "limit" && $2 == "T-AC35" { print $3, $4 }' "$TB")" "awaiting_decision 10"
expect "(k) --due 2026-12-08 lists AC-32.1 and not AC-32.2" "$(list --due 2026-12-08 | tr ' ' '\n' | grep '^AC-32' | tr '\n' ' ' | sed 's/ $//')" "AC-32.1"
# The tests the list of acceptance checks names for an id; the classes that share one instance of their own are step (u)'s.
OWN_CLASSES='^Contrast\.Test\.(Packing|ReleaseRoutes|Worker|Analysis|DecisionTaskCancel|Kpi|Weather|Proposal):'
fx_of() { awk -F'\t' -v u="$1" -v own="$OWN_CLASSES" '$1 == "test" && $2 == u && ($4 == "instance" || $4 == "route") && $5 !~ own && $3 !~ /\+class(\+|$)/ { print $3 }' "$TB" | sort -u | tr '\n' ' ' | sed 's/ $//'; }
for u in AC-38 AC-42 AC-49 AC-67; do expect "(k) $u's F1 rows start in test mode" "$(fx_of "$u")" "F1+test"; done
# AC-14's F1 rows start in test mode; one of them is held under the other reading of the shelf life's last day too.
expect "(k) AC-14's F1 rows start in test mode, one also on F1-lastday" "$(fx_of AC-14)" "F1+test F1-lastday"
# AC-37's two loop rows each change the state the other needs, so each starts in test mode on an F1 of its own; its spec's
# rows then share one F1 in test mode with every request logged.
expect "(k) AC-37's F1 rows start in test mode, the loop's each on a fresh F1, the spec's on one with every request logged" "$(fx_of AC-37)" "F1+test+debug F1+test+fresh"
for u in AC-24 AC-26 AC-27 AC-28 AC-29 AC-36; do expect "(k) $u's rows each start on a fresh F1 in test mode" "$(fx_of "$u")" "F1+test+fresh"; done
# Every "after release" half runs on the one F2: AC-23's second row, AC-41's calls on F2 and AC-69's instance row.
expect "(k) AC-23's second row, on F2" "$(rows_of AC-23 | cut -d';' -f2 | sed 's/^ //')" "test AC-23 F2 instance Contrast.Test.Release:TestNothingReady released"
expect "(k) AC-41's rows on F2: the next lot after the release, by the route and on the board" "$(rows_of AC-41 | tr ';' '\n' | sed 's/^ //' | grep ' F2 ' | paste -sd'|' -)" \
  "test AC-41 F2 instance Contrast.Test.Tasks:TestNextLotAfterRelease released|test AC-41 F2 instance Contrast.Test.Tasks:TestNextLotOnTheBoardAfterRelease released"
expect "(k) AC-69's instance row, on F2" "$(rows_of AC-69 | tr ';' '\n' | sed 's/^ //' | grep ' instance ')" "test AC-69 F2 instance Contrast.Test.Release:TestAfterDueNow released"
expect "(k) profile thin-slice" "$(awk -F'\t' '$1 == "thin-slice" { $1 = $1; print }' "$CHECKS/lib/profiles.tsv")" \
  "thin-slice CONTRAST_ISSUE_ROUTE=api CONTRAST_PACKING_ROUTE=table"

# ---------------------------------------------------------------- (l)
if command -v python3 >/dev/null 2>&1; then
  pin=$(python3 -I - "$TREE/tests/route/package.json" "$TREE/tests/route/package-lock.json" <<'PY'
import json, re, sys
pkg, lock = (json.load(open(p)) for p in sys.argv[1:3])
deps = dict(pkg.get("dependencies", {}), **pkg.get("devDependencies", {}))
print("axe", deps.get("@axe-core/playwright", "absent"))
print("ranges", sum(1 for v in deps.values() if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", v)))
root = lock.get("packages", {}).get("", {})
print("root", "same" if dict(root.get("dependencies", {}), **root.get("devDependencies", {})) == deps else "differs")
print("resolved", lock.get("packages", {}).get("node_modules/@axe-core/playwright", {}).get("version", "absent"))
PY
)
  expect "(l) @axe-core/playwright in package.json" "$(printf '%s\n' "$pin" | awk '$1 == "axe" { print $2 }')" 4.14.0
  expect "(l) packages named by a range, not one version" "$(printf '%s\n' "$pin" | awk '$1 == "ranges" { print $2 }')" 0
  expect "(l) the lock's root lists package.json's packages and versions" "$(printf '%s\n' "$pin" | awk '$1 == "root" { print $2 }')" same
  expect "(l) the lock resolves @axe-core/playwright to it" "$(printf '%s\n' "$pin" | awk '$1 == "resolved" { print $2 }')" 4.14.0
else
  echo "skip  (l) no python3 here"
fi

# ---------------------------------------------------------------- (m)
mk() {  # CODE [WAIT]: runs fixture_start CODE WAIT (ready) on stand-ins; prints its exit code, then the calls and the fixture's log
  : >"$WORK/mk-calls"; : >"$WORK/mk-log"
  ( for v in $(compgen -e | grep '^CONTRAST_'); do unset "$v"; done
    . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    TMPDIR=$WORK; export TMPDIR
    stack_ready_to_use() { :; }; stack_build() { :; }; stack_new() { STACK_PROJECT=p; }
    stack_up() { stack_env; echo "up DEMO=${CONTRAST_DEMO-unset} TEST=${CONTRAST_TEST_MODE-unset} MAX=${CONTRAST_MAX_VISITORS-unset} PER=${CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR-unset}${CONTRAST_LOAD_DATA:+ LOAD=$CONTRAST_LOAD_DATA}${CONTRAST_MAX_ANALYSES_AHEAD:+ AHEAD=$CONTRAST_MAX_ANALYSES_AHEAD}" >>"$WORK/mk-calls"; }
    stack_wait_ready() { echo "ready${READY_HELD:+ held $READY_HELD}" >>"$WORK/mk-calls"; }; timing_record() { :; }
    stack_wait_stopped() { echo "stopped" >>"$WORK/mk-calls"; }; instance_load() { echo "load" >>"$WORK/mk-calls"; }
    stack_progress() { printf '%b' "${MK_PROGRESS:-}"; }
    iris_run() { local in; in=$(cat); case $in in
      *"Contrast_Data.Workspace WHERE id"*) echo "base read" >>"$WORK/mk-calls"; printf '\nBASE %s\n' "${MK_BASE:-0}" ;;
      *RemoveBase*) echo "base removed" >>"$WORK/mk-calls"; printf '\nBARE %s\n' "${MK_BARE:-1 0 0 0}" ;;
      *BoardFigure*) echo "figure removed" >>"$WORK/mk-calls"; printf '\nFIGURES %s\n' "${MK_FIGURES:-1 0}" ;;
      *EnableConfigItem*) echo "hold" >>"$WORK/mk-calls"; printf '\nHELD 1\n' ;;
      *TestRun*) echo "pass" >>"$WORK/mk-calls"; printf '\nPASS 1\n' ;;
      *PackingTask*) printf '\nTASK %s\n' "${MK_TASK:-open}" ;; esac; }
    # POST /workspace makes a new visitor for a request without a cookie, and answers 200 with the same workspace to one whose
    # jar already holds its cookie, as the route does; the jar written is a cookie file of curl's own form. As on a demo
    # start, a request that carries no X-Forwarded-For has no address and makes no visitor.
    curl() { local out="" url="" jar="" a="$*" n ws
      while [ $# -gt 0 ]; do case $1 in -o) out=$2; shift 2 ;; -c) jar=$2; shift 2 ;; -w|-X|-H|-b|--data-binary) shift 2 ;; -s) shift ;; *) url=$1; shift ;; esac; done
      xff=$(printf '%s' "$a" | grep -o 'X-Forwarded-For: [0-9.]*' | cut -d' ' -f2)
      echo "curl ${url#*/api/v1} key=$(case $a in *Idempotency-Key:*) echo yes ;; *) echo no ;; esac) jar=$([ -n "$jar" ] && basename "$jar" || echo no) header=$(case $a in *"X-Contrast-Request: 1"*) echo yes ;; *) echo no ;; esac)${xff:+ from=$xff}" >>"$WORK/mk-calls"
      case $url in
        */releases/preview) printf '{"previewToken": "pv-0123456789abcdef0123456789abcdef"}' >"$out"; printf '%s' "${MK_PREVIEW:-200}" ;;
        */releases) case ${MK_RELEASE:-201} in
            201) printf '{"release": {"releaseId": "rel-1-1", "totals": {"orders": 94}}}' >"$out"; printf 201 ;;
            200) printf '{"release": {"releaseId": "rel-1-1", "totals": {"orders": 94}}}' >"$out"; printf 200 ;;
            *)   printf '{"error": {"code": "preview_expired"}}' >"$out"; printf '%s' "$MK_RELEASE" ;; esac ;;
        */workspace)
          if [ "${MK_WORKSPACE_POST:-201}" != 201 ]; then printf '{"error": {"code": "not_found"}}' >"$out"; printf 404
          elif [ -z "$xff" ]; then printf '{"error": {"code": "server_error"}}' >"$out"; printf 500
          elif [ -n "$jar" ] && [ -s "$jar" ]; then ws=$(awk -F'\t' 'NF == 7 { print $7 }' "$jar" | tail -1)
            printf '{"created": false, "context": {"workspaceId": "%s", "kind": "visitor"}}' "$ws" >"$out"; printf 200
          else n=$(grep -c '^curl /workspace' "$WORK/mk-calls"); ws="v-$n-friday"
            printf '{"created": true, "context": {"workspaceId": "%s", "kind": "visitor"}}' "$ws" >"$out"
            [ -z "$jar" ] || printf '# Netscape HTTP Cookie File\n#HttpOnly_127.0.0.1\tFALSE\t/\tFALSE\t0\tcontrast_visitor\t%s\n' "$ws" >"$jar"
            printf 201; fi ;;
      esac; }
    fixture_wait() { echo "wait $1" >>"$WORK/mk-calls"; }
    fixture_start "$1" "$WORK/mk-log" "${2:-ready}"; echo "exit $?" >>"$WORK/mk-calls"
    [ -z "$STACK_WORK" ] || cp "$STACK_WORK/visitors.json" "$WORK/mk-visitors.json" 2>/dev/null ) >/dev/null 2>&1
  cat "$WORK/mk-calls"
}
if command -v python3 >/dev/null 2>&1; then
  expect "(m) F2: the steps in order" "$(mk F2 released | tr '\n' ';' | sed 's/;$//')" \
    "up DEMO=unset TEST=1 MAX=unset PER=unset;ready;hold;curl /releases/preview key=no jar=no header=yes;curl /releases key=yes jar=no header=yes;pass;wait released;exit 0"
  grep -q '^packing task of rel-1-1 after one pass: open$' "$WORK/mk-log" && ok "(m) F2's log names the release and its open packing task" || bad "(m) F2's log lacks the packing task line"
  expect "(m) F2 with the packing task pending" "$(MK_TASK=pending mk F2 released | tail -1)" "exit 1"
  expect "(m) F2 with the packing task pending: why" "$(grep -c 'is pending after one pass, not open' "$WORK/mk-log")" 1
  expect "(m) F2 with the preview refused" "$(MK_PREVIEW=409 mk F2 released | tail -1)" "exit 1"
  expect "(m) F2 with the preview refused: no approval sent" "$(MK_PREVIEW=409 mk F2 released | grep -c '^curl /releases key')" 0
  for a in 409 200; do
    expect "(m) F2 with the approval answering $a" "$(MK_RELEASE=$a mk F2 released | tail -1)" "exit 1"
    expect "(m) F2 with the approval answering $a: why" "$(grep -c '^the approval did not answer 201 with a release' "$WORK/mk-log")" 1
    expect "(m) F2 with the approval answering $a: no pass made" "$(grep -c '^pass$' "$WORK/mk-calls")" 0
  done
  # The wait released, on readiness answers: only F2's, a 503 whose one failing check is production (bi's not built aside
  # where ready_answer_ok is asked for it); a 200, another failing check, or production passing is not it.
  held() {  # CODE BEFORE CHECKS-JSON: ready_answer_ok with READY_HELD=production
    printf '{"state": "not_ready", "checkedAt": "2026-12-01T00:00:00Z", "checks": %s}' "$3" |
      ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; READY_HELD=production ready_answer_ok "$1" "$2" ) && echo met || echo "not met"; }
  expect "(m) released: 503, production failing alone" "$(held 503 0 '[{"id": "production", "state": "fail"}, {"id": "data", "state": "pass"}]')" met
  expect "(m) released: 503, production and bi not built before 10 Dec" "$(held 503 1 '[{"id": "production", "state": "fail"}, {"id": "bi", "state": "fail", "detail": "not built"}]')" met
  expect "(m) released: the same from 10 Dec" "$(held 503 0 '[{"id": "production", "state": "fail"}, {"id": "bi", "state": "fail", "detail": "not built"}]')" "not met"
  expect "(m) released: production and handoffs failing" "$(held 503 0 '[{"id": "production", "state": "fail"}, {"id": "handoffs", "state": "fail"}]')" "not met"
  expect "(m) released: production passing" "$(held 503 0 '[{"id": "production", "state": "pass"}, {"id": "data", "state": "fail"}]')" "not met"
  # The readiness answer's forms: a fixture of ours waits for 200; a plain fixture before 10 Dec also takes a 503 whose
  # one failing check is bi saying a part of the dashboards is not there yet, in any of the check's sentences for that.
  rdy() {  # BEFORE DETAIL [CODE]: ready_answer_ok on a 503 (or CODE) whose failing check is bi with DETAIL
    printf '{"state": "failing", "checkedAt": "2026-12-01T00:00:00Z", "checks": [{"id": "data", "state": "pass"}, {"id": "bi", "state": "fail", "detail": "%s"}]}' "$2" |
      ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; ready_answer_ok "${3:-503}" "$1" ) && echo met || echo "not met"; }
  expect "(c) readiness: 200 with state ok" "$( ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; ready_answer_ok 200 0 <<<'{"state": "ok", "checks": []}' ) && echo met || echo "not met")" met
  expect "(c) readiness, bi's not built aside: a cube not built" "$(rdy 1 'Cube ContrastHumidityLocation is not built.')" met
  expect "(c) readiness, bi's not built aside: a KPI not posted" "$(rdy 1 'KPI ContrastSupplierOnTimeRequested is not posted.')" met
  expect "(c) readiness, bi's not built aside: the older not built" "$(rdy 1 'not built')" met
  expect "(c) readiness, bi's not built aside: cube changes waiting are no such part" "$(rdy 1 'Cube changes have waited 70 s to be synchronised.')" "not met"
  expect "(c) readiness, bi's not built aside: KPI definitions not read are no such part" "$(rdy 1 'The KPI definitions could not be read from Supply Chain Orchestrator.')" "not met"
  expect "(c) readiness, bi's not built aside: a cube name with more after it" "$(rdy 1 'Cube A is not built. Then B.')" "not met"
  expect "(c) readiness without the aside: a cube not built" "$(rdy 0 'Cube ContrastHumidityLocation is not built.')" "not met"
  expect "(c) readiness without the aside: a KPI not posted" "$(rdy 0 'KPI ContrastSupplierOnTimeRequested is not posted.')" "not met"
  rdy2() {  # DETAIL ORDER: ready_answer_ok, the aside asked for, on a 503 where bi fails with DETAIL and data fails beside
    # it, bi listed first (ORDER bi) or data first
    local bi='{"id": "bi", "state": "fail", "detail": "'"$1"'"}' data='{"id": "data", "state": "fail", "detail": "no rows"}' c
    if [ "$2" = bi ]; then c="$bi, $data"; else c="$data, $bi"; fi
    printf '{"state": "failing", "checkedAt": "2026-12-01T00:00:00Z", "checks": [%s]}' "$c" |
      ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; ready_answer_ok 503 1 ) && echo met || echo "not met"; }
  for o in bi data; do
    expect "(c) readiness, bi's not built aside: a cube not built with data failing beside it, $o first" "$(rdy2 'Cube ContrastHumidityLocation is not built.' $o)" "not met"
    expect "(c) readiness, bi's not built aside: a KPI not posted with data failing beside it, $o first" "$(rdy2 'KPI ContrastSupplierOnTimeRequested is not posted.' $o)" "not met"
    expect "(c) readiness, bi's not built aside: the older not built with data failing beside it, $o first" "$(rdy2 'not built' $o)" "not met"
  done
  wr() {  # PLAIN DAY: stack_wait_ready's result while every answer is a 503 whose one failing check is bi, a cube not built
    ( export CONTRAST_CHECKS_TODAY=$2; . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
      STACK_PLAIN=$1 STACK_TIMEOUT=2
      curl() { local o=""; while [ $# -gt 0 ]; do [ "$1" = -o ] && o=$2; shift; done
        printf '{"state": "failing", "checks": [{"id": "bi", "state": "fail", "detail": "Cube ContrastHumidityLocation is not built."}]}' >"$o"; echo 503; }
      sleep() { :; }; stack_start_failed() { return 1; }
      stack_wait_ready "$WORK/wr.log" ) >/dev/null 2>&1 && echo met || echo "not met"; }
  expect "(c) a fixture of ours waiting ready on 8 Dec takes no 503, whatever bi says" "$(wr '' 2026-12-08)" "not met"
  expect "(c) a plain fixture waiting ready on 8 Dec takes bi's cube not built" "$(wr 1 2026-12-08)" met
  expect "(c) a plain fixture waiting ready on 10 Dec does not" "$(wr 1 2026-12-10)" "not met"
  expect "(m) released, bi's cube not built aside, on a plain stack only" "$(held 503 1 '[{"id": "production", "state": "fail"}, {"id": "bi", "state": "fail", "detail": "KPI ContrastDampSpell is not posted."}]')" met
  expect "(m) released: a 200" "$(held 200 0 '[]')" "not met"
  wr() {  # CODE: the real fixture_wait released on a fixture of that code, readiness stood in
    ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; FIXTURE_CODE=$1
      stack_wait_ready() { [ "${READY_HELD:-}" = production ]; }
      fixture_wait released "$WORK/wr-log" ) >/dev/null 2>&1 && echo met || echo "not met"; }
  expect "(m) released on F2 asks readiness with production held" "$(wr F2)" met
  expect "(m) released on F1 is refused" "$(wr F1)" "not met"
  expect "(m) F5: the steps in order" "$(mk F5 | tr '\n' ';' | sed 's/;$//')" \
    "up DEMO=1 TEST=1 MAX=unset PER=1000;ready;curl /workspace key=no jar=visitor-1.cookies header=yes from=198.51.100.11;curl /workspace key=no jar=visitor-2.cookies header=yes from=198.51.100.12;wait ready;exit 0"
  expect "(m) F5's log states the raised visitor limit" "$(grep -c 'visitor limit raised for the tests: CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR=1000' "$WORK/mk-log")" 1
  expect "(m) F5's two visitors have two workspaces" "$(grep -o 'workspace v-[0-9]*-friday' "$WORK/mk-log" | sort -u | wc -l | tr -d ' ')" 2
  expect "(m) F5's two visitors have two cookie jars" "$(grep -o 'jar=[^ ]*' "$WORK/mk-calls" | sort -u | tr '\n' ' ' | sed 's/ $//')" "jar=visitor-1.cookies jar=visitor-2.cookies"
  expect "(m) F5's visitors.json names both, each with its cookie" \
    "$(python3 -I -c 'import json,sys; v=json.load(open(sys.argv[1]))["visitors"]; print(" ".join(x["workspaceId"] + "=" + x["cookies"][0]["value"] for x in v))' "$WORK/mk-visitors.json" 2>&1)" \
    "v-1-friday=v-1-friday v-2-friday=v-2-friday"
  # One jar for both visitors: POST /workspace answers the second with the first's workspace, and F5 is not made.
  sed 's|"$STACK_WORK/visitor-$i.cookies" \\$|"$STACK_WORK/visitor-1.cookies" \\|' "$CHECKS/lib/fixtures.sh" >"$WORK/fixtures-one-jar.sh"
  grep -q 'visitor-1.cookies" \\$' "$WORK/fixtures-one-jar.sh" || bad "(m) the one-jar copy of fixtures.sh was not made"
  # With no X-Forwarded-For on its POST /workspace, a demo start reads no address and makes no visitor, and F5 is not made.
  sed '/"X-Forwarded-For: $FIXTURE_VISITOR_ADDRESS_PREFIX$i")$/s/"X-Forwarded-For: [^"]*"/""/' "$CHECKS/lib/fixtures.sh" >"$WORK/fixtures-no-address.sh"
  grep -q '^      "")$' "$WORK/fixtures-no-address.sh" || bad "(m) the copy of fixtures.sh without the address was not made"
  # F7-badload, F0-bare and F1-nofigure: each is made only when the instance shows the state its rows ask for.
  BADLOAD='contrast stage code done 19s c\ncontrast stage data failed 0s CONTRAST_LOAD_DATA=2 is not a load mode: remove that line\n'
  expect "(m) F7-badload: the steps in order" "$(MK_PROGRESS=$BADLOAD mk F7-badload stopped | tr '\n' ';' | sed 's/;$//')" \
    "up DEMO=unset TEST=unset MAX=unset PER=unset LOAD=2;stopped;base read;wait stopped;exit 0"
  expect "(m) F7-badload on a start whose stage data was done" "$(MK_PROGRESS='contrast stage data done 8s d\ncontrast stage workspace done 9s w\n' mk F7-badload stopped | tail -1)" "exit 1"
  expect "(m) F7-badload on a start that went on to stage workspace" "$(MK_PROGRESS="${BADLOAD}contrast stage workspace failed 0s w\n" mk F7-badload stopped | tail -1)" "exit 1"
  expect "(m) F7-badload where a base workspace exists" "$(MK_PROGRESS=$BADLOAD MK_BASE=1 mk F7-badload stopped | tail -1)" "exit 1"
  expect "(m) F7-badload where a base workspace exists: why" "$(grep -c 'holds a base workspace' "$WORK/mk-log")" 1
  expect "(m) F0-bare: the steps in order" "$(mk F0-bare stage:data | tr '\n' ';' | sed 's/;$//')" \
    "up DEMO=unset TEST=unset MAX=unset PER=unset;ready;load;base removed;wait stage:data;exit 0"
  expect "(m) F0-bare where the base row is still there after" "$(MK_BARE='1 1 0 0' mk F0-bare stage:data | tail -1)" "exit 1"
  expect "(m) F0-bare where plan rows of base are left" "$(MK_BARE='1 0 3 0' mk F0-bare stage:data | tail -1)" "exit 1"
  expect "(m) F0-bare where no base row was there before" "$(MK_BARE='0 0 0 0' mk F0-bare stage:data | tail -1)" "exit 1"
  expect "(m) F0-bare where the mirror's switch is left" "$(MK_BARE='1 0 0 1' mk F0-bare stage:data | tail -1)" "exit 1"
  expect "(m) F1-nofigure: the steps in order" "$(mk F1-nofigure ready | tr '\n' ';' | sed 's/;$//')" \
    "up DEMO=unset TEST=unset MAX=unset PER=unset;ready;figure removed;wait ready;exit 0"
  expect "(m) F1-nofigure where no humidity figure row was there to take away" "$(MK_FIGURES='0 0' mk F1-nofigure ready | tail -1)" "exit 1"
  one=$( ( mkdir -p "$WORK/one-jar/lib"; cp "$CHECKS/lib/"*.sh "$CHECKS/lib/profiles.tsv" "$WORK/one-jar/lib/"; cp "$WORK/fixtures-one-jar.sh" "$WORK/one-jar/lib/fixtures.sh"
           CHECKS="$WORK/one-jar"; mk F5 | tail -1 ) )
  expect "(m) F5 with both visitors on one jar is not made" "$one" "exit 1"
  noaddr=$( ( mkdir -p "$WORK/no-address/lib"; cp "$CHECKS/lib/"*.sh "$CHECKS/lib/profiles.tsv" "$WORK/no-address/lib/"; cp "$WORK/fixtures-no-address.sh" "$WORK/no-address/lib/fixtures.sh"
              CHECKS="$WORK/no-address"; mk F5 | tail -1 ) )
  expect "(m) F5 whose visitors are sent with no address is not made" "$noaddr" "exit 1"
  expect "(m) F5 when POST /workspace makes no visitor" "$(MK_WORKSPACE_POST=404 mk F5 | tail -1)" "exit 1"
  expect "(m) F5-max3" "$(mk F5-max3 | head -1)" "up DEMO=1 TEST=1 MAX=3 PER=1000"
  expect "(m) F5-ahead" "$(mk F5-ahead | tr '\n' ';' | sed 's/;$//')" \
    "up DEMO=1 TEST=1 MAX=unset PER=1000 AHEAD=4;ready;curl /workspace key=no jar=visitor-1.cookies header=yes from=198.51.100.11;curl /workspace key=no jar=visitor-2.cookies header=yes from=198.51.100.12;wait ready;exit 0"
  expect "(m) F5-ahead's log states the setting" "$(grep -c 'CONTRAST_MAX_ANALYSES_AHEAD=4' "$WORK/mk-log")" 1
  expect "(m) F5-ahead's visitors.json gives the setting to the specs" \
    "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("analysesAhead"))' "$WORK/mk-visitors.json" 2>&1)" 4
  expect "(m) F5 leaves the setting unset" "$(mk F5 | head -1 | grep -c AHEAD)" 0
  expect "(m) F5's visitors.json names no setting" \
    "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("analysesAhead"))' "$WORK/mk-visitors.json" 2>&1)" None
else
  echo "skip  (m) no python3 here"
fi
expect "(m) AC-50's first row" "$(rows_of AC-50 | cut -d';' -f1)" "test AC-50 F5-max3 instance Contrast.Test.Visitors:TestExpiry ready"
expect "(m) F2, F5 and F5-max3 are fixtures the harness makes" "$(for f in F2 F5 F5-max3; do known "$f"; done | tr '\n' ' ' | sed 's/ $//')" "yes yes yes"
expect "(m) F5-ahead is a fixture the harness makes" "$(known F5-ahead)" "yes"

# ---------------------------------------------------------------- (n)
# The step kind between two titles of one spec, and the files keep rows name, in the fixture tree with the stand-in docker.
mkdir -p "$T3/tests/route"
printf '{"devDependencies": {"@playwright/test": "%s"}}\n' "$( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/route.sh"; route_image_version)" >"$T3/tests/route/package.json"
echo '{}' >"$T3/tests/route/package-lock.json"
printf "test('first', async () => {});\ntest('second', async () => {});\n" >"$T3/tests/route/fake.spec.ts"
printf 'Class Contrast.Test.Fake Extends %%UnitTest.TestCase\n{\nMethod TestFake()\n{\n}\nClassMethod StepFake(hand As %%DynamicObject) As %%Status\n{\n Quit 1\n}\n}\n' >"$T3/tests/instance/cls/Contrast/Test/Fake.cls"
{
  # X-21: a title, a step, a title on one F0; X-22: the same with the step alongside the second title.
  for u in X-21 X-22; do
    w=""; [ "$u" = X-22 ] && w=alongside
    printf 'id\t%s\tregression\t2026-12-20\n' "$u"
    printf 'test\t%s\tF0\troute\ttests/route/fake.spec.ts "first"\tready\n' "$u"
    printf 'test\t%s\tF0\tstep\tContrast.Test.Fake:StepFake\t%s\n' "$u" "$w"
    printf 'test\t%s\tF0\tinstance\tContrast.Test.Fake:TestFake\tready\n' "$u"
    printf 'test\t%s\tF0\troute\ttests/route/fake.spec.ts "second"\tready\n' "$u"
  done
  # X-23: a step with no row before it; X-24: a step whose method does not exist.
  printf 'id\tX-23\tregression\t2026-12-20\ntest\tX-23\tF0\tstep\tContrast.Test.Fake:StepFake\n'
  printf 'test\tX-23\tF0\tinstance\tContrast.Test.Fake:TestFake\tready\n'
  printf 'id\tX-24\tregression\t2026-12-20\ntest\tX-24\tF0\tinstance\tContrast.Test.Fake:TestFake\tready\ntest\tX-24\tF0\tstep\tContrast.Test.Fake:StepAbsent\n'
  # X-25: a route row and a keep row naming its file; X-26: a keep row naming no file.
  printf 'id\tX-25\tregression\t2026-12-20\ntest\tX-25\tF0\troute\ttests/route/fake.spec.ts "first"\tready\ntest\tX-25\tF0\tkeep\tscreenshot\tx-25-*.png\n'
  printf 'id\tX-26\tregression\t2026-12-20\ntest\tX-26\tF0\troute\ttests/route/fake.spec.ts "first"\tready\ntest\tX-26\tF0\tkeep\tscreenshot\n'
} >>"$T3/scripts/checks/ids.tsv"
r3n() { ( export PATH="$FB:$PATH" EVIDENCE="$WORK/evidence-t3n" CONTRAST_CHECKS_START_TIMEOUT=5 FAKE_INTEGRITY=1 FAKE_ORDER="$WORK/order"
          "$T3/scripts/checks/run.sh" "$@" 2>/dev/null | awk -v id="$1" '$1 == id { $1 = ""; sub(/^ +/, ""); print }' ); }
: >"$WORK/order"
expect "(n) a title, a step and the next title on one fixture" "$(r3n X-21)" passing
expect "(n) they ran in order, the step before the next row" "$(paste -sd, "$WORK/order")" "route,step start,step end,test,route"
grep -q '^step Contrast.Test.Fake:StepFake with hand.json {}$' "$WORK/evidence-t3n/X-21/2-Contrast.Test.Fake_StepFake.log" 2>/dev/null \
  && ok "(n) the step was given hand.json, an empty object when no title wrote one" || bad "(n) the step's log does not show the hand.json it was given"
expect "(n) what the step left in hand.json, for the next title" "$(cat "$WORK/evidence-t3n/X-21/hand/hand.json" 2>/dev/null)" '{"visitorId":"v-1-friday","stepped":true}'
grep -q '^step Contrast.Test.Fake:StepFake left hand.json {"visitorId":"v-1-friday","stepped":true}$' "$WORK/evidence-t3n/X-21/2-Contrast.Test.Fake_StepFake.log" 2>/dev/null \
  && ok "(n) and the step's log shows what it left" || bad "(n) the step's log does not show what it left in hand.json"
expect "(n) one fixture for the whole id" "$(ls "$WORK/evidence-t3n/X-21/" | grep -c '^fixture-.*\.log$')" 1
: >"$WORK/order"
( export FAKE_CALLS="$WORK/calls-n"; : >"$FAKE_CALLS"
  FAKE_STEP_SLEEP=2 r3n X-22 >"$WORK/x22" )
expect "(n) a step alongside the next row" "$(cat "$WORK/x22")" passing
expect "(n) alongside: the next row ran while the step ran" "$(paste -sd, "$WORK/order")" "route,step start,test,step end,route"
outs=$(grep '^run ' "$WORK/calls-n" | grep -o -- "-v [^ ]*:/out " | sort -u | wc -l | tr -d ' ')
hands=$(grep '^run ' "$WORK/calls-n" | grep -o -- "-v [^ ]*/hand:/hand " | sort -u | wc -l | tr -d ' ')
expect "(n) the two route rows have output folders of their own, which Playwright empties as it starts" "$outs" 2
expect "(n) and one hand-over folder, at /hand" "$hands" 1
expect "(n) the hand-over folder is named for the specs" "$(grep '^run ' "$WORK/calls-n" | grep -c -- '-e CONTRAST_ROUTE_HAND=/hand ')" 2
expect "(n) a failing step fails the id" "$(FAKE_STEP=0 r3n X-21)" failing
expect "(n) a step with no row before it" "$(r3n X-23)" failing
grep -q 'a step runs on the fixture of the row before it' "$WORK/evidence-t3n/X-23/report.txt" && ok "(n) and the report says why" || bad "(n) the report does not say why"
expect "(n) a step whose method does not exist" "$(r3n X-24)" "not built"
grep -q 'no class method StepAbsent in tests/instance/cls/Contrast/Test/Fake.cls' "$WORK/evidence-t3n/X-24/report.txt" && ok "(n) and the report names it" || bad "(n) the report does not name the missing method"
expect "(n) a keep row's file left by its route row" "$(FAKE_SHOT=x-25-desktop.png r3n X-25)" passing
expect "(n) a keep row's file not left" "$(r3n X-25)" failing
expect "(n) and why, in its status" "$(cut -f4 "$WORK/evidence-t3n/X-25/status")" "the kept screenshot (x-25-*.png) is not in evidence/X-25/"
expect "(n) a keep row that names no file: not built, whatever the other rows do" "$(FAKE_SHOT=x-26.png r3n X-26)" "not built"
expect "(n) and why" "$(cut -f4 "$WORK/evidence-t3n/X-26/status")" "the kept screenshot: no row takes it yet"
expect "(n) the same in a status read without a run" \
  "$( . "$CHECKS/lib/common.sh"; TABLE="$T3/scripts/checks/ids.tsv"; ROOT=$T3; EVIDENCE="$WORK/evidence-none"; . "$CHECKS/lib/exists.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; . "$CHECKS/lib/status.sh"; head_status X-26 none 2>/dev/null)" "not built"
# AC-37's supersede spec in the table: two titles with the harness's own step alongside the second, on one F1 in test mode
# with every request logged; the step's class is the harness's (lib/steps/), loaded beside the instance tests.
expect "(n) AC-37's spec rows and the step between its titles" \
  "$(rows_of AC-37 | tr ';' '\n' | sed 's/^ //' | grep -E 'supersede\.spec\.ts|Contrast\.Checks\.|keep' | paste -sd';' - | sed 's/;/; /g')" \
  'test AC-37 F1+test+debug route tests/route/supersede.spec.ts "awaiting decision" ready; test AC-37 F1+test+debug step Contrast.Checks.Steps:MovePlanningDateOnSignal alongside; test AC-37 F1+test+debug route tests/route/supersede.spec.ts "evidence changed, then refresh" ready; test AC-37 F1 keep screenshot a-37-evidence-changed.png'
expect "(n) the step's class is found in the harness's lib/steps/" \
  "$( . "$CHECKS/lib/common.sh"; ROOT=$TREE; . "$CHECKS/lib/exists.sh"; test_exists step Contrast.Checks.Steps:MovePlanningDateOnSignal && echo found)" found
{ printf 'id\tX-27\tregression\t2026-12-20\n'
  printf 'test\tX-27\tF0+test+debug\troute\ttests/route/fake.spec.ts "first"\tready\n'
  printf 'test\tX-27\tF0+test+debug\tstep\tContrast.Checks.Steps:MovePlanningDateOnSignal\talongside\n'
  printf 'test\tX-27\tF0+test+debug\troute\ttests/route/fake.spec.ts "second"\tready\n'; } >>"$T3/scripts/checks/ids.tsv"
: >"$WORK/cps-n"; : >"$WORK/loads-n"
expect "(n) a harness step between two titles on one fixture with every request logged" "$(FAKE_CPS="$WORK/cps-n" FAKE_LOADS="$WORK/loads-n" r3n X-27)" passing
expect "(n) the step's fixture had lib/steps copied in beside the instance tests" \
  "$(grep -c -x -e "cp $T3/tests/instance/cls contrast:/tmp/contrast-instance-tests" -e "cp $T3/scripts/checks/lib/steps contrast:/tmp/contrast-harness-steps" "$WORK/cps-n")" 2
expect "(n) and both loaded" "$(grep -c -e 'LoadDir("/tmp/contrast-instance-tests/"' "$WORK/loads-n") $(grep -c -e 'LoadDir("/tmp/contrast-harness-steps/"' "$WORK/loads-n")" "1 1"
printf 'id\tX-28\tregression\t2026-12-20\ntest\tX-28\tF0\tinstance\tContrast.Test.Fake:TestFake\tready\n' >>"$T3/scripts/checks/ids.tsv"
: >"$WORK/cps-n"; : >"$WORK/loads-n"
expect "(n) an id of instance rows and no step" "$(FAKE_CPS="$WORK/cps-n" FAKE_LOADS="$WORK/loads-n" r3n X-28)" passing
expect "(n) its fixture had the instance tests copied in and loaded, and not lib/steps, so it holds no class of the harness's own" \
  "$(grep -c -x "cp $T3/tests/instance/cls contrast:/tmp/contrast-instance-tests" "$WORK/cps-n") $(grep -c -x "cp $T3/scripts/checks/lib/steps contrast:/tmp/contrast-harness-steps" "$WORK/cps-n") $(grep -c -e 'LoadDir("/tmp/contrast-instance-tests/"' "$WORK/loads-n") $(grep -c -e 'LoadDir("/tmp/contrast-harness-steps/"' "$WORK/loads-n")" "1 0 1 0"
# AC-37's step: the date it moves the planning date to is the one AC-37 (a) gives, 12 Dec; it waits longer than the four
# minutes the title before it may take to see the proposal await a decision; and it reads the date back after the change.
SC="$TREE/scripts/checks/lib/steps/Contrast/Checks/Steps.cls"
expect "(n) AC-37's step moves the planning date to 12 Dec" "$(sed -n 's/^Parameter NEXTDAY = "\(.*\)";$/\1/p' "$SC")" 2026-12-12
w=$(sed -n 's/^Parameter SIGNALWAIT = \([0-9]*\);$/\1/p' "$SC")
[ "${w:-0}" -gt 240 ] && ok "(n) AC-37's step waits $w s for the page's read, longer than the title's four minutes" || bad "(n) AC-37's step waits ${w:-no} s for the page's read, not longer than the title's four minutes"
expect "(n) AC-37's step reads the planning date before and after the change, and fails when it is not the next day" \
  "$(grep -c -e '^	Set before = \.\.PlanningDate()$' -e '^	Set after = \.\.PlanningDate()$' -e "^	If after '= \.\.#NEXTDAY Quit " "$SC")" 3
mv "$T3/scripts/checks/lib/steps/Contrast/Checks/Steps.cls" "$WORK/Steps.cls.away"
expect "(n) with the step's class taken out of a copy of the tree" "$(r3n X-27)" "not built"
grep -q 'no class file src/Contrast/Checks/Steps.cls, tests/instance/cls/Contrast/Checks/Steps.cls or scripts/checks/lib/steps/Contrast/Checks/Steps.cls' "$WORK/evidence-t3n/X-27/report.txt" \
  && ok "(n) and the report names where it was looked for" || bad "(n) the report does not name the step's class"
mv "$WORK/Steps.cls.away" "$T3/scripts/checks/lib/steps/Contrast/Checks/Steps.cls"
expect "(n) every keep row of the table that names a file names one its id's specs save" \
  "$(awk -F'\t' '$1 == "test" && $4 == "keep" && $6 != "" { print $2, $6 }' "$TB" | while read -r u f; do
       p=$(printf '%s' "$f" | sed 's/\*.*//; s/-log-line\.txt$/-correlation-id.txt/'); grep -lq -- "$p" "$TREE"/tests/route/*.spec.ts || echo "$u $f"; done | paste -sd, -)" ""

# (o) The skeleton's checks the README names.
SK="$CHECKS/lib/skeleton"
for f in ipm-pin.sh preflight-port.sh preflight-cases.sh rebuild.sh dispatch.sh; do
  grep -q "^| \`skeleton/$f\` |" "$CHECKS/lib/README.md" && ok "(o) the README names skeleton/$f" || bad "(o) the README does not name skeleton/$f"
done
for f in $(grep -o '^| `skeleton/[a-z-]*\.sh`' "$CHECKS/lib/README.md" | sed 's/^| `skeleton\///; s/`$//'); do
  [ -f "$SK/$f" ] && bash -n "$SK/$f" 2>/dev/null && head -5 "$SK/$f" | grep -q "bash scripts/checks/lib/skeleton/$f" \
    && ok "(o) skeleton/$f is there, parses and has its usage line" || bad "(o) skeleton/$f is missing, does not parse or has no usage line"
done

# (p) The import's and the install's newer tests.
expect "(p) AC-1.1's rows" "$(rows_of AC-1.1 | tr ';' '\n' | awk '{ print $5 }' | paste -sd' ')" \
  "Contrast.Test.Import:TestRowCounts Contrast.Test.ImportMap:TestMap Contrast.Test.Import:TestBomRefusals Contrast.Test.Import:TestDatasetFetch"
expect "(p) AC-4's rows" "$(rows_of AC-4 | tr ';' '\n' | awk '{ print $3, $5 }' | paste -sd,)" \
  "F1-restart Contrast.Test.Import:TestNoSecondLoad,F8-install Contrast.Test.Import:TestRefuseNonEmpty,F1 Contrast.Test.Import:TestVerifyFails,F1+test+fresh Contrast.Test.Import:TestSecondLoad"
expect "(p) AC-55.2's new rows" "$(rows_of AC-55.2 | tr ';' '\n' | awk '$5 ~ /TestLoadModes|Contrast.Test.Install:/ { print $3, $5 }' | paste -sd,)" \
  "F8-load0 Contrast.Test.Import:TestLoadModes,F1 Contrast.Test.Install:TestUserNotOurs,F1 Contrast.Test.Install:TestProductVersion,F1 Contrast.Test.Install:TestAdminPasswordFile,F1 Contrast.Test.Install:TestWorklistUser"
T5="$WORK/tree5"
mkdir -p "$T5/scripts/checks" "$T5/tests"
cp "$CHECKS/run.sh" "$CHECKS/ids.tsv" "$T5/scripts/checks/"; cp -r "$CHECKS/lib" "$T5/scripts/checks/lib"; cp -r "$TREE/tests/instance" "$T5/tests/"
st5() { ( . "$CHECKS/lib/common.sh"; TABLE="$T5/scripts/checks/ids.tsv"; ROOT=$T5; EVIDENCE="$WORK/evidence-t5"
  . "$CHECKS/lib/exists.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; . "$CHECKS/lib/status.sh"; "$@" 2>/dev/null ); }
NEWM="Contrast.Test.Import:TestBomRefusals Contrast.Test.Import:TestVerifyFails Contrast.Test.Import:TestLoadModes Contrast.Test.Install:TestUserNotOurs Contrast.Test.Install:TestProductVersion Contrast.Test.Install:TestAdminPasswordFile"
T5C="$T5/tests/instance/cls/Contrast/Test"
# drop_method FILE NAME: FILE without the method NAME (its signature line to the brace that closes it at column 0).
drop_method() {
  [ -f "$1" ] || return 0
  awk -v m="$2" 'skip { if ($0 == "}") skip = 0; next }
    $0 ~ "^[[:space:]]*(Class)?Method[[:space:]]+" m "[[:space:]]*\\(" { skip = 1; next } { print }' "$1" >"$1.tmp" && mv -- "$1.tmp" "$1"
}
printf 'Class X.T Extends %%UnitTest.TestCase\n{\n\n/// One.\nMethod TestOne()\n{\n  if 1 {\n    quit\n  }\n}\n\nMethod TestTwo()\n{\n}\n\n}\n' >"$WORK/drop.cls"
drop_method "$WORK/drop.cls" TestOne
expect "(p) a method is taken out of a copy with its body, and the next one kept" "$(grep -c 'TestOne\|quit' "$WORK/drop.cls"),$(grep -c '^Method TestTwo()$' "$WORK/drop.cls"),$(tail -1 "$WORK/drop.cls")" "0,1,}"
for n in $NEWM; do f="$T5C/${n%%:*}"; drop_method "$T5C/${f##*.}.cls" "${n#*:}"; done
expect "(p) the copy holds none of the newer methods, whatever this tree holds" \
  "$(for n in $NEWM; do st5 test_exists instance "$n" >/dev/null && echo "${n#*:}"; done | paste -sd' ' -)" ""
for u in AC-1.1 AC-4 AC-55.2 AC-1 AC-55 G-1; do expect "(p) $u while the newer methods are absent" "$(st5 head_status "$u" none)" "not built"; done
expect "(p) run.sh AC-1.1 while TestBomRefusals is absent" \
  "$(EVIDENCE="$WORK/evidence-t5r" "$T5/scripts/checks/run.sh" AC-1.1 2>/dev/null | awk '$1 == "AC-1.1" { $1 = ""; sub(/^ +/, ""); print }')" "not built"
grep -q 'TestBomRefusals' "$WORK/evidence-t5r/AC-1.1/report.txt" 2>/dev/null && ok "(p) and its report names the absent method" || bad "(p) the report does not name TestBomRefusals"
expect "(p) TestMap is in this tree and its row is found" "$(st5 test_exists instance Contrast.Test.ImportMap:TestMap >/dev/null; echo $?)" 0
for n in Import Install; do f="$T5C/$n.cls"; [ -f "$f" ] || printf 'Class Contrast.Test.%s Extends %%UnitTest.TestCase\n{\n}\n' "$n" >"$f"; done
for n in $NEWM; do m=${n#*:} f="$T5C/${n%%:*}"; f="$T5C/${f##*.}.cls"
  grep -q "^Method $m(" "$f" || { sed -i '$d' "$f"; printf 'Method %s()\n{\n}\n\n}\n' "$m" >>"$f"; }; done
for n in $NEWM; do expect "(p) with a stand-in, $n's row is found" "$(st5 test_exists instance "$n" >/dev/null; echo $?)" 0; done
expect "(p) AC-1.1 with the stand-ins in place" "$(st5 head_status AC-1.1 none)" "not run"
expect "(p) AC-4 with the stand-ins in place, its F8-install made by the harness" "$(st5 head_status AC-4 none)" "not run"
expect "(p) F8-load0 is a fixture the harness makes" "$(st5 fixture_known F8-load0; echo $?)" 0

# (q) The thin slice's switches on a row, and timings a test measures.
expect "(q) AC-35's first row, under the thin slice's switches until Thu 10 Dec, then on F1" "$(rows_of AC-35 | cut -d';' -f1)" "test AC-35 F1+slice~2026-12-10~F1 instance Contrast.Test.Loop:TestAnalysis ready"
expect "(q) on Tue 8 Dec" "$( . "$CHECKS/lib/common.sh"; TODAY=2026-12-08; fixture_for_today F1+slice~2026-12-10~F1)" F1+slice
expect "(q) from Thu 10 Dec" "$( . "$CHECKS/lib/common.sh"; TODAY=2026-12-10; fixture_for_today F1+slice~2026-12-10~F1)" F1
expect "(q) slice is a modifier the harness knows" "$( ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; fixture_known F1+slice ) 2>/dev/null; echo $?)" 0
sw_after() {  # OUTER(unset|value of CONTRAST_ISSUE_ROUTE) CODE: the two routes' switches as stack_env leaves them
  ( for v in $(compgen -e | grep '^CONTRAST_'); do unset "$v"; done
    [ "$1" = unset ] || export CONTRAST_ISSUE_ROUTE="$1"
    . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"
    eval "$2"; echo "${CONTRAST_ISSUE_ROUTE-unset} ${CONTRAST_PACKING_ROUTE-unset} ${CONTRAST_TEST_MODE-unset}" )
}
expect "(q) a fixture without slice under the defaults" "$(sw_after unset 'stack_env')" "unset unset unset"
expect "(q) a fixture written +slice under the defaults" "$(sw_after unset 'STACK_SLICE=1; stack_env')" "api table unset"
expect "(q) +slice with +test" "$(sw_after unset 'STACK_SLICE=1; STACK_TEST_MODE=1; stack_env')" "api table 1"
expect "(q) the next fixture without it" "$(sw_after unset 'STACK_SLICE=1; stack_env; STACK_SLICE=; stack_env')" "unset unset unset"
expect "(q) the next fixture without it, the run started with another issue route" \
  "$(sw_after product 'STACK_SLICE=1; stack_env; STACK_SLICE=; stack_env')" "product unset unset"
TQ="$WORK/timing-q"; rm -rf -- "${TQ:?}"; mkdir -p "$TQ"
tq() { ( . "$CHECKS/lib/common.sh"; EVIDENCE="$TQ"; . "$CHECKS/lib/timing.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/instance.sh"; instance_timings "$1" "$TQ/log" ) 2>/dev/null; }
tq $'  LogMessage:decision issue di-1: linked, watched 3 s\n  LogMessage:timing T-AC35 awaiting_decision 3.4\n  LogMessage:timing T-AC35 unknown_limit 2\nRESULT 1'
expect "(q) a test's timing of a limit the table names is written" "$(awk '{ print $1, $2 }' "$TQ/T-AC35/seconds" 2>/dev/null | paste -sd,)" "awaiting_decision 3.4"
grep -q 'a timing T-AC35 unknown_limit that the id table does not name: not recorded' "$TQ/log" && ok "(q) one it does not name is noted and not written" || bad "(q) a timing the table does not name was not noted"
ti() {  # RESULT: run_instance on a stand-in instance whose test logs a T-AC35 timing and ends with RESULT (1 passed)
  ( . "$CHECKS/lib/common.sh"; EVIDENCE="$TQ/ev-$1"; . "$CHECKS/lib/timing.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/instance.sh"
    TI_RESULT=$1; instance_load() { :; }; instance_reference() { :; }
    iris_run() { cat >/dev/null; printf '\n  LogMessage:timing T-AC35 awaiting_decision 4\nRESULT %s\n' "$TI_RESULT"; }
    run_instance Contrast.Test.Loop:TestAnalysis "$TQ/ti.log"; echo "exit $? $(awk '{ print $1, $2 }' "$TQ/ev-$1/T-AC35/seconds" 2>/dev/null)" ) 2>/dev/null
}
expect "(q) a passed test's timing is recorded" "$(ti 1)" "exit 0 awaiting_decision 4"
expect "(q) a failed test's timing is not" "$(ti 0)" "exit 1 "
# Every timing a test logs names a limit of the table, as instance_timings reads it: T-AC35's is TestAnalysis's, T-AC80's
# the receipt test's.
tw=$(grep -rhoE 'LogMessage\("timing T-AC[0-9]+ [a-z_]+ ' "$TREE/tests/instance/cls" | sed 's/.*"timing //; s/ $//' | sort -u)
expect "(q) the timings the instance tests log" "$(printf '%s\n' "$tw" | paste -sd, -)" "T-AC35 awaiting_decision,T-AC80 receipt_lock"
expect "(q) each is a limit the table names" "$(printf '%s\n' "$tw" | while read -r i n; do awk -F'\t' -v i="$i" -v n="$n" '$1 == "limit" && $2 == i && $3 == n { f = 1 } END { print (f ? "named" : i " " n " not named") }' "$TB"; done | paste -sd, -)" "named,named"
expect "(q) AC-22's route row, on a fresh F1" "$(rows_of AC-22 | tr ';' '\n' | sed 's/^ //' | grep ' route ')" "test AC-22 F1+fresh route tests/route/thin-slice.spec.ts ready"
expect "(q) AC-22's keep row names the screenshot thin-slice.spec.ts saves" "$(rows_of AC-22 | tr ';' '\n' | sed 's/^ //' | grep ' keep ' | awk '{ print $NF }')" "a-22-release.png"

# (r) The log line of a call a route test made.
RL="$WORK/route-r"; rm -rf -- "${RL:?}"; mkdir -p "$RL/out"
rl() {  # LINES: route_log_lines on $RL/out with a stand-in instance that answers LINES and keeps the script it was given
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/route.sh"
    iris_run() { cat >>"$RL/script"; printf '%s' "$RL_LINES"; }; RL_LINES=$1 route_log_lines "$RL/out" "$RL/log" ) 2>/dev/null
}
printf 'c-0123456789abcdef01234567\n' >"$RL/out/x-1-decide-correlation-id.txt"
rl $'noise\nLOGLINE 2026-12-08 10:00:01 {"cid":"c-0123456789abcdef01234567","event":"product_call"}\nLOGLINE 2026-12-08 10:00:02 {"cid":"c-0123456789abcdef01234567","event":"workflow_call"}\n'
expect "(r) the lines with the id are kept beside it" "$(cut -c1-30 "$RL/out/x-1-decide-log-line.txt" 2>/dev/null | paste -sd, -)" "2026-12-08 10:00:01 {\"cid\":\"c-,2026-12-08 10:00:02 {\"cid\":\"c-"
grep -q '"""cid"":""c-0123456789abcdef01234567"""' "$RL/script" && ok "(r) the query names the id as the line writes it" || bad "(r) the query does not name the id"
grep -q 'x-1-decide-log-line.txt: 2 log lines with c-0123456789abcdef01234567' "$RL/log" && ok "(r) the row's log says what was kept" || bad "(r) the row's log does not say what was kept"
rm -f -- "$RL/out/x-1-decide-log-line.txt" "$RL/script"
printf 'c-0123456789abcdef01234567") halt\n' >"$RL/out/x-1-decide-correlation-id.txt"
rl $'LOGLINE x\n'
expect "(r) a value that is not a correlation id is not looked up" "$([ -e "$RL/script" ] || [ -e "$RL/out/x-1-decide-log-line.txt" ]; echo $?)" 1
grep -q 'x-1-decide-correlation-id.txt: not a correlation id, not looked up' "$RL/log" && ok "(r) and the log says so" || bad "(r) the log does not say it was not looked up"
printf 'c-0123456789abcdef01234567\n' >"$RL/out/x-1-decide-correlation-id.txt"
rl $'\nLOGERROR -30\n'
expect "(r) an id no line carries leaves no file" "$([ -e "$RL/out/x-1-decide-log-line.txt" ]; echo $?)" 1
grep -q 'no log line carries the correlation id c-0123456789abcdef01234567' "$RL/log" && ok "(r) and the log says so" || bad "(r) the log does not say no line was found"
# A whole route row, with a stand-in docker whose spec saves a correlation id and ends with RR_EXIT, and a stand-in instance.
mkdir -p "$RL/bin" "$RL/ev"
printf '#!/usr/bin/env bash\nfor v in "$@"; do case $v in *:/out) printf "c-0123456789abcdef01234567\\n" >"${v%%:/out}/x-2-decide-correlation-id.txt" ;; esac; done\nexit "${RR_EXIT:-0}"\n' >"$RL/bin/docker"
chmod +x "$RL/bin/docker"
rr() {  # RR_EXIT LINES: run_route's exit, then whether the log-line file was written
  rm -rf -- "${RL:?}/ev"; mkdir -p "$RL/ev"
  ( export PATH="$RL/bin:$PATH" RR_EXIT=$1; . "$CHECKS/lib/common.sh"; ROOT=$TREE; STACK_PORT=1; . "$CHECKS/lib/route.sh"
    iris_run() { cat >/dev/null; printf '%s' "$RL_LINES"; }; RL_LINES=$2 run_route tests/route/decision.spec.ts "$RL/ev/1-x.log" F1
    echo "exit $? $(ls "$RL/ev/route/1-x/" 2>/dev/null | grep -c 'log-line')" ) 2>/dev/null
}
expect "(r) a failing route row keeps its failure, and the log line is still kept" "$(rr 1 $'LOGLINE 2026-12-08 10:00:01 {"cid":"c-0123456789abcdef01234567"}\n')" "exit 1 1"
expect "(r) a passing route row stays passing when no log line carries the id" "$(rr 0 $'\n')" "exit 0 0"
expect "(r) AC-33's keep row names the log-line file" "$(rows_of AC-33 | tr ';' '\n' | sed 's/^ //' | grep ' keep log ' | awk '{ print $NF }')" "a-33-decide-log-line.txt"
grep -q "a-33-decide-correlation-id.txt" "$TREE/tests/route/decision.spec.ts" && ok "(r) decision.spec.ts saves the id it is made from" || bad "(r) decision.spec.ts does not save a-33-decide-correlation-id.txt"

# (s) The board's stock-lots test under AC-43, the line of the lots that expire.
expect "(s) AC-43's instance rows, the stock-lots test after the dashboard's" \
  "$(rows_of AC-43 | tr ';' '\n' | awk '$4 == "instance" && $5 !~ /\.Test\.Dashboard:/ { print $3, $5, $6 }' | paste -sd, -)" \
  "F1 Contrast.Test.Tasks:TestDashboard ready,F1 Contrast.Test.Tasks:TestStartBuiltCubes ready,F1 Contrast.Test.Tasks:TestStartPostedKpis ready,F1 Contrast.Test.Tasks:TestStartForcedCheck ready,F1 Contrast.Test.Tasks:TestSecondStartPostsNothing ready,F1 Contrast.Test.Board:TestStockLots ready,F1 Contrast.Test.Board:TestStockLotsStoredBefore ready,F2 Contrast.Test.Tasks:TestDashboard released"
drop_method "$T5C/Board.cls" TestStockLots
s5() { rm -rf -- "${WORK:?}/evidence-t5s"; EVIDENCE="$WORK/evidence-t5s" "$T5/scripts/checks/run.sh" AC-43 >/dev/null 2>&1; grep '^not built:' "$WORK/evidence-t5s/AC-43/report.txt" 2>/dev/null; }
s5 | grep -q 'Contrast.Test.Board:TestStockLots (no method TestStockLots in ' \
  && ok "(s) run.sh AC-43 while TestStockLots is absent names it among what is not built" || bad "(s) run.sh AC-43 does not name the absent TestStockLots"
sed -i '$d' "$T5C/Board.cls"; printf 'Method TestStockLots()\n{\n}\n\n}\n' >>"$T5C/Board.cls"
expect "(s) with a stand-in, TestStockLots's row is found" "$(st5 test_exists instance Contrast.Test.Board:TestStockLots >/dev/null; echo $?)" 0
s5 | grep -q 'TestStockLots' && bad "(s) run.sh AC-43 still names TestStockLots with the method in place" || ok "(s) and run.sh AC-43 no longer names it"

# (t) ipm-pin.sh removes its plain container with the container's volumes, before the run and when the check ends.
SB="$WORK/stub-docker"; rm -rf -- "${SB:?}"; mkdir -p "$SB/bin"
printf '#!/usr/bin/env bash\necho "$*" >>"$STUB_DOCKER_LOG"\ncase $1 in info) exit 0 ;; run) exit 1 ;; esac\nexit 0\n' >"$SB/bin/docker"
chmod +x "$SB/bin/docker"
PATH="$SB/bin:$PATH" STUB_DOCKER_LOG="$SB/log" CONTRAST_CHECKS_PREFIX=stub bash "$SK/ipm-pin.sh" >"$SB/out" 2>&1
expect "(t) ipm-pin.sh's removals of its container, with a docker run that fails" \
  "$(grep '^rm ' "$SB/log" 2>/dev/null | paste -sd, -)" "rm -f -v stub-plain,rm -f -v stub-plain"

# (u) The test classes that run on an instance of their own: each one's rows, where they run, and every method of the class in one row.
own_fx() { awk -F'\t' -v u="$1" -v c="Contrast.Test.$2:" '$1 == "test" && $2 == u && index($5, c) == 1 { print $3 }' "$TB" | uniq | paste -sd' ' -; }
own_m() { awk -F'\t' -v u="$1" -v c="Contrast.Test.$2:" '$1 == "test" && $2 == u && index($5, c) == 1 { sub(c, "", $5); print $5 }' "$TB" | paste -sd' ' -; }
methods_of() { grep -o '^Method Test[A-Za-z0-9]*' "$TREE/tests/instance/cls/Contrast/Test/$1.cls" | sed 's/^Method //'; }
expect "(u) AC-24: the packing process's creation, on an F1 in test mode of their own after the release's rows" "$(own_fx AC-24 Packing): $(own_m AC-24 Packing)" \
  "F1+test+class: TestSendWhileWorkerDisabled TestCreateOpensOneTask TestSecondPassSendsNothing TestRetryFindsSessionByKey TestCreatedWaitsForTask TestCreatePassStoresTaskId TestOperationView TestReleaseCarriesProductTask TestListAddress TestTaskTextEndsWithCid TestOpenWaitsForTaskId TestRecordedGivesIdToOpenedTask"
expect "(u) AC-29: the packing hand-offs' failures" "$(own_fx AC-29 Packing): $(own_m AC-29 Packing)" "F1+test+class: TestCreateFailsWhileQueueDisabled TestStartAnswersFailedWhenTaskLost TestCreateFailedWhileQueued TestSendEndsWaitingOperation TestUnrecordedTaskOpened TestSendOpensUnrecordedTask TestGivenUpCallIsNotRefusal"
FAILPOINTS="TestPackingFailurePoint TestHumidityFailurePoints TestTakeBack TestRetryNewWindow TestResumeAtStart"
expect "(u) AC-29: the worker's failure points, take-back, retry window and resume, then its other methods but the late work, on an F1 of their own after the packing rows'" "$(own_fx AC-29 Worker): $(own_m AC-29 Worker)" \
  "F1+test+class: $FAILPOINTS $(methods_of Worker | grep -vxF -f <(printf '%s\n' $FAILPOINTS TestLateWork) | paste -sd' ' -)"
expect "(u) AC-49: the worker's late work, on an F1 of its own after the late callback's row" "$(own_fx AC-49 Worker): $(own_m AC-49 Worker)" "F1+test+class: TestLateWork"
expect "(u) AC-30: the packing task's start and cancel, on an F1 of their own after F2's row" "$(own_fx AC-30 Packing): $(own_m AC-30 Packing)" \
  "F1+test+class: TestStartOnce TestCancelWithdrawsOpenTask TestCancelWaitsForCreationInFlight TestStartRecordedWhenCallbackGaveUp TestStartDeadline TestStartHeldPastDeadline TestStartDeadlineInPass TestLateStartAnsweredInProduct TestGivenUpCallStillStarts"
RLINES="TestLinesOfTwoKinds TestLinesOfOneKind TestLinesPutTogether TestLinesTakeOffShipped"
expect "(u) AC-30: the release routes' refusals, repeats, sends and tags, on an F1 in test mode of their own after the packing rows'" "$(own_fx AC-30 ReleaseRoutes): $(own_m AC-30 ReleaseRoutes)" \
  "F1+test+class: $(methods_of ReleaseRoutes | grep -vxF -f <(tr ' ' '\n' <<<"$RLINES") | paste -sd' ' -)"
expect "(u) AC-31: the basket lines of the release routes' answers, on an F1 in test mode of their own after the packing list's rows" "$(own_fx AC-31 ReleaseRoutes): $(own_m AC-31 ReleaseRoutes)" \
  "F1+test+class: $RLINES"
expect "(u) AC-34: the forced issue checks, on an F1 of their own after the KPI route's row" "$(own_fx AC-34 Kpi): $(own_m AC-34 Kpi)" "F1+class: TestForceCounts TestForceRealCube TestMessage"
expect "(u) AC-36: the analysis at the planner's choice, on the issue API's route in test mode, the read on an instance of its own" \
  "$(own_fx AC-36 Analysis): $(own_m AC-36 Analysis)" "F1+test+slice+fresh F1+test+slice+class F1+test+slice+fresh: TestWorklistChoiceFails TestStatusCallFails TestDecisionSettledByRead"
expect "(u) AC-37: the decision's cancel, on the issue API's route in test mode" "$(own_fx AC-37 DecisionTaskCancel): $(own_m AC-37 DecisionTaskCancel)" \
  "F1+test+slice+class: $(methods_of DecisionTaskCancel | paste -sd' ' -)"
expect "(u) AC-40: the KPI definitions and the on-time KPIs, on an F1 of their own after the supplier task's row" "$(own_fx AC-40 Kpi): $(own_m AC-40 Kpi)" "F1+class: TestOnTime TestFiles TestSame TestExpected TestSumMeasure TestIssueKpiNames"
expect "(u) AC-56.2: the KPI removal and what it came to, on an F1 of their own after the uninstall's row" "$(own_fx AC-56.2 Kpi): $(own_m AC-56.2 Kpi)" "F1+class: TestRemove TestOutcome"
expect "(u) AC-42: the weather service, on an F1 in test mode of its own, never the humidity task's" "$(own_fx AC-42 Weather): $(own_m AC-42 Weather)" "F1+test+class: $(methods_of Weather | paste -sd' ' -)"
expect "(u) AC-44.1: the rules' proposal lines, on an F1 of their own, never the rules mode row's" "$(own_fx AC-44.1 Proposal): $(own_m AC-44.1 Proposal)" "F1+class: $(methods_of Proposal | grep -vx TestProposeModel | paste -sd' ' -)"
# The tests each under the check it proves: the model's proposal under the live proposal, the refusals with no request,
# the one provider address and an unpriced model under Rules mode, the stand-in's cases under the fallbacks, the replay
# across a reset under the reset, the refused requests under the replay, the unlock under the lock.
expect "(u) AC-45: the proposal from the model, on the proposal lines' F1 of its own after the AI rows" "$(own_fx AC-45 Proposal): $(own_m AC-45 Proposal)" "F1+class: TestProposeModel"
expect "(u) AC-44.1: Rules mode, then the model's entry, its one address and an unpriced model on an F1 in test mode of their own" "$(own_fx AC-44.1 AI): $(own_m AC-44.1 AI)" \
  "F1 F1+test+class: TestRulesMode TestAdapterEntry TestOnlyAdapterAddress TestNotPriced"
expect "(u) AC-44.2: Rules mode on a start with a key and a model and no provider" "$(own_fx AC-44.2 AI): $(own_m AC-44.2 AI)" "F1-key: TestRulesMode"
expect "(u) AC-44.3: Rules mode on a start switched to rules" "$(own_fx AC-44.3 AI): $(own_m AC-44.3 AI)" "F9-rules: TestRulesMode"
expect "(u) AC-45: the live proposal, then what the model may answer" "$(own_fx AC-45 AI): $(own_m AC-45 AI)" "F9 F1+test+class: TestLiveProposal TestPrompt TestCheck TestLinesEqualRendered TestAnthropicRequest"
expect "(u) AC-46: the fallbacks, then the refusals and the stand-in's cases, but for the two that need a TLS stand-in server" "$(own_fx AC-46 AI): $(own_m AC-46 AI)" \
  "F9 F9-budget0 F1+test+class: TestFallbacks TestFallbacks TestStubRefused TestStubCases TestBudget TestAskNotSent TestAnthropicAnswer TestAnthropicReserve TestAnthropicReplies TestModeBothModes TestFirstProviderBound TestSettleBothCounts TestReservedPairAndReason TestAskOnce TestTypedText TestStubWait"
expect "(u) AC-48: the reset, the replay across it with the reset's own tests, then the replay on a fresh F1" "$(own_fx AC-48 Workspace): $(own_m AC-48 Workspace)" \
  "F1+test+class F1+fresh: TestReset TestReplayCarriedGeneration TestResetCleanupEnds TestUndoProductSide TestResetTwiceUndoes TestResetClosedLocally TestResetThriceUndoes TestResetDuringUndo TestResetRunningCancelFails TestResetReplay"
expect "(u) AC-26: the refused requests, never stored and worked out again, after the repeat's row" "$(own_fx AC-26 Workspace): $(own_m AC-26 Workspace)" "F1+test+class: TestRefusalNotStored TestRefusalsCheckedAgain"
expect "(u) AC-67: the lock, then the unlock that keeps the outer level's mark" "$(own_fx AC-67 Workspace): $(own_m AC-67 Workspace)" "F1+test F1+test+class: TestLock TestUnlockKeepsOuter"
expect "(u) AC-16 keeps none of the four moved workspace tests" \
  "$(own_m AC-16.1 Workspace | tr ' ' '\n' | grep -xE 'TestRefusalNotStored|TestReplayCarriedGeneration|TestRefusalsCheckedAgain|TestUnlockKeepsOuter' | paste -sd' ' -)" ""
expect "(u) AC-68: the packing sender's registration, on AC-68's F7" "$(rows_of AC-68 | tr ';' '\n' | sed 's/^ //' | grep 'TestPackingSender')" \
  "test AC-68 F7 instance Contrast.Test.Setup:TestPackingSender stopped"
for c in Packing ReleaseRoutes DecisionTaskCancel Kpi Weather Proposal Analysis; do
  unrowed=$(for m in $(methods_of "$c"); do grep -qP "^test\t[^\t]+\t[^\t]+\tinstance\tContrast\.Test\.$c:$m\t" "$TB" || printf '%s ' "$m"; done)
  expect "(u) every method of Contrast.Test.$c has a row" "${unrowed:-none}" none
done
expect "(u) every row of these classes is written +class, or +fresh where a method needs an instance to itself" \
  "$(awk -F'\t' -v own="$OWN_CLASSES" '$1 == "test" && $5 ~ own && $3 !~ /\+(class|fresh)(\+|$)/ { print $2 " " $5 }' "$TB" | paste -sd' ' -)" ""
expect "(u) no method has two rows" "$(awk -F'\t' -v own="$OWN_CLASSES" '$1 == "test" && $5 ~ own { print $5 }' "$TB" | sort | uniq -d | paste -sd' ' -)" ""
nm=0; for n in $(awk -F'\t' -v own="$OWN_CLASSES" '$1 == "test" && $4 == "instance" && $5 ~ own { print $5 }' "$TB"); do
  st5 test_exists instance "$n" >/dev/null || nm=$((nm + 1)); done
expect "(u) every method these rows name is in tests/instance/cls" "$nm" 0
drop_method "$T5C/Packing.cls" TestCreateOpensOneTask; drop_method "$T5C/Weather.cls" TestOff
u5() { rm -rf -- "${WORK:?}/evidence-t5u"; EVIDENCE="$WORK/evidence-t5u" "$T5/scripts/checks/run.sh" "$1" >/dev/null 2>&1; grep '^not built:' "$WORK/evidence-t5u/$1/report.txt" 2>/dev/null; }
u5 AC-24 | grep -q 'Contrast.Test.Packing:TestCreateOpensOneTask (no method TestCreateOpensOneTask in ' \
  && ok "(u) with a packing method absent, run.sh AC-24 names it among what is not built" || bad "(u) run.sh AC-24 does not name the absent packing method"
u5 AC-42 | grep -q 'Contrast.Test.Weather:TestOff (no method TestOff in ' \
  && ok "(u) with a weather method absent, run.sh AC-42 names it among what is not built" || bad "(u) run.sh AC-42 does not name the absent weather method"

# (v) The install fixtures of the plain image, with every step of plain_start recorded and a stand-in instance.
PV="$WORK/pv"
PV_DONE='instance done
ipm done
code done
data done
workspace done
product_loop done'
pv() {  # CODE LISTED WAITED [ROWS] [SAID]: plain_start CODE, the package manager answering LISTED, the waiting command
        # WAITED (1 returns), the stage rows ROWS (data failed) and the install printing SAID as well; the line directly
        # above the package manager's Activate SUCCESS is PV_LAST (the install's own last line by default)
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    STACK_TIMEOUT=77 PV_LISTED=$2 PV_WAITED=$3 PV_ROWS=${4-data failed} PV_SAID=${5:-}
    for f in plain_new plain_up plain_users plain_gateway plain_ipm plain_module plain_module_data plain_data plain_nothing_ours plain_sums; do eval "$f() { echo $f >>\"\$PV\"; }"; done
    plain_counts() { echo "plain_counts $2" >>"$PV"; }
    plain_ready_to_use() { :; }
    plain_stage_rows() { printf '%s\n' "$PV_ROWS"; }
    plain_session() {
      local in; in=$(cat)
      printf '%s\n' "$in" | sed -n 's/^ *\(zpm "[^"]*"\).*/\1/p; s/^ *set sc=\(##class(Contrast.Setup).Wait([0-9]*)\).*/\1/p' >>"$PV"
      case $in in
        *PLAIN-INSTALL*) printf '%s\r\n\r\n[SC|contrast]\tActivate SUCCESS\r\n%s\r\nPLAIN-INSTALL %s\r\n' "${PV_LAST-contrast installed; its last three stages run now}" "$PV_SAID" "$PV_LISTED" ;;
        *PLAIN-WAITED*) [ "$PV_WAITED" = 1 ] && printf 'contrast stage data failed 1s refused\r\nPLAIN-WAITED 0\r\n' ;;
      esac; }
    : >"$PV"; : >"$WORK/pv.log"; plain_start "$1" "$WORK/pv.log"; echo "exit $?" >>"$PV"; paste -sd, "$PV" ) 2>/dev/null
}
PV_BASE="plain_new,plain_up,plain_users,plain_gateway,plain_ipm"
PV_REPO='zpm "repo -n contrastfs -fs -path /home/irisowner/contrast/ -depth 1"'
expect "(v) plain-install: the empty instance, a filesystem repository on the module's folder, the README's install with the load on, the waiting command" \
  "$(pv plain-install listed 1 "$PV_DONE")" \
  "$PV_BASE,plain_module,plain_counts empty,plain_nothing_ours,$PV_REPO,zpm \"install contrast -Dload=1\",##class(Contrast.Setup).Wait(77),exit 0"
grep -q "then the README's zpm \"install contrast -Dload=1\" in SC, from that filesystem repository (not published yet)" "$WORK/pv.log" \
  && ok "(v) and its log says the README's line ran from the filesystem repository" || bad "(v) the install's log does not say where the README's line ran from"
grep -q '^stage rows after the install: instance done;ipm done;code done;data done;workspace done;product_loop done$' "$WORK/pv.log" \
  && ok "(v) the stage rows are read after the waiting command" || bad "(v) the stage rows are not read after it"
grep -q "^the install's own last line stands directly above the package manager's Activate SUCCESS$" "$WORK/pv.log" \
  && ok "(v) and its log says the install's own last line stands above the package manager's success" || bad "(v) the log does not say the install's own last line was read"
expect "(v) plain-install: the package manager's Activate SUCCESS with no line of ours above it fails it, before any waiting" \
  "$(PV_LAST= pv plain-install listed 1 "$PV_DONE" | awk -F, '{ print $(NF-1) "," $NF }')" 'zpm "install contrast -Dload=1",exit 1'
grep -q "^the package manager's Activate SUCCESS ends the install with no line of ours directly above it$" "$WORK/pv.log" \
  && ok "(v) and its log says so" || bad "(v) the log does not say the package manager's success stood alone"
expect "(v) F8-load0: the package manager's own line directly above its Activate SUCCESS fails it too" \
  "$(PV_LAST=$'[SC|contrast]\tConfigure SUCCESS' pv F8-load0 listed 1 | awk -F, '{ print $NF }')" "exit 1"
expect "(v) plain-install: an error the install prints fails it, before any waiting" \
  "$(pv plain-install listed 1 "$PV_DONE" $'\e[31mERROR!\e[0m Could not find satisfactory version of contrast' | awk -F, '{ print $(NF-1) "," $NF }')" \
  'zpm "install contrast -Dload=1",exit 1'
grep -q '^the install printed an error: ERROR! Could not find satisfactory version of contrast$' "$WORK/pv.log" && ok "(v) and its log names the error" || bad "(v) the log does not name the install's error"
expect "(v) plain-install: a phase that fails fails it" "$(pv plain-install listed 1 "$PV_DONE" $'[SC|contrast]\tCompile FAILURE' | awk -F, '{ print $NF }')" "exit 1"
expect "(v) plain-install: a stage row that is not done fails it, after the waiting command" "$(pv plain-install listed 1 'instance done
data failed' | awk -F, '{ print $(NF-1) "," $NF }')" '##class(Contrast.Setup).Wait(77),exit 1'
grep -q '^a stage is not done after the install: data failed$' "$WORK/pv.log" && ok "(v) and its log names the stage" || bad "(v) the log does not name the stage that is not done"
expect "(v) plain-install: no stage rows at all fails it" "$(pv plain-install listed 1 '' | awk -F, '{ print $NF }')" "exit 1"
grep -q '^a stage is not done after the install: no stage rows$' "$WORK/pv.log" && ok "(v) and its log says no stage row was read" || bad "(v) the log does not say no stage row was read"
expect "(v) F8-install: F8, the module's folder, the same install; a stage that refuses is no failure of the fixture" "$(pv F8-install listed 1)" \
  "$PV_BASE,plain_data,plain_counts loaded,plain_nothing_ours,plain_module,$PV_REPO,zpm \"install contrast -Dload=1\",##class(Contrast.Setup).Wait(77),exit 0"
expect "(v) F8-install: an error line in the install's output is the refusal's to judge, not the fixture's" \
  "$(pv F8-install listed 1 'data failed' 'ERROR: tables already hold data' | awk -F, '{ print $NF }')" "exit 0"
expect "(v) F8-load0: the same with no load parameter, the product tables' checksums kept first" "$(pv F8-load0 listed 1)" \
  "$PV_BASE,plain_data,plain_counts loaded,plain_nothing_ours,plain_sums,plain_module,plain_module_data,$PV_REPO,zpm \"install contrast\",##class(Contrast.Setup).Wait(77),exit 0"
expect "(v) an install the package manager does not list fails it, before any waiting" "$(pv F8-load0 'not listed' 1)" \
  "$PV_BASE,plain_data,plain_counts loaded,plain_nothing_ours,plain_sums,plain_module,plain_module_data,$PV_REPO,zpm \"install contrast\",exit 1"
expect "(v) a waiting command that does not return fails it" "$(pv plain-install listed 0 "$PV_DONE" | awk -F, '{ print $NF }')" "exit 1"
for c in plain-install F8-install F8-load0; do
  expect "(v) $c is a fixture the harness makes, waiting as a plain fixture" "$( ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; fixture_known "$c" && plain_known "$c" ) 2>/dev/null; echo $?)" 0
done

# (w) Every test method of every class the table names has a row.
unrowed_in() {  # TREE: Class:Method of each Method Test* with no row, in every class an instance or step row names
  local tree=$1 tb="$1/scripts/checks/ids.tsv" c f m
  for c in $(awk -F'\t' '$1 == "test" && ($4 == "instance" || $4 == "step") { split($5, a, ":"); print a[1] }' "$tb" | sort -u); do
    f="$tree/tests/instance/cls/$(printf '%s' "$c" | tr . /).cls"
    [ -f "$f" ] || f="$tree/src/$(printf '%s' "$c" | tr . /).cls"
    [ -f "$f" ] || continue
    for m in $(grep -o '^Method Test[A-Za-z0-9]*(' "$f" | sed 's/^Method //; s/($//'); do
      [ "$c:$m" = Contrast.Test.Integrity:TestReferences ] && continue  # the integrity test a dated run runs on each fixture
      grep -qF "# method with no row: $c:$m: " "$tb" && continue  # a helper, or a test whose row names its new class
      awk -F'\t' -v n="$c:$m" '$1 == "test" && ($4 == "instance" || $4 == "step") && $5 == n { f = 1 } END { exit !f }' "$tb" \
        || printf '%s:%s\n' "$c" "$m"
    done
  done
}
nclass=$(awk -F'\t' '$1 == "test" && ($4 == "instance" || $4 == "step") { split($5, a, ":"); print a[1] }' "$TB" | sort -u |
  while read -r c; do [ -f "$TREE/tests/instance/cls/$(printf '%s' "$c" | tr . /).cls" ] && echo "$c"; done | wc -l | tr -d ' ')
[ "$nclass" -gt 20 ] && ok "(w) $nclass test classes the table names are read" || bad "(w) only $nclass test classes read"
expect "(w) every test method of every class the table names has a row" "$(unrowed_in "$TREE" | paste -sd' ' -)" ""
TW="$WORK/treew"
mkdir -p "$TW/scripts/checks" "$TW/tests/instance/cls/Contrast"
cp "$TB" "$TW/scripts/checks/ids.tsv"
cp -r "$TREE/tests/instance/cls/Contrast/Test" "$TW/tests/instance/cls/Contrast/Test"
awk '{ print } $0 == "{" && !done && prev ~ /^Class / { print ""; print "Method TestPlantedWithoutRow()"; print "{"; print "}"; done = 1 } { prev = $0 }' \
  "$TREE/tests/instance/cls/Contrast/Test/Board.cls" >"$TW/tests/instance/cls/Contrast/Test/Board.cls"
expect "(w) a method planted in Contrast.Test.Board is named as one without a row" "$(unrowed_in "$TW" | paste -sd' ' -)" \
  "Contrast.Test.Board:TestPlantedWithoutRow"
drop_method "$TW/tests/instance/cls/Contrast/Test/Board.cls" TestPlantedWithoutRow
expect "(w) once it is taken out again, none is" "$(unrowed_in "$TW" | paste -sd' ' -)" ""
listed_norow() { sed -n 's/^# method with no row: \([A-Za-z.]*:[A-Za-z0-9]*\): .*/\1/p' "$1/scripts/checks/ids.tsv"; }
stale_norow() {  # TREE: each method listed with no row that its class file (tests/instance/cls, or src) no longer holds
  local n c m f
  listed_norow "$1" | while read -r n; do
    c=${n%%:*} m=${n#*:}
    f="$1/tests/instance/cls/$(printf '%s' "$c" | tr . /).cls"
    [ -f "$f" ] || f="$1/src/$(printf '%s' "$c" | tr . /).cls"
    grep -Eq "^(Class)?Method $m\(" "$f" 2>/dev/null || printf '%s\n' "$n"
  done
}
expect "(w) the methods listed with no row: the two that need a TLS stand-in server that no fixture makes yet" "$(listed_norow "$TREE" | paste -sd' ' -)" \
  "Contrast.Test.AI:TestTlsRefused Contrast.Test.AI:TestStandInFailures"
expect "(w) each says why in the header's form" "$(grep -c '^# method with no row: Contrast\.Test\.AI:Test[A-Za-z]*: needs a TLS stand-in server that no fixture makes yet$' "$TB")" 2
expect "(w) every method listed with no row is still held by its class" "$(stale_norow "$TREE" | paste -sd' ' -)" ""
expect "(w) none of them has a row" "$(listed_norow "$TREE" | while read -r n; do
  awk -F'\t' -v n="$n" '$1 == "test" && $5 == n' "$TB"; done | wc -l | tr -d ' ')" 0
# A helper named like a test, planted in a copy of Contrast.Test.Board and listed in a copy of the table, asks no row;
# with its line taken out it is named, and with the method taken out instead its line is named, so the line must go.
cp "$TREE/tests/instance/cls/Contrast/Test/Board.cls" "$TW/tests/instance/cls/Contrast/Test/Board.cls"
awk '{ print } $0 == "{" && !done && prev ~ /^Class / { print ""; print "Method TestPlantedHelper()"; print "{"; print "}"; done = 1 } { prev = $0 }' \
  "$TREE/tests/instance/cls/Contrast/Test/Board.cls" >"$TW/tests/instance/cls/Contrast/Test/Board.cls"
sed -i '1a # method with no row: Contrast.Test.Board:TestPlantedHelper: a line planted in a copy of the table' "$TW/scripts/checks/ids.tsv"
expect "(w) a planted helper listed with no row asks none" "$(unrowed_in "$TW" | paste -sd' ' -)" ""
expect "(w) and its line names a method its class holds" "$(stale_norow "$TW" | paste -sd' ' -)" ""
drop_method "$TW/tests/instance/cls/Contrast/Test/Board.cls" TestPlantedHelper
expect "(w) a listed method taken out of its class in a copy of the tree is named, so its line must go" "$(stale_norow "$TW" | paste -sd' ' -)" \
  "Contrast.Test.Board:TestPlantedHelper"
awk '{ print } $0 == "{" && !done && prev ~ /^Class / { print ""; print "Method TestPlantedHelper()"; print "{"; print "}"; done = 1 } { prev = $0 }' \
  "$TREE/tests/instance/cls/Contrast/Test/Board.cls" >"$TW/tests/instance/cls/Contrast/Test/Board.cls"
cp "$TB" "$TW/scripts/checks/ids.tsv"
expect "(w) with its line taken out of a copy of the table, the helper is named as a method without a row" "$(unrowed_in "$TW" | paste -sd' ' -)" \
  "Contrast.Test.Board:TestPlantedHelper"
cp "$TREE/tests/instance/cls/Contrast/Test/Board.cls" "$TW/tests/instance/cls/Contrast/Test/Board.cls"
expect "(w) the plan refresh's test: the harness's own gate, on a fresh F1" "$(rows_of G-31)" \
  "test G-31 F1+fresh instance Contrast.Test.Workspace:TestRefreshPublished ready"
expect "(w) G-31 is a gate due on 10 Dec" "$(awk -F'\t' '$1 == "id" && $2 == "G-31" { print $3, $4 }' "$TB")" "gate 2026-12-10"
expect "(w) F1-nofigure, F7-badload, F7-monday and F0-bare are fixtures the harness makes" "$(known F1-nofigure) $(known F7-badload) $(known F7-monday) $(known F0-bare)" "yes yes yes yes"
# A test class with no row at all is not read above, so every class file of tests/instance/cls/Contrast/Test with a
# Method Test* is read too: one that no row names must be listed in the table's header, "# no row yet: CLASS: why",
# and a listed class that has a row is named as well, so the list says only what is true.
unrowed_classes() {  # TREE: each test class with no row that the table does not list, then each listed class with a row
  local tree=$1 tb="$1/scripts/checks/ids.tsv" f c listed
  listed=$(sed -n 's/^# no row yet: \([A-Za-z.]*\): .*/\1/p' "$tb")
  for f in "$tree"/tests/instance/cls/Contrast/Test/*.cls; do
    grep -q '^Method Test' "$f" || continue
    c=Contrast.Test.$(basename "$f" .cls)
    if awk -F'\t' -v c="$c:" '$1 == "test" && ($4 == "instance" || $4 == "step") && index($5, c) == 1 { f = 1 } END { exit !f }' "$tb"; then
      printf '%s\n' "$listed" | grep -qx "$c" && printf '%s (listed as having no row)\n' "$c"
    else
      printf '%s\n' "$listed" | grep -qx "$c" || printf '%s\n' "$c"
    fi
  done
}
nlisted=$(grep -c '^# no row yet: Contrast\.Test\.[A-Za-z]*: ' "$TB")
expect "(w) every test class with no row is listed with why, and no listed class has a row" "$(unrowed_classes "$TREE" | paste -sd' ' -)" ""
expect "(w) the one test class listed as having no row yet is the report's, until the list of acceptance checks has a line for it" \
  "$(sed -n 's/^# no row yet: \(Contrast\.Test\.[A-Za-z]*\): .*/\1/p' "$TB" | paste -sd' ' -) ($nlisted)" "Contrast.Test.Report (1)"
printf 'Class Contrast.Test.Planted Extends %%UnitTest.TestCase\n{\n\nMethod TestPlanted()\n{\n}\n\n}\n' >"$TW/tests/instance/cls/Contrast/Test/Planted.cls"
expect "(w) a planted test class that no row names and the table does not list is named" "$(unrowed_classes "$TW" | paste -sd' ' -)" "Contrast.Test.Planted"
rm -f -- "${TW:?}/tests/instance/cls/Contrast/Test/Planted.cls"
c=Contrast.Test.Client
sed -i "1a # no row yet: $c: a line planted in a copy of the table" "$TW/scripts/checks/ids.tsv"
expect "(w) a listed class given a row is named as listed" "$(unrowed_classes "$TW" | paste -sd' ' -)" "$c (listed as having no row)"
# The sixteen classes that had no row: each under the check it serves, on the fixture its class comment asks for, every
# method in file order after the id's own rows, and the column test under the harness's own gate G-32.
cls_rows() {  # CLASS: "ID FIXTURE WAIT" of each of its rows in order, runs of one kind folded, then its methods in row order
  awk -F'\t' -v c="Contrast.Test.$1:" '$1 == "test" && index($5, c) == 1 { k = $2 " " $3 " " $6; if (k != p) printf "%s%s", (n++ ? ", " : ""), k; p = k }' "$TB"
  printf ': %s\n' "$(awk -F'\t' -v c="Contrast.Test.$1:" '$1 == "test" && index($5, c) == 1 { sub(c, "", $5); print $5 }' "$TB" | paste -sd' ' -)"
}
in_file_order() { printf ': %s\n' "$(methods_of "$1" | paste -sd' ' -)"; }
for row in "Client:AC-52 F1+class ready" "Dashboard:AC-43 F1+class ready" "DecisionHandoffs:AC-33 F1+test+slice+class ready" \
  "HumidityHandoffs:AC-42 F1+test+class ready" "HumidityLoop:AC-70 F1+test+share ready" "WeatherRoutes:AC-70 F1+test+share ready" \
  "Inventory:AC-25.1 F1+test+class ready" "KpiLinking:AC-72.1 F1+test+class ready" "Log:AC-64 F1+share ready" \
  "Operations:AC-64 F1+share ready" "Retry:AC-29 F1+test+class ready" "Uninstall:AC-56.2 F1+class ready"; do
  expect "(w) Contrast.Test.${row%%:*}'s rows" "$(cls_rows "${row%%:*}")" "${row#*:}$(in_file_order "${row%%:*}")"
done
expect "(w) Contrast.Test.Health's rows: the two kind tests in test mode, the import report before the base workspace on F0-bare, the demo answer on a demo start" "$(cls_rows Health)" \
  "AC-54.1 F1+class ready, AC-54.1 F1+test+class ready, AC-54.1 F1+class ready, AC-54.1 F0-bare+class stage:data, AC-54.1 F1+class ready, AC-54.1 F1+fresh stopped, AC-54.1 F5+class ready$(in_file_order Health)"
expect "(w) Contrast.Test.ProductCalls's rows: the issue reaching the workflow on a fresh start on the issue API's route" "$(cls_rows ProductCalls)" \
  "AC-35 F1+class ready, AC-35 F1+slice+fresh ready, AC-35 F1+class ready$(in_file_order ProductCalls)"
expect "(w) Contrast.Test.StageWorkspace's rows: the creators on F0-bare, the rest on F1" "$(cls_rows StageWorkspace)" \
  "AC-54.2 F0-bare+class stage:data, AC-54.2 F1+class ready$(in_file_order StageWorkspace)"
expect "(w) the column test: the harness's own gate G-32, on F1" "$(rows_of G-32)" "test G-32 F1 instance Contrast.Test.Integrity:TestColumns ready"
expect "(w) G-32 is a gate due on 10 Dec" "$(awk -F'\t' '$1 == "id" && $2 == "G-32" { print $3, $4 }' "$TB")" "gate 2026-12-10"
# Every test of every route spec has a row that runs it, as route.sh selects it: a row naming the spec alone runs all
# its tests, a row naming a title those whose own title holds it. One that has none is listed in the table's header,
# "# route test with no row: SPEC "TITLE": why", and a listed test that has a row or is gone from its spec is named.
route_titles() {  # TREE: SPEC<TAB>TITLE of each test of each spec of tests/route
  local f
  for f in "$1"/tests/route/*.spec.ts; do
    [ -f "$f" ] || continue
    grep -oP "^test\((['\"])\K.*?(?=\1,)" "$f" | awk -v s="tests/route/$(basename "$f")" '{ print s "\t" $0 }'
  done
}
route_rowed() {  # TABLE SPEC TITLE: whether a route row runs that test
  awk -F'\t' -v s="$2" -v t="$3" '$1 == "test" && $4 == "route" {
      sp = $5; ti = ""; i = index($5, " \"")
      if (i) { sp = substr($5, 1, i - 1); ti = substr($5, i + 2); sub(/"$/, "", ti) }
      if (sp == s && (ti == "" || index(t, ti))) f = 1 } END { exit !f }' "$1"
}
listed_route() { sed -n 's/^# route test with no row: \(tests\/route\/[^ ]*\.spec\.ts "[^"]*"\): .*/\1/p' "$1/scripts/checks/ids.tsv"; }
unrowed_route() {  # TREE: SPEC "TITLE" of each route test no row runs and the header does not list
  local tb="$1/scripts/checks/ids.tsv" s t
  route_titles "$1" | while IFS=$'\t' read -r s t; do
    listed_route "$1" | grep -qxF "$s \"$t\"" && continue
    route_rowed "$tb" "$s" "$t" || printf '%s "%s"\n' "$s" "$t"
  done
}
stale_route() {  # TREE: each listed route test that has a row, or that its spec no longer holds
  local tb="$1/scripts/checks/ids.tsv" n s t
  listed_route "$1" | while read -r n; do
    s=${n%% *} t=${n#* \"} t=${t%\"}
    if ! route_titles "$1" | grep -qxF "$s"$'\t'"$t"; then printf '%s (not in its spec)\n' "$n"
    elif route_rowed "$tb" "$s" "$t"; then printf '%s (listed as having no row)\n' "$n"; fi
  done
}
nroute=$(route_titles "$TREE" | wc -l | tr -d ' ')
[ "$nroute" -gt 30 ] && ok "(w) $nroute tests of the route specs are read" || bad "(w) only $nroute tests of the route specs read"
expect "(w) every test of every route spec has a row that runs it, or is listed with why" "$(unrowed_route "$TREE" | paste -sd' ' -)" ""
expect "(w) the route test listed with no row: the humidity panel's" "$(listed_route "$TREE" | paste -sd' ' -)" 'tests/route/humidity.spec.ts "panel"'
expect "(w) every listed route test is in its spec and has no row" "$(stale_route "$TREE" | paste -sd' ' -)" ""
# The titles are read from test('...', at the start of a line; a test declared any other way (inside test.describe,
# indented, as test.only, test.skip or test.fixme with a title, or with a title in backticks) would escape the check
# above, so none may be, except in a spec that a row runs whole: there every test runs whatever its title, as the check
# above counts it. test.skip(condition, why) inside a test's body is a skip at run time and declares nothing.
NESTED_RE='^[[:space:]]+test\(|^[[:space:]]*test\.(only|skip|fixme)\([[:space:]]*["'\''`]|test\.describe(\.[a-z]+)?\(|^test\([[:space:]]*`'
whole_rowed() {  # TABLE SPEC: whether a route row names the spec alone, and so runs all its tests
  awk -F'\t' -v s="$2" '$1 == "test" && $4 == "route" && $5 == s { f = 1 } END { exit !f }' "$1"
}
nested_route() {  # TREE: each line of a route spec no row runs whole that declares a test where the titles are not read
  local f
  for f in "$1"/tests/route/*.spec.ts; do
    [ -f "$f" ] || continue
    whole_rowed "$1/scripts/checks/ids.tsv" "tests/route/$(basename "$f")" && continue
    grep -hE "$NESTED_RE" "$f"
  done
}
expect "(w) every test of the route specs is declared at the top level" "$(nested_route "$TREE" | paste -sd'|' -)" ""
TR="$WORK/treer"
mkdir -p "$TR/scripts/checks" "$TR/tests"
cp "$TB" "$TR/scripts/checks/ids.tsv"
cp -r "$TREE/tests/route" "$TR/tests/route"
printf "\ntest('planted title', async () => {});\n" >>"$TR/tests/route/layout.spec.ts"
expect "(w) a test planted in a spec that a row runs whole needs no row of its own" "$(unrowed_route "$TR" | paste -sd' ' -)" ""
cp "$TREE/tests/route/layout.spec.ts" "$TR/tests/route/layout.spec.ts"
printf "\ntest('planted title', async () => {});\n" >>"$TR/tests/route/tasks.spec.ts"
expect "(w) a test planted in a spec whose rows name titles is named" "$(unrowed_route "$TR" | paste -sd' ' -)" 'tests/route/tasks.spec.ts "planted title"'
printf 'test\tG-36\tF1\troute\ttests/route/tasks.spec.ts "planted"\tready\n' >>"$TR/scripts/checks/ids.tsv"
expect "(w) a row naming a title it holds clears it" "$(unrowed_route "$TR" | paste -sd' ' -)" ""
cp "$TREE/tests/route/tasks.spec.ts" "$TR/tests/route/tasks.spec.ts"; cp "$TB" "$TR/scripts/checks/ids.tsv"
printf "import { test } from '@playwright/test';\n\ntest(\"planted's own\", async () => {});\n" >"$TR/tests/route/planted.spec.ts"
expect "(w) a planted spec with no row is named" "$(unrowed_route "$TR" | paste -sd' ' -)" "tests/route/planted.spec.ts \"planted's own\""
rm -f -- "${TR:?}/tests/route/planted.spec.ts"
printf "\ntest.describe('planted group', () => {\n  test('planted inside', async () => {});\n});\ntest.skip('planted skipped', async () => {});\n" >>"$TR/tests/route/layout.spec.ts"
expect "(w) tests declared inside test.describe in a spec that a row runs whole need nothing more" "$(nested_route "$TR" | paste -sd'|' -)" ""
cp "$TREE/tests/route/layout.spec.ts" "$TR/tests/route/layout.spec.ts"
printf "\ntest.describe('planted group', () => {\n  test('planted inside', async () => {});\n});\ntest.skip('planted skipped', async () => {});\n" >>"$TR/tests/route/tasks.spec.ts"
expect "(w) tests declared inside test.describe or as test.skip with a title, in a spec whose rows name titles, are named" "$(nested_route "$TR" | paste -sd'|' -)" \
  "test.describe('planted group', () => {|  test('planted inside', async () => {});|test.skip('planted skipped', async () => {});"
cp "$TREE/tests/route/tasks.spec.ts" "$TR/tests/route/tasks.spec.ts"
printf 'test\tA-42\tF1\troute\ttests/route/humidity.spec.ts "panel"\tready\n' >>"$TR/scripts/checks/ids.tsv"
expect "(w) a listed route test given a row is named as listed" "$(stale_route "$TR" | paste -sd' ' -)" 'tests/route/humidity.spec.ts "panel" (listed as having no row)'
cp "$TB" "$TR/scripts/checks/ids.tsv"
sed -i "s/^test('panel', /test('the panel', /" "$TR/tests/route/humidity.spec.ts"
expect "(w) a listed route test gone from its spec is named" "$(stale_route "$TR" | paste -sd' ' -)" 'tests/route/humidity.spec.ts "panel" (not in its spec)'
expect "(w) G-36: the workflow view's list on F1, a decision on a fresh F1, the list on F2, its worker let go, packing, two visitors on F5" "$(rows_of G-36)" \
  'test G-36 F1 route tests/route/tasks.spec.ts "view" ready; test G-36 F1+fresh route tests/route/tasks.spec.ts "decide" ready; test G-36 F2 route tests/route/tasks.spec.ts "view" released; test G-36 F2 step Contrast.Checks.Steps:LetHandoffWorkerGo; test G-36 F2 route tests/route/tasks.spec.ts "packing" released; test G-36 F5 route tests/route/tasks.spec.ts "visitors" ready; test G-36 F1+fresh route tests/route/inspection.spec.ts "inspected" ready'
grep -q '^ClassMethod LetHandoffWorkerGo(hand As %DynamicObject) As %Status$' "$CHECKS/lib/steps/Contrast/Checks/Steps.cls" \
  && ok "(w) G-36's step is one of the harness's own steps" || bad "(w) G-36's step Contrast.Checks.Steps:LetHandoffWorkerGo is not in lib/steps"
expect "(w) G-37: the open picture, on F1" "$(rows_of G-37)" "test G-37 F1 route tests/route/situation.spec.ts ready"
expect "(w) G-38: the layout, on F1, and the page on a phone on F1, a fresh F1 and F2" "$(rows_of G-38)" 'test G-38 F1 route tests/route/layout.spec.ts ready; test G-38 F1 route tests/route/phone-fit.spec.ts "fresh" ready; test G-38 F1+fresh route tests/route/phone-fit.spec.ts "decided" ready; test G-38 F2 route tests/route/phone-fit.spec.ts "released" released'
expect "(w) G-36 to G-38 are gates due on 11 Dec" "$(awk -F'\t' '$1 == "id" && $2 ~ /^G-3[678]$/ { print $2, $3, $4 }' "$TB" | paste -sd, -)" \
  "G-36 gate 2026-12-11,G-37 gate 2026-12-11,G-38 gate 2026-12-11"
expect "(w) G-35, the README's table of claims, is checked by hand from the manifest, due on 19 Dec" \
  "$(awk -F'\t' '$1 == "id" && $2 == "G-35" { print $3, $4 }' "$TB"); $(rows_of G-35)" "gate 2026-12-19; test G-35 manifest manifest G-35"

# (x) F10 and F11.
expect "(x) F10 and F11 are fixtures the harness makes" "$(known F10) $(known F11)" "yes yes"
XL="$WORK/x.log"
fx() {  # ENV-ASSIGNMENTS... -- CODE: CODE after the libraries, with docker and curl recorded; then the log
  : >"$XL"
  recorded "$@"
}
XCURL='curl() { local o="" p="" a; for a; do [ "$p" = -o ] && o=$a; p=$a; done; printf "curl %s\n" "${@: -1}" >>"$CALLS"; printf "{\"state\":\"ok\",\"checks\":[]}" >"$o"; printf 200; }'
c=$(fx -- "$XCURL; fixture_start F11 '$XL' ready; echo \"rc \$?\" >>\"\$CALLS\"")
expect "(x) F11 with no address: no call, failing" "$c" "rc 1"
grep -q '^F11 needs the staging host.s address: CONTRAST_CHECKS_STAGING_URL is not set$' "$XL" && ok "(x) and its log says why" || bad "(x) F11's log does not say the address is unset"
c=$(fx CONTRAST_CHECKS_STAGING_URL=https://staging.example/contrast -- "$XCURL; fixture_start F11 '$XL' ready; echo \"rc \$?\" >>\"\$CALLS\"")
expect "(x) F11 with a path in its address: no call, failing" "$c" "rc 1"
c=$(fx CONTRAST_CHECKS_STAGING_URL=http://staging.example -- "$XCURL; fixture_start F11 '$XL' ready; echo \"rc \$?\" >>\"\$CALLS\"")
expect "(x) F11 with a plain http address: no call, failing" "$c" "rc 1"
grep -q '^CONTRAST_CHECKS_STAGING_URL must be https://<hostname> with no path, not http://staging.example$' "$XL" && ok "(x) and its log names the form the address must have" || bad "(x) F11's log does not name the form of the address"
c=$(fx CONTRAST_CHECKS_STAGING_URL=https://staging.example -- "$XCURL; fixture_start F11 '$XL' ready; echo \"rc \$?\" >>\"\$CALLS\"; fixture_stop '$XL'")
expect "(x) F11: readiness read at the address, nothing made or stopped" "$(printf '%s\n' "$c" | paste -sd, -)" "curl https://staging.example/contrast/api/v1/health/ready,rc 0"
# A run of an id with a row on F11, in the fixture tree with the stand-in docker: with the address unset the row is
# skipped before anything starts, saying why, and the id reads not built, never passing, while the row before it runs;
# with an address of the wrong form the row starts as before and fails, saying why.
printf 'id\tX-31\tregression\t2026-12-20\ntest\tX-31\tF0\troute\ttests/route/fake.spec.ts "first"\tready\ntest\tX-31\tF11\troute\ttests/route/fake.spec.ts "second"\tready\n' \
  >>"$T3/scripts/checks/ids.tsv"
XR="$WORK/evidence-t3n/X-31/report.txt"
: >"$WORK/order"
expect "(x) an id with a row on F11 and the address unset reads not built" "$(unset CONTRAST_CHECKS_STAGING_URL; r3n X-31)" "not built"
grep -qx "  skipped: F11 needs the staging host's address: CONTRAST_CHECKS_STAGING_URL is not set" "$XR" \
  && ok "(x) and the F11 row's report line says it was skipped and why" || bad "(x) the report does not say the F11 row was skipped and why"
expect "(x) and the id's Why, as STATUS.md shows it, says the row is not built and why" "$(cut -f4 "$WORK/evidence-t3n/X-31/status")" \
  "1 of 2 tests was not run, because the staging host's address (CONTRAST_CHECKS_STAGING_URL) is not set; see evidence/X-31/report.txt."
expect "(x) the row before it ran and passed" "$(sed -n '/^test 1: /{n;p;}' "$XR" | awk '{ print $1 }')" passing
expect "(x) only that row's container ran, and no fixture was made for the F11 row" \
  "$(paste -sd, "$WORK/order") $(ls "$WORK/evidence-t3n/X-31/" | grep -c '^fixture-.*\.log$')" "route 1"
: >"$WORK/order"
expect "(x) the address set but not https://<hostname>: the id reads failing" "$(CONTRAST_CHECKS_STAGING_URL=https://staging.example/contrast r3n X-31)" failing
grep -q '^  fixture F11: could not be made' "$XR" && ! grep -q 'skipped:' "$XR" \
  && ok "(x) the F11 row started and was not skipped" || bad "(x) the F11 row with an address set did not start, or was skipped"
grep -qx 'CONTRAST_CHECKS_STAGING_URL must be https://<hostname> with no path, not https://staging.example/contrast' "$WORK/evidence-t3n/X-31/fixture-F11.log" \
  && ok "(x) and its fixture's log names the form the address must have" || bad "(x) the fixture's log does not name the form of the address"
XDOCKER='docker() { printf "%s|%s|%s\n" "$*" "${CONTRAST_DEMO-}" "${CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR-}" >>"$CALLS"; case "$*" in *" exec -T reader "*) printf "{\"state\":\"ok\",\"checks\":[]}\n200" ;; esac; return 0; }'
c=$(fx CONTRAST_CHECKS_PREFIX=c50x CONTRAST_CHECKS_NO_BUILD=1 -- "$XDOCKER; fixture_start F10 '$XL' ready; echo \"rc \$?\" >>\"\$CALLS\"; fixture_stop '$XL'")
EDGEF="$CHECKS/lib/edge-compose.yml"
expect "(x) F10: the demo with one new visitor an hour per address, the edge's file laid over ours" \
  "$(printf '%s\n' "$c" | grep -c -- "-f $EDGEF up -d|1|1\$")" 1
expect "(x) F10: readiness read through the edge from the reader on the client network" \
  "$(printf '%s\n' "$c" | grep -c -- "-f $EDGEF exec -T reader curl -s -m 30 -w \\\\n%{http_code} http://edge/contrast/api/v1/health/ready|")" 1
expect "(x) F10 is made" "$(printf '%s\n' "$c" | grep -c '^rc 0$')" 1
expect "(x) F10's stop takes the edge down with the stack" "$(printf '%s\n' "$c" | grep -c -- "-f $EDGEF down -v --remove-orphans|")" 1
grep -q '^F10: demo mode: CONTRAST_DEMO=1; visitor limit lowered: CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR=1 ' "$XL" && ok "(x) F10's log says the limit was lowered" || bad "(x) F10's log does not say the limit was lowered"
mkdir -p "$WORK/route-x"
XROUTE='. "$CHECKS/lib/route.sh"; ROOT='"$TREE"'; STACK_PROJECT=c50x-1; STACK_PORT=18080'
# Docker as F10 has it: the gateway's container, and its address on the edge's network (none with XGW_NONE set).
XGW='docker() { printf "%s\n" "$*" >>"$CALLS"; case "$*" in *" ps -q gateway") echo gw-1 ;; "inspect "*) [ -n "${XGW_NONE:-}" ] || echo 172.30.0.3 ;; esac; }'
c=$(fx -- "$XROUTE; $XGW; run_route 'tests/route/staging-smoke.spec.ts \"paths\"' '$WORK/route-x/1.log' F10; echo \"rc \$?\" >>\"\$CALLS\"")
expect "(x) a route row on F10: two client containers on its client network, each with the edge's address and its number" \
  "$(printf '%s\n' "$c" | grep '^run ' | grep -- '--network c50x-1_client ' | grep -o -- '-e CONTRAST_BASE_URL=http://edge/contrast/ -e CONTRAST_CLIENT_INDEX=[0-9]' | sort | paste -sd, -)" \
  "-e CONTRAST_BASE_URL=http://edge/contrast/ -e CONTRAST_CLIENT_INDEX=1,-e CONTRAST_BASE_URL=http://edge/contrast/ -e CONTRAST_CLIENT_INDEX=2"
expect "(x) both passing: the row passes" "$(printf '%s\n' "$c" | tail -1)" "rc 0"
expect "(x) the gateway's address read on the edge's network of the fixture's project" \
  "$(printf '%s\n' "$c" | grep -c -- '^inspect -f {{with index .NetworkSettings.Networks "c50x-1_edge"}}{{.IPAddress}}{{end}} gw-1$')" 1
expect "(x) each client given it, as a client would try the gateway straight" \
  "$(printf '%s\n' "$c" | grep '^run ' | grep -c -- '-e CONTRAST_GATEWAY_URL=http://172.30.0.3:80 ')" 2
grep -q '^F10: CONTRAST_GATEWAY_URL http://172.30.0.3:80, ' "$WORK/route-x/1.log" && ok "(x) and the row's log names it" || bad "(x) the row's log does not name the gateway's address"
c=$(fx XGW_NONE=1 -- "$XROUTE; $XGW; run_route 'tests/route/staging-smoke.spec.ts \"paths\"' '$WORK/route-x/4.log' F10; echo \"rc \$?\" >>\"\$CALLS\"")
expect "(x) the gateway's address not read: no client runs and the row fails" "$(printf '%s\n' "$c" | grep -c '^run ') $(printf '%s\n' "$c" | tail -1)" "0 rc 1"
grep -q "^F10: the gateway's address on the network c50x-1_edge could not be read$" "$WORK/route-x/4.log" && ok "(x) and its log says why" || bad "(x) the log does not say the gateway's address was not read"
c=$(fx -- "$XROUTE; docker() { printf '%s\n' \"\$*\" >>\"\$CALLS\"; case \"\$*\" in *' ps -q gateway') echo gw-1 ;; 'inspect '*) echo 172.30.0.3 ;; *CONTRAST_CLIENT_INDEX=2*) return 1 ;; esac; }; run_route 'tests/route/staging-smoke.spec.ts \"paths\"' '$WORK/route-x/2.log' F10; echo \"rc \$?\" >>\"\$CALLS\"")
expect "(x) client 2 failing: the row fails" "$(printf '%s\n' "$c" | tail -1)" "rc 1"
grep -q '^client 2: failed$' "$WORK/route-x/2.log" && ok "(x) and its log names the client" || bad "(x) the log does not name the failing client"
c=$(fx CONTRAST_CHECKS_STAGING_LEDGER="$WORK/ledger-x3.tsv" -- "$XROUTE; STACK_REMOTE=https://staging.example; run_route 'tests/route/staging-smoke.spec.ts \"two visitors\"' '$WORK/route-x/3.log' F11")
expect "(x) a route row on F11: one container given the staging host's address" \
  "$(printf '%s\n' "$c" | grep '^run ' | grep -c -- '--network host -e CONTRAST_BASE_URL=https://staging.example/contrast/ ')" 1
expect "(x) and no gateway address" "$(printf '%s\n' "$c" | grep -c -- 'CONTRAST_GATEWAY_URL')" 0
# The staging rows' new visitors: counted in one place and kept under ten in any hour from one machine, in one ledger
# for every tree there.
XEV="$WORK/ev-x11"; mkdir -p "$XEV"
expect "(x) F11's ledger: one file under the home folder by default, whatever the tree" \
  "$( cd "$WORK" && unset CONTRAST_CHECKS_STAGING_LEDGER; HOME="$WORK/home-x"; . "$CHECKS/lib/route.sh"; route_staging_ledger)" "$WORK/home-x/.contrast-checks/staging-visitors.tsv"
expect "(x) F11's ledger: CONTRAST_CHECKS_STAGING_LEDGER names another" \
  "$( CONTRAST_CHECKS_STAGING_LEDGER=/elsewhere/ledger.tsv; . "$CHECKS/lib/route.sh"; route_staging_ledger)" "/elsewhere/ledger.tsv"
x11() {  # LEDGER-LINES ROW: run_route on F11 with that ledger, its log started empty; the containers run, then the ledger after
  printf '%b' "$1" >"$XEV/staging-visitors.tsv"
  : >"$WORK/route-x/x11.log"
  fx CONTRAST_CHECKS_STAGING_LEDGER="$XEV/staging-visitors.tsv" -- "$XROUTE; EVIDENCE='$XEV'; STACK_REMOTE=https://staging.example; run_route '$2' '$WORK/route-x/x11.log' F11; echo \"rc \$?\" >>\"\$CALLS\"" |
    awk '/^run / { n++ } /^rc / { r = $0 } END { printf "%d run, %s", n, r }'
  printf '; ledger %s' "$(awk -F'\t' '{ print $2 }' "$XEV/staging-visitors.tsv" | paste -sd+ -)"
}
now=$(date +%s)
expect "(x) F11: two visitors on an empty ledger" "$(x11 '' 'tests/route/staging-smoke.spec.ts "two visitors"')" "1 run, rc 0; ledger 2"
grep -q '^F11: tests/route/staging-smoke.spec.ts "two visitors" makes 2 new visitors; 2 of the 9 in this hour from this machine (ledger '"$XEV"'/staging-visitors.tsv)$' "$WORK/route-x/x11.log" \
  && ok "(x) and its log counts them" || bad "(x) the row's log does not count its new visitors"
expect "(x) F11: two visitors with seven made in the hour" "$(x11 "$((now - 600))\t7\tearlier\n" 'tests/route/staging-smoke.spec.ts "two visitors"')" "1 run, rc 0; ledger 7+2"
expect "(x) F11: two visitors with eight made in the hour: not run" "$(x11 "$((now - 600))\t8\tearlier\n" 'tests/route/staging-smoke.spec.ts "two visitors"')" "0 run, rc 1; ledger 8"
grep -q "^F11: tests/route/staging-smoke.spec.ts \"two visitors\" makes 2 new visitors and 8 were made from this machine in the last hour, more than the 9 an hour's runs keep to: not run; run it again after $(date -d "@$((now - 600 + 3600))" '+%H:%M') (ledger $XEV/staging-visitors.tsv)$" "$WORK/route-x/x11.log" \
  && ok "(x) and its log says when to run it again" || bad "(x) the row's log does not say when to run it again"
expect "(x) F11: two visitors with one, then eight, made in the hour: not run" \
  "$(x11 "$((now - 3000))\t1\tearlier\n$((now - 600))\t8\tlater\n" 'tests/route/staging-smoke.spec.ts "two visitors"')" "0 run, rc 1; ledger 1+8"
grep -q "run it again after $(date -d "@$((now - 600 + 3600))" '+%H:%M') " "$WORK/route-x/x11.log" \
  && ok "(x) and it is told to run again once the eight have left the hour, not the one" || bad "(x) the time to run it again is not the first at which the row fits: $(grep -o 'run it again after [0-9:]*' "$WORK/route-x/x11.log")"
expect "(x) F11: visitors made over an hour ago are not counted" "$(x11 "$((now - 3700))\t8\tearlier\n" 'tests/route/staging-smoke.spec.ts "two visitors"')" "1 run, rc 0; ledger 8+2"
expect "(x) F11: a row that makes none runs on a full hour and writes nothing" "$(x11 "$((now - 600))\t9\tearlier\n" 'tests/route/staging-smoke.spec.ts "paths"')" "1 run, rc 0; ledger 9"
expect "(x) F11: a row not counted does not run" "$(x11 '' 'tests/route/staging-smoke.spec.ts "client address"')" "0 run, rc 1; ledger "
grep -q '^F11: the new visitors tests/route/staging-smoke.spec.ts "client address" makes are not counted in lib/staging-visitors.tsv, ' "$WORK/route-x/x11.log" \
  && ok "(x) and its log says it is not counted" || bad "(x) the row's log does not say it is not counted"
expect "(x) every F11 row of the table whose spec exists has its count" \
  "$(awk -F'\t' '$1 == "test" && $3 ~ /^F11/ && $4 == "route" { print $5 }' "$TB" | sort -u | while read -r r; do
       [ -f "$TREE/${r%% *}" ] || continue
       awk -F'\t' -v r="$r" '$1 == r && $2 ~ /^[0-9]+$/ { f = 1 } END { exit !f }' "$CHECKS/lib/staging-visitors.tsv" || echo "$r"; done | paste -sd, -)" ""
expect "(x) the edge's Compose file: the gateway publishes no port" "$(grep -c '^    ports: !reset \[\]$' "$EDGEF")" 1
expect "(x) the edge's and the reader's image, named by digest" "$(grep -c '^    image: nginx:1\.24\.0@sha256:[0-9a-f]\{64\}$' "$EDGEF")" 2
expect "(x) the host lines include contrast.conf and name the gateway on the edge's network" \
  "$(grep -c -e '^    include /etc/nginx/contrast.conf;$' -e '^    server gateway:80;$' "$CHECKS/lib/edge-f10.conf")" 2
# F10's host lines as the edge's own form gives them, with the connector's stand-in (192.0.2.1) and the gateway's name
# filled in: every line but comments and blank lines, in order. The guard defaults to 0 and only the stand-in is 1.
XF10=$(cat <<'EOF'
set_real_ip_from 192.0.2.1;
real_ip_header CF-Connecting-IP;
geo $realip_remote_addr $contrast_from_connector {
    default 0;
    192.0.2.1/32 1;
}
map $binary_remote_addr $contrast_limit_key {
    "~(?s)^\x00{10}\xff\xff(?<contrast_v4>.{4})$" $contrast_v4;
    "~(?s)^(?<contrast_net>.{8}).{8}$" $contrast_net;
    default $binary_remote_addr;
}
limit_req_zone $contrast_limit_key zone=contrast_edge:10m rate=10r/s;
limit_conn_zone $contrast_limit_key zone=contrast_conn:10m;
limit_req_zone $contrast_compute_key zone=contrast_compute:10m rate=30r/m;
limit_req_zone $contrast_visit_key zone=contrast_visit:10m rate=10r/m;
upstream contrast_gateway {
    server gateway:80;
}
server {
    listen 80 default_server;
    server_name _;
    client_max_body_size 64k;
    client_body_timeout 10s;
    client_header_timeout 10s;
    send_timeout 30s;
    keepalive_timeout 15s;
    large_client_header_buffers 4 8k;
    underscores_in_headers off;
    ignore_invalid_headers on;
    include /etc/nginx/contrast.conf;
}
EOF
)
if [ "$(grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$CHECKS/lib/edge-f10.conf")" = "$XF10" ]; then
  ok "(x) the host lines are the edge's F10 form, line by line, the guard defaulting to 0"
else
  bad "(x) the host lines differ from the edge's F10 form: $(diff <(printf '%s\n' "$XF10") <(grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$CHECKS/lib/edge-f10.conf") | grep '^[<>]' | head -3 | paste -sd' ' -)"
fi

# (y) F9 and its variants.
expect "(y) F9, F9-rules, F9-budget0 and F1-key are fixtures the harness makes" "$(known F9) $(known F9-rules) $(known F9-budget0) $(known F1-key)" "yes yes yes yes"
XAI='docker() { case "$*" in *" up -d"*) printf "up %s %s %s %s %s %s\n" "${CONTRAST_TEST_MODE:--}" "${CONTRAST_AI_MODE:--}" "${CONTRAST_AI_PROVIDER:--}" "${CONTRAST_AI_MODEL:--}" "${CONTRAST_AI_KEY:+key}" "${CONTRAST_AI_DAILY_BUDGET_USD:--}" >>"$CALLS" ;; esac; return 0; }; stack_wait_ready() { :; }'
for row in "F9:up 1 live stub stub-ranker key -" "F9-rules:up 1 rules stub stub-ranker key -" "F9-budget0:up 1 live stub stub-ranker key 0" "F1-key:up - - - stub-ranker key -"; do
  c=$(fx CONTRAST_CHECKS_NO_BUILD=1 -- "$XAI; fixture_start ${row%%:*} '$XL' ready")
  expect "(y) ${row%%:*}: test mode, mode, provider, model, key, budget" "$c" "${row#*:}"
  grep -q 'dummy-not-a-key' "$XL" && bad "(y) ${row%%:*}'s log holds the key's value" || ok "(y) ${row%%:*}'s log holds no key value"
done

# (z) F7-readme, plain-failat and AC-2's changed file.
expect "(z) F7-readme and plain-failat are fixtures the harness makes" "$(known F7-readme) $(known plain-failat)" "yes yes"
zlines() { ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"; fixture_readme_lines "$1" ) 2>/dev/null | paste -sd';' -; }
expect "(z) this tree's README.md: its start lines, read as printed, with the comment that says where to look" "$(zlines "$TREE/README.md")" \
  "git clone https://github.com/MxSalata/contrast.git;cd contrast;docker compose up -d --wait;# once it ends on Healthy lines, open http://localhost:8080/contrast/"
ZT="$WORK/zt" ZB="$WORK/zbin" ZC="$WORK/z-calls" ZL="$WORK/z.log"
mkdir -p "$ZT/scripts" "$ZB"
printf '# Fake\n\n```shell\ngit clone https://example.invalid/fake.git\n```\n\nRun it:\n\n```shell\r\ngit clone https://github.com/MxSalata/contrast.git\r\ncd contrast\r\ndocker compose up -d --wait\r\n```\n' >"$ZT/README.md"
printf 'services: {}\n' >"$ZT/docker-compose.yml"
printf 'echo "preflight ran on port ${CONTRAST_WEB_PORT:-none}"\n' >"$ZT/scripts/preflight.sh"
expect "(z) a README's start block: the first one that clones and starts, without carriage returns" "$(zlines "$ZT/README.md")" \
  "git clone https://github.com/MxSalata/contrast.git;cd contrast;docker compose up -d --wait"
git -C "$ZT" init -q && git -C "$ZT" add -A && git -C "$ZT" -c user.name=t -c user.email=t@localhost commit -q -m t
# The stand-in docker: Compose's start records the folder it runs in, the project, the port, COMPOSE_FILE, test mode and
# its arguments, and exits ZRC; every other command succeeds.
cat >"$ZB/docker" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  "compose up"*) printf '%s|%s|%s|%s|%s|%s\n' "$(basename "$PWD")" "${COMPOSE_PROJECT_NAME:-none}" "${CONTRAST_WEB_PORT:-none}" \
                   "${COMPOSE_FILE-unset}" "${CONTRAST_TEST_MODE:-0}" "$*" >>"$ZC"; [ -f docker-compose.yml ] || exit 9; exit "${ZRC:-0}" ;;
esac
exit 0
FAKE
chmod +x "$ZB/docker"
zr() {  # ENV-ASSIGNMENTS... -- SPEC [ROOT]: fixture_start SPEC on ROOT (the fake tree) with the stand-in docker; prints
        # its exit code after the calls, the project's random part taken out
  : >"$ZC"; : >"$ZL"
  ( for v in $(compgen -e | grep -E '^(CONTRAST_|COMPOSE_)'); do unset "$v"; done
    while [ "$1" != -- ]; do export "${1?}"; shift; done; shift
    export PATH="$ZB:$PATH" CONTRAST_CHECKS_PREFIX=c50z CONTRAST_CHECKS_PORT=18099 ZC
    ROOT=${2:-$ZT}; . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    TMPDIR=$WORK; export TMPDIR
    stack_build() { echo build >>"$ZC"; }; stack_wait_ready() { echo ready >>"$ZC"; }; timing_record() { :; }
    fixture_start "$1" "$ZL" ready; echo "exit $?" >>"$ZC"; stack_down "$ZL" ) >/dev/null 2>&1
  sed -E 's/c50z-[0-9]+-[0-9]+/c50z-P/' "$ZC" | paste -sd, -
}
expect "(z) F7-readme: no build first; the printed lines in a fresh folder, the project and port from the environment, then the wait" \
  "$(zr -- F7-readme)" "contrast|c50z-P|18099|unset|0|compose up -d --wait,ready,exit 0"
grep -q '^the clone.s source: a bare copy of commit [0-9a-f]* at .*/source/contrast\.git$' "$ZL" && ok "(z) the clone comes from a bare copy of the tree's commit, named as the printed address names its repository" || bad "(z) the clone's source is not a bare copy named contrast.git"
grep -qx "  git clone https://github.com/MxSalata/contrast.git" "$ZL" && grep -q "^  git clone .*/source/contrast\.git$" "$ZL" \
  && ok "(z) its log shows the lines as printed and the address that replaced the printed one" || bad "(z) the log does not show the printed lines and the address used"
grep -q '^the start lines exited 0 after [0-9]*s$' "$ZL" && ok "(z) the lines' exit code and seconds are logged" || bad "(z) the exit code and seconds are not logged"
expect "(z) F7-readme+test starts in test mode" "$(zr -- F7-readme+test | cut -d'|' -f5)" 1
expect "(z) CONTRAST_CHECKS_COMPOSE_EXTRA reaches the start only through COMPOSE_FILE" \
  "$(: >"$WORK/z-extra.yml"; zr CONTRAST_CHECKS_COMPOSE_EXTRA="$WORK/z-extra.yml" -- F7-readme | cut -d'|' -f4)" "docker-compose.yml:$WORK/z-extra.yml"
expect "(z) a COMPOSE_FILE in the caller's environment does not reach the printed lines" \
  "$(zr COMPOSE_FILE=other.yml -- F7-readme | cut -d'|' -f4)" "unset"
expect "(z) a start that fails fails the fixture, with no wait" "$(zr ZRC=1 -- F7-readme | cut -d, -f2-)" "exit 1"
grep -q '^the start lines exited 1 after [0-9]*s$' "$ZL" && grep -qx 'preflight ran on port 18099' "$ZL" && grep -qx './scripts/preflight.sh exited 0' "$ZL" \
  && ok "(z) and ./scripts/preflight.sh runs next in the clone, its lines in the log" || bad "(z) the failed start's exit code or the preflight's lines are not in the log"
zr -- F7-readme >/dev/null; grep -q 'preflight ran' "$ZL" && bad "(z) the preflight ran after a start that passed" || ok "(z) and never after a start that passes"
git init -q --bare "$WORK/zother/contrast.git" && git -C "$WORK/zother/contrast.git" fetch -q "$ZT" HEAD:refs/heads/main && git -C "$WORK/zother/contrast.git" symbolic-ref HEAD refs/heads/main
expect "(z) CONTRAST_CHECKS_CLONE_URL gives the clone's address" "$(zr CONTRAST_CHECKS_CLONE_URL="$WORK/zother/contrast.git" -- F7-readme | awk -F, '{ print $NF }')" "exit 0"
grep -q "^the clone's address from CONTRAST_CHECKS_CLONE_URL: $WORK/zother/contrast.git$" "$ZL" && ! grep -q 'bare copy of commit' "$ZL" \
  && ok "(z) and no bare copy is made then" || bad "(z) the address from CONTRAST_CHECKS_CLONE_URL was not used alone"
mkdir -p "$WORK/zplain"; ( cd "$ZT" && tar --exclude=./.git -cf - . ) | tar -x -C "$WORK/zplain"
expect "(z) a tree that is no git checkout is committed as it is and cloned" "$(zr -- F7-readme "$WORK/zplain" | awk -F, '{ print $NF }')" "exit 0"
grep -q '^the tree is no git checkout' "$ZL" && ok "(z) and its log says so" || bad "(z) the log does not say the tree is no git checkout"
printf '# Fake\n\n```shell\ngit clone https://github.com/MxSalata/contrast.git\ncd contrast\n```\n' >"$WORK/zplain/README.md"
expect "(z) a README whose clone block starts nothing is not read as the start" "$(zr -- F7-readme "$WORK/zplain")" "exit 1"
grep -q 'its start lines cannot be read as printed$' "$ZL" && ok "(z) and the log says the start lines cannot be read" || bad "(z) the log does not say why the start lines cannot be read"

# plain-failat, with every step of plain.sh recorded, a stand-in instance and the real plain_install.
ZP="$WORK/zp"
ZP_STOPPED='instance done
ipm done
code done
data done
workspace failed'
zp() {  # [WAIT]: fixture_start plain-failat WAIT (stopped); the instance answers by ZP_ROWS, ZP_READY, ZP_LEFT, ZP_MARK2
        # and ZP_NOTED (MarkStoppedStart's status, 1 by default, or none for no answer)
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    STACK_TIMEOUT=77
    for f in plain_up plain_users plain_gateway plain_ipm plain_module plain_nothing_ours; do eval "$f() { echo $f >>\"\$ZP\"; }"; done
    plain_new() { echo "plain_new test=${STACK_TEST_MODE:-0}" >>"$ZP"; STACK_PLAIN=1; }
    plain_counts() { echo "plain_counts $2" >>"$ZP"; }; plain_ready_to_use() { :; }
    plain_stage_rows() { printf '%s\n' "${ZP_ROWS-$ZP_STOPPED}"; }
    stack_ready_get() { echo '{}' >"$1"; printf '%s' "${ZP_READY:-503}"; }
    instance_load() { echo load >>"$ZP"; }; mark_complete() { :; }
    iris_mark() { echo mark >>"$ZP"; if [ -f "$WORK/zp-marked" ]; then printf 'MARK SalesOrder %s\n' "${ZP_MARK2:-3620}"; else : >"$WORK/zp-marked"; printf 'MARK SalesOrder 3620\n'; fi; }
    iris_run() { local in; in=$(cat); case $in in *MarkStoppedStart*) echo noted >>"$ZP"; [ "${ZP_NOTED:-1}" = none ] || printf '\nNOTED %s\n' "${ZP_NOTED:-1}" ;; esac; }
    plain_session() {
      local in; in=$(cat)
      printf '%s\n' "$in" | sed -n 's/^ *\(zpm "install[^"]*"\).*/\1/p; s/^ *set sc=\(##class(Contrast.Setup).Wait([0-9]*)\).*/\1/p' >>"$ZP"
      case $in in
        *FAILAT-SET*) echo "point set" >>"$ZP"; printf 'FAILAT-SET 1\r\n' ;;
        *FAILAT-LEFT*) printf 'FAILAT-LEFT %s\r\n' "${ZP_LEFT:-0}" ;;
        *PLAIN-INSTALL*) printf 'PLAIN-INSTALL listed\r\n' ;;
        *PLAIN-WAITED*) printf 'PLAIN-WAITED 0\r\n' ;;
      esac; }
    : >"$ZP"; : >"$WORK/zp.log"; rm -f "$WORK/zp-marked"
    fixture_start plain-failat "$WORK/zp.log" "${1-stopped}"; echo "exit $?" >>"$ZP"; paste -sd, "$ZP" ) 2>/dev/null
}
ZP_INSTALL='zpm "install contrast -Dload=1",##class(Contrast.Setup).Wait(77)'
expect "(z) plain-failat: plain-empty in test mode, the point set, the install, the stop judged, the mark, the stages noted, the install again, the mark again" \
  "$(zp)" "plain_new test=1,plain_up,plain_users,plain_gateway,plain_ipm,plain_module,plain_counts empty,plain_nothing_ours,point set,$ZP_INSTALL,mark,load,noted,$ZP_INSTALL,mark,exit 0"
grep -q '^the install stopped at the fail point: workspace failed, readiness 503, the point cleared$' "$WORK/zp.log" && grep -q '^no second load: ' "$WORK/zp.log" \
  && grep -q "^no first-start runner on the plain image" "$WORK/zp.log" && ok "(z) its log says the install stopped, nothing was loaded again, and it waits as a plain fixture" || bad "(z) plain-failat's log lacks the stop, the mark or the wait"
expect "(z) plain-failat whose install did not stop at the point (workspace done) is not made, and is not installed again" \
  "$(ZP_ROWS="${ZP_STOPPED%failed}done" zp | awk -F, '{ print $(NF-1) "," $NF }')" "##class(Contrast.Setup).Wait(77),exit 1"
grep -q "^stage workspace's row reads done, not failed" "$WORK/zp.log" && ok "(z) and its log says why" || bad "(z) the log does not name the row that is not failed"
expect "(z) plain-failat with no row for stage workspace is not made" "$(ZP_ROWS='data done' zp | awk -F, '{ print $NF }')" "exit 1"
expect "(z) plain-failat where readiness passes after the stop is not made" "$(ZP_READY=200 zp | awk -F, '{ print $NF }')" "exit 1"
expect "(z) plain-failat where readiness gives no answer after the stop is not made" "$(ZP_READY=000 zp | awk -F, '{ print $NF }')" "exit 1"
grep -q '^readiness did not fail with 503 after the stop$' "$WORK/zp.log" && ok "(z) and its log says readiness did not answer 503" || bad "(z) the log does not say readiness did not answer 503"
expect "(z) plain-failat where readiness answers 500 after the stop is not made" "$(ZP_READY=500 zp | awk -F, '{ print $NF }')" "exit 1"
expect "(z) plain-failat whose snapshot of the stage states failed is not made, and is not installed again" \
  "$(ZP_NOTED=0 zp | awk -F, '{ print $(NF-1) "," $NF }')" "noted,exit 1"
grep -q '^Contrast.Test.Setup:MarkStoppedStart did not succeed$' "$WORK/zp.log" && ok "(z) and its log says the snapshot did not succeed" || bad "(z) the log does not say the snapshot did not succeed"
expect "(z) plain-failat whose snapshot gave no answer is not made" "$(ZP_NOTED=none zp | awk -F, '{ print $(NF-1) "," $NF }')" "noted,exit 1"
expect "(z) plain-failat where the point is left set is not made" "$(ZP_LEFT=1 zp | awk -F, '{ print $NF }')" "exit 1"
grep -q '^the fail point stage_workspace was not cleared' "$WORK/zp.log" && ok "(z) and its log says the point was left" || bad "(z) the log does not say the point was left"
expect "(z) plain-failat whose install again loaded data is not made" "$(ZP_MARK2=7240 zp | awk -F, '{ print $NF }')" "exit 1"
grep -q '^SECOND LOAD: the mark changed$' "$WORK/zp.log" && ok "(z) and its log names the second load" || bad "(z) the log does not name the second load"
expect "(z) plain-failat on a row with no wait is not made" "$(zp '' | awk -F, '{ print $NF }')" "exit 1"

# AC-2's changed file: read out of the created container, one byte changed, copied back; the tree's data files unread.
mkdir -p "$WORK/z2"
printf 'salesOrderId,customerId,quantity\nSO-1,C-1,12\n' >"$WORK/z2/image.csv"
z2() {  # [OUT]: fixture_start F0-changed with docker cp recorded; the container's file is image.csv, or nothing with OUT=none
  ( . "$CHECKS/lib/common.sh"; . "$CHECKS/lib/profile.sh"; PROFILE=defaults; . "$CHECKS/lib/stack.sh"; . "$CHECKS/lib/fixtures.sh"
    ROOT="$WORK/z2/tree"; TMPDIR=$WORK; export TMPDIR
    stack_ready_to_use() { :; }; stack_build() { :; }; stack_new() { STACK_PROJECT=p; }
    stack_create() { echo create >>"$WORK/z2/calls"; }; stack_up() { echo "up ${*:2}" >>"$WORK/z2/calls"; }
    compose() { case "$*" in "ps -a -q contrast") echo cid1 ;; esac; }
    fixture_wait() { echo "wait $1" >>"$WORK/z2/calls"; }
    docker() { [ "$1" = cp ] || return 0
      case $2 in
        cid1:*) echo "cp out ${2#cid1:}" >>"$WORK/z2/calls"; [ "${Z2_OUT:-}" != none ] && cp "$WORK/z2/image.csv" "$3" ;;
        *) echo "cp in ${3#cid1:}" >>"$WORK/z2/calls"; cp "$2" "$WORK/z2/back.csv" ;;
      esac; }
    : >"$WORK/z2/calls"; rm -f "$WORK/z2/back.csv"
    fixture_start F0-changed "$WORK/z2/log" stopped; echo "exit $?" >>"$WORK/z2/calls"; paste -sd, "$WORK/z2/calls" ) 2>/dev/null
}
expect "(z) F0-changed: created, the container's own salesOrders.csv copied out and back, then started without re-creating" "$(z2)" \
  "create,cp out /opt/contrast/app/data/dataset/salesOrders.csv,cp in /opt/contrast/app/data/dataset/salesOrders.csv,up --no-recreate,wait stopped,exit 0"
expect "(z) the file put back differs from the image's in one byte, its size kept" \
  "$(cmp -l "$WORK/z2/image.csv" "$WORK/z2/back.csv" 2>/dev/null | wc -l | tr -d ' ') $(( $(wc -c <"$WORK/z2/back.csv") - $(wc -c <"$WORK/z2/image.csv") ))" "1 0"
grep -q '^changed one byte of the image.s salesOrders.csv: ' "$WORK/z2/log" && ok "(z) and its log says so" || bad "(z) the log does not say one byte was changed"
expect "(z) F0-changed whose container gives no salesOrders.csv is not made, and nothing is copied in" "$(Z2_OUT=none z2 | sed 's/^create,cp out [^,]*,//')" "exit 1"
grep -q '^salesOrders.csv could not be copied out of the container' "$WORK/z2/log" && ok "(z) and its log says why" || bad "(z) the log does not say the file could not be copied out"
grep -q 'ROOT/data/dataset' "$CHECKS/lib/fixtures.sh" && bad "(z) fixtures.sh still reads the tree's data files" || ok "(z) fixtures.sh reads no data file of the tree"

echo "$((STEPS - FAILS)) of $STEPS steps passed"
[ "$FAILS" -eq 0 ]
