#!/bin/sh
# Starts the web gateway once the instance has given the gateway's account its own password.
# At first start the instance sets a generated password on CSPSystem and writes it to the shared volume; this script
# waits for that file, adds the password to a private copy of CSP.ini and hands over to the gateway's own entrypoint.
# The password is read from the file only: it is never an argument, an environment variable or a log line.
set -eu
SECRET=/gateway-secret/csp-password
WAIT=300
INI=/opt/contrast-gateway/CSP.ini
RUN_INI=/tmp/contrast-gateway-CSP.ini

# The file counts as written once it is not empty and its size has stayed the same over one poll, so a write still under
# way is never read as the password.
WHERE="the instance's first-start progress is in: docker compose logs contrast"
size_of() { if [ -s "$SECRET" ]; then wc -c <"$SECRET" | tr -d ' '; else echo 0; fi; }
waited=0 told="" last=$(size_of)
while :; do
  sleep 2
  waited=$((waited + 2))
  now=$(size_of)
  if [ "$now" -gt 0 ] && [ "$now" = "$last" ]; then break; fi
  if [ "$now" -eq 0 ] && [ -z "$told" ]; then
    echo "contrast gateway: waiting for the gateway account's password from the instance ($WHERE)"
    told=yes
  fi
  if [ "$waited" -ge "$WAIT" ]; then
    echo "contrast gateway: no password at $SECRET after ${WAIT}s; exiting so that Compose starts the gateway again ($WHERE)" >&2
    exit 1
  fi
  last=$now
done

umask 077
rm -f "$RUN_INI"
# The password goes on the line after the account's user name, in the one server section that names a user.
awk -v f="$SECRET" '
  { print }
  /^Username=/ { getline pw < f; sub(/\r$/, "", pw); print "Password=" pw }
' "$INI" >"$RUN_INI"
echo "contrast gateway: password found; starting the gateway"
export ISC_CSP_INI_FILE="$RUN_INI"
exec /startWebGateway "$@"
