#!/usr/bin/env bash
# Job reference: the answer sheet in the repository is the reviewed one, and data/dataset/ is the supplied dataset byte
# for byte, as the fetcher downloads it. Runs the reference calculation over data/dataset/ into a fresh folder, then compares the MD5 of every file
# it wrote, and of the committed tests/reference/board.json and extras.json, with the pinned values. extras.json records
# the MD5 of each dataset file, so a dataset file changed by a single byte (a line ending, say) fails its compare.
# Run from the repository root: bash scripts/checks/lib/jobs/reference.sh. Exit 0 when every MD5 matches.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../../../.."

# The pinned MD5 of each file the calculation writes.
declare -A PINNED=(
  [board.json]=70886dd9fd0f32c6583973cb3397f503
  [extras.json]=1fa0e2cb184a966a4a5830d1d7155b2a
)

OUT=$(mktemp -d)
trap 'rm -rf -- "${OUT:?}"' EXIT
FAILS=0
ok()  { printf 'ok    %s\n' "$*"; }
bad() { FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }

python3 --version
# The repository does not carry the contest's data files: the fetcher puts them in data/dataset, downloading only what
# is missing or differs from data/dataset/SHA256SUMS.
# shellcheck source=/dev/null
. scripts/checks/lib/common.sh
dataset_ready /dev/stdout || { echo "reference: the contest's data files could not be put in data/dataset"; exit 1; }
python3 -I tests/reference/allocation.py data/dataset --out "$OUT"

# Every file written has a pinned value, and every pinned file was written.
for f in "$OUT"/*; do
  [ -e "$f" ] || continue
  name=${f##*/}
  [ -n "${PINNED[$name]:-}" ] || bad "the calculation wrote $name, which has no pinned MD5"
done
for name in $(printf '%s\n' "${!PINNED[@]}" | sort); do
  for where in "$OUT" tests/reference; do
    if [ "$where" = "$OUT" ]; then label=written; else label=committed; fi
    if [ ! -f "$where/$name" ]; then bad "$label $name: missing"; continue; fi
    got=$(md5sum "$where/$name" | cut -d' ' -f1)
    if [ "$got" = "${PINNED[$name]}" ]; then ok "$label $name $got"
    else bad "$label $name: MD5 $got, pinned ${PINNED[$name]}"; fi
  done
done

if [ "$FAILS" -gt 0 ]; then echo "reference: $FAILS failed"; exit 1; fi
echo "reference: every MD5 matches"
