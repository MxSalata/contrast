# Shared helpers for ./scripts/checks/run.sh. Sourced, never run.
# Needs: bash, awk, sed, grep, date. Docker and Python 3 only where a step drives a container or reads JSON.

CHECKS_DIR=${CHECKS_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
LIB_DIR="$CHECKS_DIR/lib"
ROOT=${ROOT:-$(cd "$CHECKS_DIR/../.." && pwd)}
TABLE=${TABLE:-$CHECKS_DIR/ids.tsv}
EVIDENCE=${EVIDENCE:-$ROOT/evidence}

# The day a fixture choice is made on (F0 before 7 Dec, F1 from it). CONTRAST_CHECKS_TODAY is for the harness's own check.
TODAY=${CONTRAST_CHECKS_TODAY:-$(date +%F)}

say() { printf '%s\n' "$*" >&2; }
die() { say "run.sh: $*"; exit 2; }
# A progress line with the time of day, so a reader of the terminal can tell a run that is working from one that is
# stuck: "run.sh: 14:02:11 AC-19: starting fixture F1".
progress() { say "run.sh: $(date +%H:%M:%S) $*"; }
stamp() { date -u +%Y-%m-%dT%H:%M:%SZ; }
have() { command -v "$1" >/dev/null 2>&1; }

# Rows of one kind, tab-separated, comments skipped.
rows() { awk -F'\t' -v k="$1" '$1 == k' "$TABLE"; }

# Field N of the id, part or time row of an id.
unit_field() {
  awk -F'\t' -v u="$1" -v n="$2" '($1 == "id" || $1 == "part" || $1 == "time") && $2 == u { print $n; exit }' "$TABLE"
}
unit_row_kind() {
  awk -F'\t' -v u="$1" '($1 == "id" || $1 == "part" || $1 == "time") && $2 == u { print $1; exit }' "$TABLE"
}
is_known() { [ -n "$(unit_row_kind "$1")" ]; }
unit_tier() { unit_field "$1" 3; }
unit_date() { unit_field "$1" 4; }

# The parts of a split check, in table order.
parts_of() { awk -F'\t' -v u="$1" '$1 == "part" && index($2, u ".") == 1 && substr($2, length(u) + 2) ~ /^[0-9]+$/ { print $2 }' "$TABLE"; }
# What a gate line (or S-3) stands on.
stands_of() { awk -F'\t' -v u="$1" '$1 == "stands" && $2 == u { for (i = 3; i <= NF; i++) print $i }' "$TABLE"; }
# The test rows of a unit: fixture<TAB>kind<TAB>name, in order.
tests_of() { awk -F'\t' -v u="$1" 'BEGIN { OFS = "\t" } $1 == "test" && $2 == u { print $3, $4, $5 }' "$TABLE"; }
# Every unit that gets a status: ids without parts, parts, timing ids, in table order.
all_units() {
  awk -F'\t' '
    $1 == "part" { print $2; next }
    $1 == "time" { print $2; next }
    $1 == "id" && $4 != "parts" { print $2 }' "$TABLE"
}
# Every id and part and timing id, for STATUS.md (ids with parts get a line too).
all_rows() { awk -F'\t' '$1 == "id" || $1 == "part" || $1 == "time" { print $2 }' "$TABLE"; }

# A fixture written A~DATE~B is A before DATE and B from it.
fixture_for_today() {
  local f=$1
  case $f in
    *~*~*)
      local a=${f%%~*} rest=${f#*~}
      local d=${rest%%~*} b=${rest#*~}
      if [[ "$TODAY" < "$d" ]]; then printf '%s\n' "$a"; else printf '%s\n' "$b"; fi ;;
    *) printf '%s\n' "$f" ;;
  esac
}

# The commit a measurement or a run is made on. When the tree differs from it (untracked files too), the label is
# "<commit> with changes <state>", where <state> is the first 12 hex digits of a SHA-256 over the diff from the commit
# and the names and contents of the untracked files that are not ignored: the same state gives the same label, and a
# different one a different label.
tree_commit() {
  local c
  c=$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null) || { echo none; return; }
  if [ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]; then echo "$c with changes $(tree_state)"; else echo "$c"; fi
}

tree_state() {
  {
    git -C "$ROOT" diff --binary HEAD 2>/dev/null
    git -C "$ROOT" ls-files --others --exclude-standard -z 2>/dev/null | LC_ALL=C sort -z |
      while IFS= read -r -d '' f; do printf 'untracked %s\0' "$f"; cat -- "$ROOT/$f" 2>/dev/null; printf '\0'; done
  } | sha256sum | cut -c1-12
}

# A safe folder name for an id or a test.
slug() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

# dataset_ready [LOG]: the contest's 17 data files in $ROOT/data/dataset, which the repository does not carry, put there
# once per run by the repository's own fetcher with the host's Python 3. Nothing is downloaded for a file that is there
# and matches data/dataset/SHA256SUMS, so with the files in place no request is made. The fetcher's lines go to LOG
# (standard error when none is given); 1 when a file could not be put in place, its last line saying why. Called by the
# steps that read the files, never when this file is sourced: the self-tests source it and make no request.
DATASET_READY=""
dataset_ready() {
  local log=${1:-/dev/stderr}
  [ -z "$DATASET_READY" ] || return 0
  have python3 || { echo "python3 not found: the contest's data files are put in data/dataset by python/contrast_dataset/fetch.py" >>"$log"; return 1; }
  python3 -I "$ROOT/python/contrast_dataset/fetch.py" "$ROOT/data/dataset" --route hand >>"$log" 2>&1 || return 1
  DATASET_READY=1
}
