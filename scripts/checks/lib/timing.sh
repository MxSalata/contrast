# Timing ids T-AC<n>. A harness step that measures a limit writes the seconds
# to evidence/T-AC<n>/seconds, one line per limit: "<name> <seconds> <hardware> <UTC time> <commit>". A limit runs only
# on the hardware named and on the commit under test: run.sh T-AC<n> reads the newest line of each limit whose hardware is
# one the id table names for it (a CI job sets CONTRAST_CHECKS_HARDWARE="the CI runner") and whose commit is the tree's
# own (the label tree_commit gives, with its spaces as underscores). A limit with no such measurement is not built: a
# line from an earlier commit never stands for this one, also when the step that measures it failed on this commit and
# wrote nothing. Lines from other machines or other commits are counted in the report and not used. Sourced by run.sh.

HARDWARE=${CONTRAST_CHECKS_HARDWARE:-$(uname -n)}

# timing_record T-ACn NAME SECONDS LOG
timing_record() {
  mkdir -p "$EVIDENCE/$1"
  printf '%s %s %s %s %s\n' "$2" "$3" "$(slug "$HARDWARE")" "$(stamp)" "$(tree_commit | tr ' ' '_')" >>"$EVIDENCE/$1/seconds"
  echo "timing $1 $2 ${3}s on $HARDWARE" >>"$4"
}

# run_timing T-ACn LOG: exit 0 when every limit is met, 1 when one is over, 3 when one has no measurement on the
# hardware named and the commit under test.
run_timing() {
  local id=$1 log=$2 rc=0 name limit got named hw slugs="" other cm
  named=$(unit_field "$id" 5)
  cm=$(tree_commit | tr ' ' '_')
  while read -r hw; do [ -n "$hw" ] && slugs+="$(slug "$hw") "; done < <(printf '%s\n' "$named" | sed 's/, /\n/g')
  echo "hardware named: $named; commit under test: $cm; only measurements recorded on both count" >>"$log"
  while IFS=$'\t' read -r _ _ name limit; do
    got=$(awk -v n="$name" -v hs="$slugs" -v cm="$cm" 'BEGIN { split(hs, a, " "); for (i in a) ok[a[i]] = 1 }
      $1 == n && ($3 in ok) && $5 == cm { s = $2; h = $3; t = $4; c = $5 } END { if (s != "") print s, h, t, c }' "$EVIDENCE/$id/seconds" 2>/dev/null)
    if [ -z "$got" ]; then
      other=$(awk -v n="$name" '$1 == n' "$EVIDENCE/$id/seconds" 2>/dev/null | wc -l | tr -d ' ')
      echo "$name: no measurement on the hardware named and this commit (limit ${limit}s; $other from other machines or other commits, not counted)" >>"$log"
      [ $rc = 0 ] && rc=3; continue
    fi
    if awk -v s="${got%% *}" -v l="$limit" 'BEGIN { exit !(s + 0 <= l + 0) }'; then
      echo "$name: ${got%% *}s within ${limit}s (${got#* })" >>"$log"
    else
      echo "$name: ${got%% *}s over ${limit}s (${got#* })" >>"$log"; rc=1
    fi
  done < <(awk -F'\t' -v u="$id" '$1 == "limit" && $2 == u' "$TABLE")
  return $rc
}
