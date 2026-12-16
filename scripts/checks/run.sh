#!/usr/bin/env bash
# The one command for every check of the list of acceptance checks.
#
#   ./scripts/checks/run.sh [options] <target>...
#
# Targets:
#   AC-n | G-n | J-n | S-n    an id; a split check runs its parts, a gate line the checks it stands on
#   AC-n.k                    one part of a split check
#   T-ACn                     a timing limit
#   gate                      the submission gate: every gate line of the table, G-1 to G-38
#   regression                the regression suite
#   --due YYYY-MM-DD          everything due by that date: ids, parts, gate and slice lines, timing ids
# Options:
#   --profile NAME            the fallback switches to run under (scripts/checks/lib/profiles.tsv)
#   --manifest FILE           the release manifest, for the lines by hand (G-29, G-30, G-35, AC-61 and the J checks)
#   --list                    print what would run, one id per line, and run nothing
#   -h, --help                this text
#
# Each id reports "not built", "failing" or "passing". Evidence goes to evidence/<id>/ and the status of every id to
# evidence/STATUS.md. A gate, regression or dated run also runs the integrity test on every fixture whose stage code is
# done, after the last test on it, and ends with one line "integrity passing", "failing", "not built" or "not run",
# naming the fixtures (evidence/integrity/). Exit 0 when everything that ran passed, 1 otherwise (an integrity line
# that is failing or not built too), 2 on a usage error or an unknown id. At its start a run names the fixture projects
# an earlier run left on this Docker under the same prefix, and leaves them be; interrupted (Ctrl-C or a TERM signal),
# it removes the fixtures it made and exits 130 or 143.
# While it runs it prints one line with the time as each fixture starts and one when that fixture is up, so a long
# start reads as work under way. Every start builds the images the Compose file names, under those names, and a run
# leaves them where they are when it ends: it removes only the images it built that the Compose file gives no name.

set -u
CHECKS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
for f in common exists manifest pytest stack instance fixtures route jobs timing profile status; do
  # shellcheck source=/dev/null
  . "$CHECKS_DIR/lib/$f.sh"
done
[ -f "$TABLE" ] || die "no id table at $TABLE"

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; }

TARGETS=() LIST=0 PROFILE="" MANIFEST=""
while [ $# -gt 0 ]; do
  case $1 in
    -h|--help) usage; exit 0 ;;
    --list) LIST=1 ;;
    --profile) [ $# -ge 2 ] || die "--profile needs a name"; PROFILE=$2; shift ;;
    --manifest) [ $# -ge 2 ] || die "--manifest needs a file"; MANIFEST=$2; shift ;;
    --due) [ $# -ge 2 ] || die "--due needs a date"
           [[ $2 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "--due takes YYYY-MM-DD, not $2"
           TARGETS+=("due:$2"); shift ;;
    -*) die "unknown option $1 (see --help)" ;;
    due:*) die "unknown id $1 (a due date goes with --due)" ;;
    *) TARGETS+=("$1") ;;
  esac
  shift
done
[ ${#TARGETS[@]} -gt 0 ] || { usage >&2; exit 2; }
[ -n "$PROFILE" ] || PROFILE=$(profile_default)
profile_known "$PROFILE" || die "unknown profile $PROFILE"
[ -z "$MANIFEST" ] || [ -f "$MANIFEST" ] || die "no manifest at $MANIFEST"
export MANIFEST

# The ids a target selects, in table order.
select_target() {
  case $1 in
    gate) awk -F'\t' '$1 == "id" && $2 ~ /^G-/ { print $2 }' "$TABLE" ;;
    regression)
      awk -F'\t' '
        $1 == "id" && $3 == "regression" { print $2; whole[$2] = 1; next }
        $1 == "part" && $3 == "regression" { p = $2; sub(/\.[0-9]+$/, "", p); if (!(p in whole)) print $2; next }
        $1 == "time" && $3 == "regression" { print $2 }' "$TABLE" ;;
    due:*)
      awk -F'\t' -v d="${1#due:}" '
        ($1 == "id" && $4 != "parts" || $1 == "part" || $1 == "time") && $4 <= d { print $2 }' "$TABLE" ;;
    *) is_known "$1" || { say "run.sh: unknown id $1"; return 2; }
       printf '%s\n' "$1" ;;
  esac
}

SELECTED=()
INTEGRITY_RUN=""
for t in "${TARGETS[@]}"; do
  case $t in gate|regression|due:*) INTEGRITY_RUN=1 ;; esac
  out=$(select_target "$t") || exit 2
  while read -r u; do
    [ -n "$u" ] || continue
    case " ${SELECTED[*]-} " in *" $u "*) ;; *) SELECTED+=("$u") ;; esac
  done <<<"$out"
done

if [ "$LIST" = 1 ]; then
  printf '%s\n' "${SELECTED[@]-}"
  exit 0
fi

mkdir -p "$EVIDENCE"
# Each unit runs in the background and is waited for, so an interrupt reaches this shell at once; the trap stops the
# unit and removes every fixture project this run still has up.
STACK_LIVE_FILE=$(mktemp) UNIT_OUT=$(mktemp) UNIT_PID=""
export STACK_LIVE_FILE
stop_tree() { local c; for c in $(pgrep -P "$1" 2>/dev/null); do stop_tree "$c"; done; kill -TERM "$1" 2>/dev/null; }
interrupted() {
  trap - INT TERM
  say "run.sh: interrupted; removing the fixtures this run made"
  [ -z "$UNIT_PID" ] || { stop_tree "$UNIT_PID"; wait "$UNIT_PID" 2>/dev/null; }
  stack_remove_live
  rm -f -- "$STACK_LIVE_FILE" "$UNIT_OUT"
  exit "$1"
}
trap 'interrupted 130' INT
trap 'interrupted 143' TERM
trap 'rm -f -- "$STACK_LIVE_FILE" "$UNIT_OUT"' EXIT
left=$(stack_leftovers)
[ -z "$left" ] || say "run.sh: fixture projects an earlier run left under the prefix $STACK_PREFIX, not removed (a run may still be using them): $(printf '%s\n' "$left" | paste -sd' ' -); remove one with docker compose -p <name> down -v"
RUN_AT=$(stamp)
RUN_ID="$RUN_AT-$$-$RANDOM"
RUN_COMMIT=$(tree_commit)
say "run.sh: profile $PROFILE, $(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo 'no commit'), $RUN_AT"
rc=0
for u in "${SELECTED[@]}"; do
  eval_unit "$u" >"$UNIT_OUT" </dev/null & UNIT_PID=$!
  wait "$UNIT_PID"; UNIT_PID=""
  s=$(cat "$UNIT_OUT")
  # A run reports only these three; anything else is a fault of the harness and counts as failing.
  case $s in passing|failing|"not built") ;; *) say "run.sh: $u gave an unexpected status [$s]"; s=failing ;; esac
  printf '%-8s %s\n' "$u" "$s"
  [ "$s" = passing ] || rc=1
done
if [ -n "$INTEGRITY_RUN" ]; then
  line=$(integrity_line)
  mkdir -p "$EVIDENCE/integrity"
  printf '%s\t%s\t%s\n' "$line" "$RUN_AT" "$RUN_COMMIT" >"$EVIDENCE/integrity/line"
  printf '%s\n' "$line"
  case $line in "integrity passing"*|"integrity not run"*) ;; *) rc=1 ;; esac
fi
write_status
say "run.sh: evidence/STATUS.md written"
exit $rc
