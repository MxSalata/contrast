#!/usr/bin/env bash
# The check of stage ipm's pinned checksum. Run from a checkout on a machine with Docker:
#   bash scripts/checks/lib/skeleton/ipm-pin.sh
# scripts/stages/ipm.script is fed to iris session, as the first-start runner feeds it, in a plain container of the
# pinned product image (nothing of Contrast's in it) that holds the tree's vendor/ and scripts/ at /opt/contrast/app.
#  (a) A wrong value in the container's copy of vendor/ipm/zpm-0.10.10.xml.sha256 (64 zeros): exit 1, the one
#      contrast-detail line naming the installer's SHA-256 and "nothing was loaded", and no class %IPM.Main.
#  (b) The pin as the tree has it, which is the installer's SHA-256: exit 0, the installed line, and %IPM.Main exists.
#  (c) Once more: exit 0 and "package manager 0.10.10 already installed".
# The container is CONTRAST_CHECKS_PREFIX (contrast-checks) followed by -plain, publishes no port, and is removed with
# its volumes when the check ends, also on a failure or an interrupt. CONTRAST_CHECKS_IMAGE names the product image
# (the pinned one).
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
IMAGE=${CONTRAST_CHECKS_IMAGE:-containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3}
NAME=${CONTRAST_CHECKS_PREFIX:-contrast-checks}-plain
APP=/opt/contrast/app
FAILS=0 STEPS=0
ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

command -v sha256sum >/dev/null 2>&1 || { echo "sha256sum is needed"; exit 2; }
docker info >/dev/null 2>&1 || { bad "Docker is not running"; finish; }

WORK=$(mktemp -d)
cleanup() { docker rm -f -v "$NAME" >/dev/null 2>&1; rm -rf -- "${WORK:?}"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

# stage: runs ipm.script in the container; prints the exit code, then the last contrast-detail line.
stage() {
  docker exec -i "$NAME" iris session IRIS <"$ROOT/scripts/stages/ipm.script" >"$WORK/stage.out" 2>&1
  echo "$?"
  tr -d '\r' <"$WORK/stage.out" | grep -a '^contrast-detail: ' | tail -1
}
# ipm_main: 1 when the class %IPM.Main exists in the instance, else 0.
ipm_main() {
  printf ' write !,"CHECK ",##class(%%Dictionary.CompiledClass).%%ExistsId("%%IPM.Main"),!\n halt\n' |
    docker exec -i "$NAME" iris session IRIS -U %SYS 2>&1 | tr -d '\r' | awk '$1 == "CHECK" { print $2 }'
}

installer=$ROOT/vendor/ipm/zpm-0.10.10.xml
digest=$(sha256sum "$installer" | awk '{ print $1 }')
expect "the tree's pin is the installer's SHA-256" \
  "$(awk '{ print tolower($1); exit }' "$installer.sha256")" "$digest"

docker rm -f -v "$NAME" >/dev/null 2>&1
docker run -d --name "$NAME" "$IMAGE" >/dev/null || { bad "the plain container $NAME did not start"; finish; }
up=0
for _ in $(seq 1 90); do
  if printf ' write !,"PLAIN-UP",!\n halt\n' | docker exec -i "$NAME" iris session IRIS -U %SYS 2>/dev/null | grep -q '^PLAIN-UP'; then
    up=1; break
  fi
  sleep 2
done
expect "the plain instance answers in iris session" "$up" 1
[ "$up" = 1 ] || finish
docker exec -u 0 "$NAME" mkdir -p "$APP" &&
  tar -C "$ROOT" -cf - vendor scripts | docker exec -i -u 0 "$NAME" tar -x -C "$APP" &&
  docker exec -u 0 "$NAME" chown -R irisowner:irisowner /opt/contrast
expect "the tree's vendor/ and scripts/ copied to $APP" "$?" 0
expect "no %IPM.Main in the plain instance" "$(ipm_main)" 0

# ---------------------------------------------------------------- (a)
printf '%064d  zpm-0.10.10.xml\n' 0 | docker exec -i "$NAME" sh -c "cat >$APP/vendor/ipm/zpm-0.10.10.xml.sha256"
{ read -r rc; read -r line; } < <(stage)
expect "(a) a wrong pin: exit code" "$rc" 1
expect "(a) a wrong pin: the detail" "$line" \
  "contrast-detail: vendor/ipm/zpm-0.10.10.xml has SHA-256 $digest, not the one pinned in vendor/ipm/zpm-0.10.10.xml.sha256, so nothing was loaded: put both back as the repository has them, then run docker compose build"
expect "(a) a wrong pin: %IPM.Main in the instance" "$(ipm_main)" 0

# ---------------------------------------------------------------- (b)
docker exec -i "$NAME" sh -c "cat >$APP/vendor/ipm/zpm-0.10.10.xml.sha256" <"$installer.sha256"
{ read -r rc; read -r line; } < <(stage)
expect "(b) the right pin: exit code" "$rc" 0
expect "(b) the right pin: the detail" "$line" "contrast-detail: package manager 0.10.10 installed from vendor/ipm"
expect "(b) the right pin: %IPM.Main in the instance" "$(ipm_main)" 1

# ---------------------------------------------------------------- (c)
{ read -r rc; read -r line; } < <(stage)
expect "(c) once more: exit code" "$rc" 0
expect "(c) once more: the detail" "$line" "contrast-detail: package manager 0.10.10 already installed"

finish
