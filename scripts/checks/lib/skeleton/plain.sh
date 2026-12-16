#!/usr/bin/env bash
# The check of the plain fixtures' refusals (plain.sh). Run from a checkout on a machine with Docker and Compose:
#   bash scripts/checks/lib/skeleton/plain.sh
#  (a) An installer whose pinned SHA-256 differs (a copy of the tree with a pin of zeros): plain-empty is not made, its
#      log carries the refusal, and the package manager's class %IPM.Main does not exist in the instance: nothing loaded.
#  (b) plain-empty on the tree as it is: made, the installer's SHA-256 equal to its pin, every SC_Data table empty; the
#      counts of F8 are refused on it.
#  (c) On that instance a global ^Contrast.Probe in SC, then a class Contrast.Probe in SC, each make the check that
#      nothing of ours is there fail, naming it; with both removed it passes again.
#  (d) The dataset loaded there as F8 loads it: the counts of F8 are taken, and the empty counts refused.
# Each fixture is its own Compose project named with CONTRAST_CHECKS_PREFIX (contrast-checks) on CONTRAST_CHECKS_PORT
# (18080), removed with its volumes when its step ends, also on a failure or an interrupt. Fixture logs go to
# evidence/plain-check/.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CHECKS_DIR=$(cd "$HERE/../.." && pwd)
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

for f in common exists manifest pytest stack instance fixtures route jobs timing profile status; do
  # shellcheck source=/dev/null
  . "$CHECKS_DIR/lib/$f.sh"
done
PROFILE=$(profile_default)

if ! why=$(plain_ready_to_use); then bad "$why"; finish; fi
docker info >/dev/null 2>&1 || { bad "Docker is not running"; finish; }

OUT="$EVIDENCE/plain-check"
rm -rf -- "${OUT:?}"
mkdir -p "$OUT"
COPY=$(mktemp -d)
cleanup() { [ -z "$STACK_PROJECT" ] || stack_down "$OUT/down.log"; rm -rf -- "${COPY:?}"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

# sc NAMESPACE CODE: one line of ObjectScript in the fixture's instance; prints the lines that start with CHECK.
sc() { printf ' %s\n halt\n' "$2" | plain_session "$1" "$OUT/session.log" | tr -d '\r' | grep '^CHECK'; }

# ---------------------------------------------------------------- (a)
# The copy: the tree's tracked files (every file outside evidence/ when it is not a checkout), the pin set to zeros.
if git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  ( cd "$ROOT" && git ls-files -z | tar --null -T - -cf - ) | tar -x -C "$COPY"
else
  tar -C "$ROOT" --exclude=./evidence -cf - . | tar -x -C "$COPY"
fi
printf '%064d  zpm-0.10.10.xml\n' 0 >"$COPY/vendor/ipm/zpm-0.10.10.xml.sha256"
LOG="$OUT/fixture-wrong-pin.log"
TREE=$ROOT ROOT=$COPY
fixture_start plain-empty "$LOG" stopped >>"$LOG" 2>&1; rc=$?
ROOT=$TREE
expect "(a) plain-empty with a pin of zeros" "$rc" 1
expect "(a) the refusal in its log" \
  "$(grep -c "^PLAIN-IPM failed the installer's SHA-256 does not match its pinned value; nothing was loaded" "$LOG")" 1
expect "(a) the pin it compared with" "$(awk '$1 == "PLAIN-IPM-SHA256" { print $4 }' "$LOG" | tr -d '\r')" "$(printf '%064d' 0)"
expect "(a) %IPM.Main in the instance" "$(sc %SYS 'write !,"CHECK ",##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Main"),!')" "CHECK 0"
stack_down "$OUT/fixture-wrong-pin.down.log"

# ---------------------------------------------------------------- (b)
LOG="$OUT/fixture-plain-empty.log"
fixture_start plain-empty "$LOG" stopped >>"$LOG" 2>&1; rc=$?
expect "(b) plain-empty on the tree as it is" "$rc" 0
[ "$rc" = 0 ] || finish
digest=$(awk '$1 == "PLAIN-IPM-SHA256" { print $2 }' "$LOG" | tr -d '\r')
expect "(b) the installer's SHA-256 against its pin" "$digest" "$(awk '{ print $1; exit }' "$ROOT/vendor/ipm/zpm-0.10.10.xml.sha256" | tr 'A-F' 'a-f')"
plain_counts "$OUT/counts.log" empty; expect "(b) every SC_Data table empty" "$?" 0
plain_counts "$OUT/counts.log" loaded; expect "(b) the counts of F8 on an empty instance" "$?" 1

# ---------------------------------------------------------------- (c)
plain_nothing_ours "$OUT/ours.log"; expect "(c) nothing of ours before" "$?" 0
expect "(c) a global set" "$(sc SC 'set ^Contrast.Probe=1 write !,"CHECK ",$data(^Contrast.Probe),!')" "CHECK 1"
plain_nothing_ours "$OUT/ours.log"; expect "(c) nothing of ours with the global there" "$?" 1
expect "(c) what it names" "$(tail -1 "$OUT/ours.log" | tr -d '\r')" "of ours: global ^Contrast.Probe in SC"
sc SC 'kill ^Contrast.Probe' >/dev/null
expect "(c) a class saved" \
  "$(sc SC 'set c=##class(%Dictionary.ClassDefinition).%New() set c.Name="Contrast.Probe", s=c.%Save() write !,"CHECK ",+s,!')" "CHECK 1"
plain_nothing_ours "$OUT/ours.log"; expect "(c) nothing of ours with the class there" "$?" 1
expect "(c) what it names" "$(tail -1 "$OUT/ours.log" | tr -d '\r')" "of ours: 1 Contrast.* classes in SC"
expect "(c) the class removed" \
  "$(sc SC 'set s=##class(%Dictionary.ClassDefinition).%DeleteId("Contrast.Probe") write !,"CHECK ",+s,!')" "CHECK 1"
plain_nothing_ours "$OUT/ours.log"; expect "(c) nothing of ours with both removed" "$?" 0

# ---------------------------------------------------------------- (d)
plain_data "$OUT/data.log"; expect "(d) the dataset loaded as F8 loads it" "$?" 0
plain_counts "$OUT/counts.log" loaded; expect "(d) the counts of F8" "$?" 0
plain_counts "$OUT/counts.log" empty; expect "(d) the empty counts on a loaded instance" "$?" 1
stack_down "$OUT/fixture-plain-empty.down.log"

finish
