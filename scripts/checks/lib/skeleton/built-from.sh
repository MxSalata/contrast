#!/usr/bin/env bash
# The check of what an image records it was built from. Run from a checkout:
#   bash scripts/checks/lib/skeleton/built-from.sh            (a) only: bash and coreutils, no Docker
#   bash scripts/checks/lib/skeleton/built-from.sh --images   (a) and (b): Docker, Compose and git as well
#  (a) first-start.sh --built-from, which the Dockerfile runs, over .git folders made here as git writes them: the commit
#      HEAD names through a loose ref, a packed ref or a detached HEAD; the tag that names it (packed, plain or annotated
#      through its peeled line; loose, when it holds the commit; the highest version of several; a loose file that names
#      another commit wins over a packed line); null for each value it cannot read (no .git folder, a worktree's .git
#      file, a branch with no commit yet, a loose annotated tag); the build arguments winning over the checkout, written
#      small; an argument that is neither a commit id nor a tag's name stopping it with a line that says so. Then, when git
#      is here, the same over a real repository after git pack-refs.
#  (b) The contrast image built by docker compose build three ways: from a clone of this tree's commit, it records that
#      commit and the tag that names it, if any; from the same clone with CONTRAST_BUILD_COMMIT and CONTRAST_BUILD_TAG in .env, it records those;
#      from a git archive of the commit (no .git folder), it records none. The image built from the clone holds nothing of
#      .git under /opt/contrast or /tmp, where the build put its files and mounted the checkout. The image
#      stays, as the Compose check's do, for the next run.
# The images are built under the Compose project COMPOSE_PROJECT_NAME (or a fresh name), with CONTRAST_CHECKS_COMPOSE_EXTRA
# laid over the file when it names one (for example one that gives the images other names).
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
SCRIPT=$ROOT/scripts/first-start.sh
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}

WORK=$(mktemp -d)
cleanup() { rm -rf -- "${WORK:?}"; }
trap cleanup EXIT

C1=442ce0cb25a9a43fecf58c593fad82a0086a7901
C2=0b50ea0f00000000000000000000000000000000
T1=1111111111111111111111111111111111111111

# A checkout named $1 under the work folder, with a .git folder holding HEAD $2; prints its path.
checkout() { mkdir -p "$WORK/$1/.git/refs/heads" "$WORK/$1/.git/refs/tags"; printf '%s\n' "$2" >"$WORK/$1/.git/HEAD"; echo "$WORK/$1"; }
built() { env -u CONTRAST_BUILD_COMMIT -u CONTRAST_BUILD_TAG bash "$SCRIPT" --built-from "$1"; }

# ---------------------------------------------------------------- (a)
d=$(checkout loose "ref: refs/heads/main"); echo "$C1" >"$d/.git/refs/heads/main"
expect "(a) a branch's loose ref, no tag" "$(built "$d")" "{\"commit\": \"$C1\", \"tag\": null}"

d=$(checkout packed "ref: refs/heads/main")
printf '# pack-refs with: peeled fully-peeled sorted \n%s refs/heads/main\n%s refs/tags/v1.0.0\n' "$C1" "$C1" >"$d/.git/packed-refs"
expect "(a) a packed ref and a packed plain tag" "$(built "$d")" "{\"commit\": \"$C1\", \"tag\": \"v1.0.0\"}"

d=$(checkout annotated "ref: refs/heads/main")
printf '# pack-refs with: peeled fully-peeled sorted \n%s refs/heads/main\n%s refs/tags/v0.9.0\n%s refs/tags/v1.0.0\n^%s\n' \
  "$C1" "$C2" "$T1" "$C1" >"$d/.git/packed-refs"
expect "(a) a packed annotated tag, through its peeled line; a tag of another commit left out" "$(built "$d")" \
  "{\"commit\": \"$C1\", \"tag\": \"v1.0.0\"}"

d=$(checkout loose-annotated "ref: refs/heads/main"); echo "$C1" >"$d/.git/refs/heads/main"; echo "$T1" >"$d/.git/refs/tags/v1.0.0"
expect "(a) a loose annotated tag cannot be followed: no tag, never a guess" "$(built "$d")" "{\"commit\": \"$C1\", \"tag\": null}"

d=$(checkout several "$C1"); mkdir -p "$d/.git/refs/tags/release"
for t in v1.0.9 v1.0.10 release/v1.0.2; do echo "$C1" >"$d/.git/refs/tags/$t"; done
printf '%s refs/tags/v1.0.1\n' "$C1" >"$d/.git/packed-refs"
expect "(a) a detached HEAD, and the highest version of four tags" "$(built "$d")" "{\"commit\": \"$C1\", \"tag\": \"v1.0.10\"}"

d=$(checkout stale "ref: refs/heads/main"); echo "$C1" >"$d/.git/refs/heads/main"; echo "$C2" >"$d/.git/refs/tags/v1.0.0"
printf '%s refs/tags/v1.0.0\n' "$C1" >"$d/.git/packed-refs"
expect "(a) a loose tag that names another commit wins over its packed line" "$(built "$d")" "{\"commit\": \"$C1\", \"tag\": null}"

d=$(checkout crlf "ref: refs/heads/main"); printf 'ref: refs/heads/main\r\n' >"$d/.git/HEAD"; printf '%s\r\n' "$C1" >"$d/.git/refs/heads/main"
expect "(a) HEAD and a ref with CRLF endings" "$(built "$d")" "{\"commit\": \"$C1\", \"tag\": null}"

none='{"commit": null, "tag": null}'
d=$(checkout unborn "ref: refs/heads/main")
expect "(a) a branch with no commit yet" "$(built "$d")" "$none"
d=$(checkout outside "ref: refs/../../HEAD"); echo "$C1" >"$WORK/HEAD"
expect "(a) a ref outside refs/ is not followed" "$(built "$d")" "$none"
d=$(checkout junk "not a commit")
expect "(a) a HEAD that is no commit id" "$(built "$d")" "$none"
mkdir -p "$WORK/archive"
expect "(a) a copy with no .git folder (a downloaded archive)" "$(built "$WORK/archive")" "$none"
mkdir -p "$WORK/worktree"; echo "gitdir: /elsewhere/.git/worktrees/x" >"$WORK/worktree/.git"
expect "(a) a worktree, whose .git is a file" "$(built "$WORK/worktree")" "$none"
expect "(a) no folder given" "$(built "")" "$none"

d=$WORK/loose
expect "(a) both build arguments win over the checkout" \
  "$(CONTRAST_BUILD_COMMIT=$C2 CONTRAST_BUILD_TAG=v2.0.0 bash "$SCRIPT" --built-from "$d")" "{\"commit\": \"$C2\", \"tag\": \"v2.0.0\"}"
expect "(a) a commit argument alone, written small, and no tag read from the checkout" \
  "$(CONTRAST_BUILD_COMMIT=442CE0CB bash "$SCRIPT" --built-from "$WORK/packed")" '{"commit": "442ce0cb", "tag": null}'
expect "(a) a tag argument alone" \
  "$(CONTRAST_BUILD_TAG=v1.0.0 bash "$SCRIPT" --built-from "$WORK/archive")" '{"commit": null, "tag": "v1.0.0"}'
for value in not-a-commit 442ce0 "$C1 x"; do
  out=$(CONTRAST_BUILD_COMMIT=$value bash "$SCRIPT" --built-from "$d" 2>&1); rc=$?
  expect "(a) commit argument [$value] stops the build" "$rc $(printf '%s' "$out" | grep -c '^contrast build: CONTRAST_BUILD_COMMIT is not a commit id')" "1 1"
done
for value in '-v1' '../v1' 'v1"' 'v 1'; do
  out=$(CONTRAST_BUILD_TAG=$value bash "$SCRIPT" --built-from "$d" 2>&1); rc=$?
  expect "(a) tag argument [$value] stops the build" "$rc $(printf '%s' "$out" | grep -c "^contrast build: CONTRAST_BUILD_TAG is not a tag's name")" "1 1"
done

if command -v git >/dev/null 2>&1; then
  r=$WORK/real
  git init -q -b main "$r" && git -C "$r" -c user.name=check -c user.email=check@example.invalid commit -q --allow-empty -m one
  git -C "$r" -c user.name=check -c user.email=check@example.invalid tag -a v3.1.0 -m three
  head=$(git -C "$r" rev-parse HEAD)
  expect "(a) a real repository: the commit, and its annotated tag cannot be followed while loose" "$(built "$r")" "{\"commit\": \"$head\", \"tag\": null}"
  git -C "$r" pack-refs --all
  expect "(a) a real repository after git pack-refs: the commit and its annotated tag" "$(built "$r")" "{\"commit\": \"$head\", \"tag\": \"v3.1.0\"}"
  git -C "$r" -c user.name=check -c user.email=check@example.invalid commit -q --allow-empty -m two
  expect "(a) a real repository one commit past the tag: the new commit, no tag" "$(built "$r")" "{\"commit\": \"$(git -C "$r" rev-parse HEAD)\", \"tag\": null}"
  git -C "$r" checkout -q --detach v3.1.0
  expect "(a) a real repository with the tag checked out, detached" "$(built "$r")" "{\"commit\": \"$head\", \"tag\": \"v3.1.0\"}"
else
  echo "note  git is not here: the real repository's cases were not run"
fi

# ---------------------------------------------------------------- (b)
if [ "${1:-}" = --images ]; then
  PROJECT=${COMPOSE_PROJECT_NAME:-contrast-checks-built-from-$$}
  EXTRA=${CONTRAST_CHECKS_COMPOSE_EXTRA:-}
  LOG=$WORK/compose.log
  # The image of service contrast as the resolved configuration of the copy $1 names it.
  image_of() {
    (cd "$1" && docker compose -p "$PROJECT" -f docker-compose.yml ${EXTRA:+-f "$EXTRA"} config 2>/dev/null) | awk '
      /^[^ ]/ { top = $0 } top == "services:" && /^  [^ ]/ { svc = $1; sub(/:$/, "", svc) }
      top == "services:" && svc == "contrast" && /^    image: / { v = $2; gsub(/"/, "", v); print v; exit }'
  }
  # The image of service contrast built from the copy $1, and the file it holds.
  record() {
    (cd "$1" && docker compose -p "$PROJECT" -f docker-compose.yml ${EXTRA:+-f "$EXTRA"} build -q contrast) >>"$LOG" 2>&1 || { echo "build failed"; return; }
    docker run --rm --entrypoint cat "$(image_of "$1")" /opt/contrast/built-from.json 2>&1
  }
  commit=$(git -C "$ROOT" rev-parse HEAD)
  git clone -q --no-local "$ROOT" "$WORK/clone" && git -C "$WORK/clone" checkout -q --detach "$commit"
  tag=$(git -C "$ROOT" for-each-ref --format='%(refname:strip=2)%09%(objectname)%09%(*objectname)' refs/tags |
    awk -F '\t' -v c="$commit" '$2 == c || $3 == c { print $1 }' | sort -V | tail -n 1)
  expect "(b) built from a clone: its commit and its tag" "$(record "$WORK/clone")" "{\"commit\": \"$commit\", \"tag\": $([ -n "$tag" ] && printf '"%s"' "$tag" || printf null)}"
  expect "(b) files of .git in the image built from the clone" "$(docker run --rm --entrypoint sh "$(image_of "$WORK/clone")" -c \
    'find /opt/contrast /tmp \( -name HEAD -o -name packed-refs -o -path "*/.git*" -o -path "/tmp/contrast-checkout/*" \) 2>/dev/null | wc -l')" 0
  printf 'CONTRAST_BUILD_COMMIT=%s\nCONTRAST_BUILD_TAG=v9.9.9\n' "$C2" >"$WORK/clone/.env"
  expect "(b) built from the clone with both in .env: those" "$(record "$WORK/clone")" "{\"commit\": \"$C2\", \"tag\": \"v9.9.9\"}"
  mkdir -p "$WORK/archive-copy" && git -C "$ROOT" archive "$commit" | tar -x -C "$WORK/archive-copy"
  expect "(b) built from a git archive, no .git folder: none" "$(record "$WORK/archive-copy")" "$none"
  [ "$FAILS" -eq 0 ] || tail -15 "$LOG"
fi

echo "$((STEPS - FAILS)) of $STEPS steps passed"
[ "$FAILS" -eq 0 ]
