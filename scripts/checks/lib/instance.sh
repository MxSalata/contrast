# Instance tests: %UnitTest classes loaded by the harness from tests/instance/cls/ into the
# running instance, never part of the package. Sourced by run.sh.
# The reference's figures go in with them: tests/reference/extras.json and board.json are copied to INSTANCE_REFERENCE
# before every test, so a test reads each figure by its key there and types none in. A step between two titles of a
# spec (run_step) runs here too. They are copied each time because
# a test may follow a re-created container, whose /tmp starts empty.

INSTANCE_REFERENCE=/tmp/contrast-reference
INSTANCE_REFERENCE_FILES="extras.json board.json"

INSTANCE_LOADED=""

# instance_load LOG [CLASS]: copies tests/instance/cls/ into the container and loads and compiles it (once per fixture).
# On a plain fixture, whose instance may hold no class of Contrast's (before an install, or after the uninstall), a test
# class that extends one of Contrast's classes cannot compile, and the compile of the whole folder then leaves others
# uncompiled too: there CLASS, the class of the row's test, is compiled on its own, the load passes when it compiled,
# and the log names the classes that did not; the load is then made again for the next row.
instance_load() {
  local log=$1 cls=${2:-} out
  [ "$INSTANCE_LOADED" = "$STACK_PROJECT" ] && return 0
  compose cp "$ROOT/tests/instance/cls" contrast:/tmp/contrast-instance-tests >>"$log" 2>&1 || return 1
  out=$(sed "s/@CLS@/$cls/g" <<'OS' | iris_run "$log" | tr -d '\r'
 set sc=$system.OBJ.LoadDir("/tmp/contrast-instance-tests/","ck-d",.err,1) write !,"LOADED ",+$system.Status.IsOK(sc),!
 if 'sc { set n="",l="" for { set n=$order(^oddDEF(n)) quit:n=""  set:($extract(n,1,14)="Contrast.Test.")&&'##class(%Dictionary.CompiledClass).%ExistsId(n) l=l_" "_n } write !,"UNCOMPILED",l,! }
 if 'sc,"@CLS@"'="",'##class(%Dictionary.CompiledClass).%ExistsId("@CLS@") { set one=$system.OBJ.Compile("@CLS@","ck-d") write:'one !,"COMPILE ",$translate($system.Status.GetErrorText(one),$char(13,10),"  "),! }
 write !,"CLASS ",$select("@CLS@"="":0,1:+##class(%Dictionary.CompiledClass).%ExistsId("@CLS@")),! halt
OS
)
  if printf '%s\n' "$out" | grep -q '^LOADED 1'; then INSTANCE_LOADED=$STACK_PROJECT; return 0; fi
  if [ -n "${STACK_PLAIN:-}" ] && printf '%s\n' "$out" | grep -q '^CLASS 1'; then
    echo "on a plain fixture, these test classes did not compile and $cls did:$(printf '%s\n' "$out" | sed -n 's/^UNCOMPILED//p')" >>"$log"
    return 0
  fi
  printf '%s\n' "$out" | grep '^COMPILE ' >>"$log"
  echo "loading tests/instance/cls failed" >>"$log"; return 1
}

# instance_load_steps LOG: copies the harness's own steps (lib/steps/, the classes a step row may name besides those of
# src/ and tests/instance/cls/) into the container and loads and compiles them, once per fixture and only on a fixture
# that runs a step, so the instance of every other fixture holds no class of the harness's own.
INSTANCE_STEPS=/tmp/contrast-harness-steps
INSTANCE_STEPS_LOADED=""
instance_load_steps() {
  local log=$1
  [ "$INSTANCE_STEPS_LOADED" = "$STACK_PROJECT" ] && return 0
  compose cp "$LIB_DIR/steps" "contrast:$INSTANCE_STEPS" >>"$log" 2>&1 || { echo "lib/steps could not be copied to $INSTANCE_STEPS" >>"$log"; return 1; }
  sed "s|@STEPS@|$INSTANCE_STEPS/|" <<'OS' | iris_run "$log" | grep -q '^LOADED 1' || { echo "loading lib/steps failed" >>"$log"; return 1; }
 set sc=$system.OBJ.LoadDir("@STEPS@","ck-d",.err,1) write !,"LOADED ",+$system.Status.IsOK(sc),! halt
OS
  INSTANCE_STEPS_LOADED=$STACK_PROJECT
}

# instance_reference LOG: copies each file of INSTANCE_REFERENCE_FILES from tests/reference/ into INSTANCE_REFERENCE,
# and, on a fixture with visitors (F5), its visitors.json to INSTANCE_VISITORS, where a test finds the two visitors.
INSTANCE_VISITORS=/tmp/contrast-fixture/visitors.json
instance_reference() {
  local log=$1 f v
  compose exec -T contrast mkdir -p "$INSTANCE_REFERENCE" "$(dirname "$INSTANCE_VISITORS")" >>"$log" 2>&1 ||
    { echo "$INSTANCE_REFERENCE could not be made in the container" >>"$log"; return 1; }
  for f in $INSTANCE_REFERENCE_FILES; do
    compose cp "$ROOT/tests/reference/$f" "contrast:$INSTANCE_REFERENCE/$f" >>"$log" 2>&1 ||
      { echo "tests/reference/$f could not be copied to $INSTANCE_REFERENCE/$f" >>"$log"; return 1; }
  done
  if declare -F fixture_visitors_json >/dev/null && v=$(fixture_visitors_json); then
    compose cp "$v" "contrast:$INSTANCE_VISITORS" >>"$log" 2>&1 ||
      { echo "the fixture's visitors.json could not be copied to $INSTANCE_VISITORS" >>"$log"; return 1; }
  fi
}

# run_step Class:Method LOG HAND: one step between two titles of a spec, in the running instance. HAND is the unit's
# hand-over folder, which route.sh mounts for the specs; its hand.json (an empty object when there is none) is given to
# ##class(Class).Method(hand) as a %DynamicObject, the method returns a %Status, and the object as the method left it is
# written back to hand.json for the next title. So a title writes, for example, the visitor it made into hand.json, the
# step reads it there, and the next title reads what the step added. Exit 0 when the status is OK, 1 otherwise.
run_step() {
  local name=$1 log=$2 hand=$3 cls=${1%%:*} m=${1#*:} out
  instance_load "$log" || return 1
  instance_load_steps "$log" || return 1
  mkdir -p "$hand"
  [ -s "$hand/hand.json" ] || echo '{}' >"$hand/hand.json"
  compose cp "$hand/hand.json" contrast:/tmp/contrast-hand.json >>"$log" 2>&1 ||
    { echo "hand.json could not be copied into the container" >>"$log"; return 1; }
  echo "step $name with hand.json $(tr -d '\n' <"$hand/hand.json")" >>"$log"
  out=$(sed -e "s/@CLS@/$cls/g" -e "s/@M@/$m/g" <<'OS' | iris_run "$log" | tr -d '\r'
 set s=##class(%Stream.FileCharacter).%New(),sc=s.LinkToFile("/tmp/contrast-hand.json"),hand={}.%FromJSON(s)
 try { set sc=##class(@CLS@).@M@(hand) } catch e { set sc=e.AsStatus() }
 write !,"STEP ",+$system.Status.IsOK(sc),! if 'sc { write "ERROR ",$system.Status.GetErrorText(sc),! }
 write !,"HAND ",hand.%ToJSON(),! halt
OS
)
  printf '%s\n' "$out" | sed -n 's/^HAND //p' | tail -1 | grep . >"$hand/hand.json.new" && mv -f "$hand/hand.json.new" "$hand/hand.json"
  rm -f -- "$hand/hand.json.new"
  echo "step $name left hand.json $(tr -d '\n' <"$hand/hand.json")" >>"$log"
  [ "$(printf '%s\n' "$out" | grep '^STEP ' | tail -1)" = "STEP 1" ]
}

# run_instance Contrast.Test.<Class>:<Method> LOG: exit 0 passed, 1 failed.
run_instance() {
  local name=$1 log=$2 cls=${1%%:*} m=${1#*:} out
  instance_load "$log" "$cls" || return 1
  instance_reference "$log" || return 1
  # The test manager refuses to run anything (ERROR #5007) unless ^UnitTestRoot names a directory that exists, even
  # with /noload, so it is set to a folder made for it in this container. Then notes the newest ^UnitTest.Result
  # index, runs the one method, and reads its status from the index the run made:
  # ^UnitTest.Result(index, suite, case, method) = $lb(status, ...), status 1 passed. No new index: "RESULT noindex".
  # Each output line starts with write !, since iris session puts the namespace prompt before it.
  out=$(sed -e "s/@CLS@/$cls/g" -e "s/@M@/$m/g" <<'OS' | iris_run "$log"
 set d="/tmp/contrast-unit-root/" if '##class(%File).CreateDirectoryChain(d) { write !,"ROOT not made: ",d,! } set ^UnitTestRoot=d
 set ^||ContrastCheck("before")=$order(^UnitTest.Result(""),-1)
 do ##class(%UnitTest.Manager).DebugRunTestCase("","@CLS@","/noload/nodelete","@M@")
 set i=$order(^UnitTest.Result(""),-1), r="none", s="" if i=""||(i=$get(^||ContrastCheck("before"))) { set r="noindex" } else { for { set s=$order(^UnitTest.Result(i,s)) quit:s=""  if $data(^UnitTest.Result(i,s,"@CLS@","@M@"),v) { set r=$listget(v,1) } } }
 write !,"RESULT ",r,! halt
OS
)
  case $(printf '%s\n' "$out" | grep '^RESULT ' | tail -1) in
    'RESULT 1') instance_timings "$out" "$log"; return 0 ;;
    'RESULT noindex') echo "no new ^UnitTest.Result index: the method did not run" >>"$log"; return 1 ;;
    *) return 1 ;;
  esac
}

# instance_timings OUT LOG: a passed test that measured a limit says so in a log message "timing T-ACn NAME SECONDS";
# each one whose id and limit are in the id table is written as that id's measurement, and any other is noted in LOG.
instance_timings() {
  local id name secs
  while read -r id name secs; do
    if awk -F'\t' -v i="$id" -v n="$name" '$1 == "limit" && $2 == i && $3 == n { f = 1 } END { exit !f }' "$TABLE"; then
      timing_record "$id" "$name" "$secs" "$2"
    else
      echo "a timing $id $name that the id table does not name: not recorded" >>"$2"
    fi
  done < <(printf '%s\n' "$1" | sed -n 's/.*LogMessage:timing \(T-AC[0-9][0-9]*\) \([a-z_][a-z_]*\) \([0-9][0-9]*\(\.[0-9]*\)\{0,1\}\)[[:space:]]*$/\1 \2 \3/p')
}
