#!/usr/bin/env bash
# The check of the report's SQL port and its read-only account. Run from a checkout on a Linux machine with Docker,
# Compose and python3:
#   bash scripts/checks/lib/skeleton/report-port.sh
#  (a) The configuration, read with no .env: docker-compose.yml alone publishes exactly one port, the gateway's
#      127.0.0.1:8080, and passes the instance no report password; with docker-compose.report.yml added, the instance
#      also publishes its SQL port 1972 on 127.0.0.1:1972 and is passed CONTRAST_REPORT_PASSWORD; CONTRAST_SQL_BIND_ADDRESS
#      and CONTRAST_SQL_PORT move that port and nothing else.
#  (b) A default start: only the gateway publishes a port, and the instance has no report account.
#  (c) The same instance started again with docker-compose.report.yml and a password made for this run: the instance
#      publishes its SQL port on 127.0.0.1 at CONTRAST_CHECKS_SQL_PORT, the account exists, and from outside the
#      container, through that port, with the InterSystems JDBC driver of the product image (a report tool's driver
#      signs in the same way), the account signs in and reads both views, as many rows as the instance holds, and is
#      refused: a product table, a table of Contrast, a cube's listing table, an insert, an update and a delete in a
#      view, a procedure of the product, of Contrast and of the system, and a new table.
#  (d) Started again with docker-compose.report.yml and no password: the account no longer exists and its sign-in is
#      refused, while the port stays published.
# The stack runs as its own Compose project (COMPOSE_PROJECT_NAME, or a fresh name) with the gateway on
# CONTRAST_CHECKS_PORT (18080) and the SQL port on CONTRAST_CHECKS_SQL_PORT (11972), and is removed with its volumes at
# the end, also after a failure. On a machine that other stacks share, CONTRAST_CHECKS_COMPOSE_EXTRA names a Compose file
# laid over ours (for example one that gives the images other names). The password is random, made here, and never
# printed. Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then bad "Docker is not here or not running"; finish; fi
docker compose version >/dev/null 2>&1 || { bad "docker compose is not here"; finish; }
command -v python3 >/dev/null 2>&1 || { bad "python3 is not here"; finish; }

PROJECT=${COMPOSE_PROJECT_NAME:-contrast-checks-report-$$}
WEB_PORT=${CONTRAST_CHECKS_PORT:-18080}
SQL_PORT=${CONTRAST_CHECKS_SQL_PORT:-11972}
EXTRA=${CONTRAST_CHECKS_COMPOSE_EXTRA:-}
WORK=$(mktemp -d)
LOG="$WORK/compose.log"
# Every setting these steps read is given here, so a setting of the caller's shell changes nothing.
unset CONTRAST_SQL_BIND_ADDRESS CONTRAST_SQL_PORT CONTRAST_REPORT_PASSWORD CONTRAST_WEB_PORT CONTRAST_BIND_ADDRESS
PASSWORD=$(od -An -N18 -tx1 /dev/urandom | tr -d ' \n')

# compose [report] ARGS...: the project's files, with docker-compose.report.yml after the first when "report" leads.
compose() {
  local files=(-f "$ROOT/docker-compose.yml")
  if [ "${1:-}" = report ]; then files+=(-f "$ROOT/docker-compose.report.yml"); shift; fi
  docker compose -p "$PROJECT" --env-file /dev/null "${files[@]}" ${EXTRA:+-f "$EXTRA"} "$@"
}
cleanup() {
  docker rm -f "$PROJECT-client" >>"$LOG" 2>&1
  compose report down -v --remove-orphans >>"$LOG" 2>&1
  if [ "$FAILS" -gt 0 ] && [ -s "$LOG" ]; then echo "last lines of the Compose log:"; tail -15 "$LOG"; fi
  rm -rf -- "${WORK:?}"
}
trap cleanup EXIT
echo "project $PROJECT, gateway on port $WEB_PORT, SQL port $SQL_PORT"

# config_ports [report]: each service's published ports and whether the instance is passed the report password, from
# the resolved configuration, one line "service host_ip:published->target/protocol ..." each, sorted.
config_ports() {
  compose "$@" config --format json 2>>"$LOG" | python3 -I -c '
import json, sys
services = json.load(sys.stdin)["services"]
for name in sorted(services):
    ports = ["%s:%s->%s/%s" % (p.get("host_ip", ""), p.get("published", ""), p.get("target", ""), p.get("protocol", "tcp"))
             for p in services[name].get("ports") or []]
    print(name, " ".join(sorted(ports)) or "-")
env = services["contrast"].get("environment") or {}
print("password", "passed" if "CONTRAST_REPORT_PASSWORD" in env else "not passed")'
}

# ---------------------------------------------------------------- (a)
base=$(config_ports)
expect "(a) the default configuration's published ports" "$(grep -v '^password' <<<"$base" | grep -v ' -$' | tr '\n' ';')" \
  "gateway 127.0.0.1:8080->80/tcp;"
expect "(a) the default configuration passes the instance" "$(grep '^password' <<<"$base")" "password not passed"
report=$(config_ports report)
expect "(a) with the report's file, the published ports" "$(grep -v '^password' <<<"$report" | grep -v ' -$' | tr '\n' ';')" \
  "contrast 127.0.0.1:1972->1972/tcp;gateway 127.0.0.1:8080->80/tcp;"
expect "(a) with the report's file, the instance is passed" "$(grep '^password' <<<"$report")" "password passed"
moved=$(CONTRAST_SQL_BIND_ADDRESS=0.0.0.0 CONTRAST_SQL_PORT=21972 config_ports report)
expect "(a) CONTRAST_SQL_BIND_ADDRESS and CONTRAST_SQL_PORT move the SQL port alone" \
  "$(grep -v '^password' <<<"$moved" | grep -v ' -$' | tr '\n' ';')" "contrast 0.0.0.0:21972->1972/tcp;gateway 127.0.0.1:8080->80/tcp;"

# published SERVICE: the ports the running container publishes, as host_ip:port->port/protocol.
published() {
  docker inspect -f '{{range $p, $b := .NetworkSettings.Ports}}{{range $b}}{{.HostIp}}:{{.HostPort}}->{{$p}} {{end}}{{end}}' \
    "$(compose ps -q "$1" 2>/dev/null | head -1)" 2>/dev/null | sed 's/ $//'
}
# account: 1 when the instance holds the report account, 0 when not, as the instance itself answers.
account() {
  compose exec -T contrast iris session IRIS -U SC 2>>"$LOG" <<'OS' | grep -o 'ACCOUNT [01]' | tail -1 | cut -d' ' -f2
 write !,"ACCOUNT ",##class(Contrast.Report.Account).Exists(),! halt
OS
}
# scalar SQL: one value the instance answers as its owner, for a count to compare with.
scalar() {
  printf ' set rs=##class(%%SQL.Statement).%%ExecDirect(,"%s") write !,"VALUE ",$select(rs.%%Next():rs.%%GetData(1),1:""),! halt\n' "$1" |
    compose exec -T contrast iris session IRIS -U SC 2>>"$LOG" | grep -o 'VALUE .*' | tail -1 | cut -d' ' -f2
}
# client STATEMENT...: the JDBC client of report/Client.java in a container of our product image, on the host's
# network, signed in as the report account with the password in REPORT_PASSWORD.
client() {
  local image
  image=$(compose config --format json 2>>"$LOG" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["services"]["contrast"]["image"])')
  docker run --rm -i --name "$PROJECT-client" --network host --entrypoint sh -e REPORT_USER=contrast_report \
    -e REPORT_PASSWORD "$image" -c 'cat > /tmp/Client.java && exec java -cp "/usr/irissys/dev/java/lib/1.8/*" /tmp/Client.java "$@"' \
    client 127.0.0.1 "$SQL_PORT" SC "$@" <"$HERE/report/Client.java" 2>>"$LOG"
}
# up [report] WHAT: starts the project and waits for it; a start that fails ends the check.
up() {
  local what=${*: -1}
  if CONTRAST_WEB_PORT=$WEB_PORT CONTRAST_SQL_PORT=$SQL_PORT compose "${@:1:$#-1}" up -d --wait >>"$LOG" 2>&1; then ok "$what"
  else bad "$what"; finish; fi
}

# ---------------------------------------------------------------- (b)
up "(b) a default start is up"
expect "(b) ports published by contrast" "$(published contrast)" ""
expect "(b) ports published by gateway" "$(published gateway)" "127.0.0.1:$WEB_PORT->80/tcp"
expect "(b) the report account" "$(account)" "0"

# ---------------------------------------------------------------- (c)
export CONTRAST_REPORT_PASSWORD=$PASSWORD
up report "(c) started again with the report's file and a password"
expect "(c) ports published by contrast" "$(published contrast)" "127.0.0.1:$SQL_PORT->1972/tcp"
expect "(c) ports published by gateway" "$(published gateway)" "127.0.0.1:$WEB_PORT->80/tcp"
expect "(c) the report account" "$(account)" "1"
lines=$(scalar "SELECT COUNT(*) FROM Contrast_Report.OutstandingShipments")
suppliers=$(scalar "SELECT COUNT(*) FROM Contrast_Report.Suppliers")
[ "${lines:-0}" -gt 0 ] && ok "(c) the instance holds $lines outstanding shipment lines and $suppliers suppliers" ||
  bad "(c) the instance holds no outstanding shipment line"
export REPORT_PASSWORD=$PASSWORD
answers=$(client \
  "shipments=SELECT * FROM Contrast_Report.OutstandingShipments" \
  "suppliers=SELECT * FROM Contrast_Report.Suppliers" \
  "product-table=SELECT * FROM SC_Data.SupplyShipment" \
  "contrast-table=SELECT * FROM Contrast_Data.Workspace" \
  "cube-listing=SELECT * FROM Contrast_Cube_DecisionProduct.Listing" \
  "insert=INSERT INTO Contrast_Report.OutstandingShipments (supplierId) VALUES ('x')" \
  "update=UPDATE Contrast_Report.Suppliers SET supplierName = 'x'" \
  "delete=DELETE FROM Contrast_Report.Suppliers" \
  "product-procedure=CALL SC_Data.Supplier_Extent()" \
  "contrast-procedure=CALL Contrast_Data.Workspace_Extent()" \
  "system-procedure=CALL %Library.File_DriveList()" \
  "new-table=CREATE TABLE Contrast_Report.Extra (a INT)")
expect "(c) the account signs in through the published port" "$(grep -c '^signin allowed' <<<"$answers")" "1"
expect "(c) it reads the shipments view" "$(grep '^allowed shipments ' <<<"$answers")" "allowed shipments $lines"
expect "(c) it reads the suppliers view" "$(grep '^allowed suppliers ' <<<"$answers")" "allowed suppliers $suppliers"
for label in product-table contrast-table cube-listing insert update delete product-procedure contrast-procedure \
             system-procedure new-table; do
  got=$(grep -E "^(allowed|refused) $label( |$)" <<<"$answers")
  case $got in
    "refused $label "*) ok "(c) refused: $label (code ${got##* })" ;;
    *) bad "(c) $label: got [${got:-no answer}], want refused" ;;
  esac
done
expect "(c) nothing else was allowed" "$(grep '^allowed' <<<"$answers" | grep -cv '^allowed \(shipments\|suppliers\) ')" "0"

# ---------------------------------------------------------------- (d)
export CONTRAST_REPORT_PASSWORD=
up report "(d) started again with the report's file and no password"
expect "(d) the report account" "$(account)" "0"
expect "(d) ports published by contrast" "$(published contrast)" "127.0.0.1:$SQL_PORT->1972/tcp"
expect "(d) the old password signs in" "$(client "shipments=SELECT * FROM Contrast_Report.OutstandingShipments" | cut -d' ' -f1-2)" \
  "signin refused"

finish
