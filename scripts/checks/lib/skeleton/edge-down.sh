#!/usr/bin/env bash
# The check of the edge's answers when the gateway does not answer (config/edge/contrast.conf, locations @contrast_down
# and /contrast-edge-down-page), and of its answer to a client whose address it cannot read (/contrast-edge-untraced).
# Run from a checkout on a machine with Docker:
#   bash scripts/checks/lib/skeleton/edge-down.sh
# On a network of its own it starts the edge as F10 starts it (the nginx image edge-compose.yml names, with
# config/edge/contrast.conf inside the host's lines of edge-f10.conf) in front of a stand-in gateway: a container
# under the gateway's name on which nothing listens, so every request the edge passes on is refused. A client container
# on the same network then asks the edge, and each answer must be 503 with each of the four security headers the edge
# sends on every answer, once and with its value, and:
#   the page's own address (/contrast/, /contrast/index.html): the small page that reloads itself every 30 seconds,
#     as HTML, with Retry-After: 30 and Cache-Control: no-store, exactly as written below;
#   the same address with ?reload=off: the same page without the reload, exactly as written below;
#   a file of the page (a script, a style) and the API: the plain sentence "The demo is not answering just now: try
#     again in a minute." alone, as plain text, with Retry-After: 30 and Cache-Control: no-store, and no reload.
# The browser's icon at the root answers 302 to the page's icon, /contrast/favicon.svg, whatever the gateway does.
# The edge's limits of their own, per address: the routes that work a plan out (the packs read, the plan refresh, the
# release and receipt previews) share one, making a workspace has a stricter one, and the API's other routes count
# under neither; a request over a limit answers 429 with the edge's line.
# A second edge reads the same files with the host's lines of a demo behind a tunnel (every address is the
# connector's), so a client that connects to it directly is one whose address the edge cannot read: the page's address
# and the API each answer that answer's own sentence as plain text, with no reload, whether or not the gateway answers.
# Every container and the network are named CONTRAST_CHECKS_PREFIX (contrast-checks) followed by -edge-down, and are
# removed when the check ends, also on a failure or an interrupt. Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
LIB=$(cd "$HERE/.." && pwd)
NAME=${CONTRAST_CHECKS_PREFIX:-contrast-checks}-edge-down
FAILS=0 STEPS=0
ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
expect() {  # what got want
  if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got [$2], want [$3]"; fi
}
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

docker info >/dev/null 2>&1 || { bad "Docker is not running"; finish; }

WORK=$(mktemp -d)
remove() {
  docker rm -f "$NAME-edge" "$NAME-tunnel" "$NAME-gateway" "$NAME-client" >/dev/null 2>&1
  docker network rm "$NAME" >/dev/null 2>&1
}
cleanup() {
  remove
  rm -rf -- "${WORK:?}"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The edge's image, as F10 runs it.
image=$(awk '/^  edge:$/ { e = 1; next } e && /^    image: / { print $2; exit }' "$LIB/edge-compose.yml")
case "$image" in
  nginx:*@sha256:*) ok "the edge's image is read from edge-compose.yml: ${image%@*}" ;;
  *) bad "the edge's image is not in edge-compose.yml: [$image]"; finish ;;
esac

remove
docker network create "$NAME" >/dev/null || { bad "the network $NAME could not be made"; finish; }
docker run -d --name "$NAME-gateway" --network "$NAME" --network-alias gateway --entrypoint sleep "$image" infinity >/dev/null ||
  { bad "the stand-in gateway did not start"; finish; }
docker run -d --name "$NAME-edge" --network "$NAME" --network-alias edge \
  -v "$ROOT/config/edge/contrast.conf:/etc/nginx/contrast.conf:ro" \
  -v "$LIB/edge-f10.conf:/etc/nginx/conf.d/default.conf:ro" "$image" >/dev/null ||
  { bad "the edge did not start"; finish; }
# The edge of a demo behind a tunnel: every address a request comes from is the connector's, so a client that
# connects directly is one whose address was not replaced.
sed 's/^    default 0;$/    default 1;/' "$LIB/edge-f10.conf" >"$WORK/edge-tunnel.conf"
if grep -q '^    default 1;$' "$WORK/edge-tunnel.conf"; then ok "the tunnel's host lines are edge-f10.conf with every address the connector's"; else
  bad "edge-f10.conf has no line '    default 0;' to change"; finish
fi
chmod 644 "$WORK/edge-tunnel.conf"; chmod 755 "$WORK"
docker run -d --name "$NAME-tunnel" --network "$NAME" --network-alias tunnel \
  -v "$ROOT/config/edge/contrast.conf:/etc/nginx/contrast.conf:ro" \
  -v "$WORK/edge-tunnel.conf:/etc/nginx/conf.d/default.conf:ro" "$image" >/dev/null ||
  { bad "the edge behind a tunnel did not start"; finish; }
docker run -d --name "$NAME-client" --network "$NAME" --entrypoint sleep "$image" infinity >/dev/null ||
  { bad "the client did not start"; finish; }

# Each edge answers once nginx has read its files; a file it refuses stops the container, and its log says why.
for e in edge tunnel; do
  up=""
  for _ in $(seq 30); do
    code=$(docker exec "$NAME-client" curl -s -o /dev/null -m 5 -w '%{http_code}' "http://$e/" 2>/dev/null)
    [ "$code" = 302 ] && { up=1; break; }
    [ "$(docker inspect -f '{{.State.Running}}' "$NAME-$e" 2>/dev/null)" = true ] || break
    sleep 1
  done
  if [ -n "$up" ]; then ok "the $e answers its bare address with 302"; else
    bad "the $e does not answer"; docker logs --tail 5 "$NAME-$e" 2>&1; finish
  fi
done

SENTENCE="The demo is not answering just now: try again in a minute."
UNTRACED="The demo could not read your address, so the request was not passed on."
HEAD_HTML='<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">'
RELOADING="$HEAD_HTML"'<meta http-equiv="refresh" content="30"><title>Contrast is not answering</title></head>
<body><p>The demo is not answering just now: try again in a minute.</p>
<p>This page reloads by itself every 30 seconds.</p>
<p><a href="/contrast/">Reload now</a></p>
<p><a href="/contrast/?reload=off">Stop reloading</a></p></body></html>'
STILL="$HEAD_HTML"'<title>Contrast is not answering</title></head>
<body><p>The demo is not answering just now: try again in a minute.</p>
<p>This page does not reload by itself.</p>
<p><a href="/contrast/?reload=off">Reload now</a></p>
<p><a href="/contrast/">Reload by itself every 30 seconds</a></p></body></html>'
GUARDS=("X-Content-Type-Options: nosniff" "X-Frame-Options: DENY" "Referrer-Policy: same-origin"
  "Content-Security-Policy: frame-ancestors 'none'; base-uri 'none'; object-src 'none'")

# check WHAT HOST PATH TYPE BODY HEADER...: one answer, its status 503, each HEADER (and each of the four the edge
# sends on every answer) once with its value, the body exactly BODY, and whether it reloads (only the page that says so).
check() {
  local what=$1 host=$2 path=$3 type=$4 want=$5 head body h refresh
  shift 5
  docker exec "$NAME-client" curl -s -m 30 -D /tmp/head -o /tmp/body "http://$host$path" >/dev/null 2>&1
  head=$(docker exec "$NAME-client" cat /tmp/head | tr -d '\r')
  body=$(docker exec "$NAME-client" cat /tmp/body)
  expect "$what: the status" "$(printf '%s\n' "$head" | head -1 | awk '{ print $2 }')" 503
  for h in "Content-Type: $type" "${GUARDS[@]}" "$@"; do
    expect "$what: ${h%%:*} once" \
      "$(printf '%s\n' "$head" | grep -ic "^${h%%:*}:") $(printf '%s\n' "$head" | grep -i "^${h%%:*}:" | head -1)" "1 $h"
  done
  expect "$what: the body" "$body" "$want"
  refresh=$(printf '%s' "$body" | grep -c 'http-equiv="refresh"')
  case $want in
    "$RELOADING") expect "$what: reloads by itself" "$refresh" 1 ;;
    *) expect "$what: does not reload by itself" "$refresh" 0 ;;
  esac
}
HTML="text/html; charset=utf-8" TEXT="text/plain; charset=utf-8"
check "GET /contrast/ (the page)" edge /contrast/ "$HTML" "$RELOADING" "Retry-After: 30" "Cache-Control: no-store"
check "GET /contrast/index.html (the page by its file)" edge /contrast/index.html "$HTML" "$RELOADING" "Retry-After: 30" "Cache-Control: no-store"
check "GET /contrast/?reload=off (the page, not reloading)" edge "/contrast/?reload=off" "$HTML" "$STILL" "Retry-After: 30" "Cache-Control: no-store"
check "GET /contrast/assets/index.js (a script of the page)" edge /contrast/assets/index.js "$TEXT" "$SENTENCE" "Retry-After: 30" "Cache-Control: no-store"
check "GET /contrast/assets/index.css (a style of the page)" edge /contrast/assets/index.css "$TEXT" "$SENTENCE" "Retry-After: 30" "Cache-Control: no-store"
check "GET /contrast/api/v1/health/live (the API)" edge /contrast/api/v1/health/live "$TEXT" "$SENTENCE" "Retry-After: 30" "Cache-Control: no-store"
check "GET /contrast/ from an address the edge cannot read" tunnel /contrast/ "$TEXT" "$UNTRACED"
check "GET /contrast/api/v1/health/live from an address the edge cannot read" tunnel /contrast/api/v1/health/live "$TEXT" "$UNTRACED"

# The browser's icon at the root, which a browser asks for by itself, is the edge's own answer whether or not the
# gateway answers: a relative redirect to the page's icon.
icon=$(docker exec "$NAME-client" curl -s -m 10 -D - -o /dev/null "http://edge/favicon.ico" 2>/dev/null | tr -d '\r')
expect "GET /favicon.ico (the browser's icon at the root)" \
  "$(printf '%s\n' "$icon" | head -1 | awk '{ print $2 }') $(printf '%s\n' "$icon" | sed -n 's/^[Ll]ocation: //p')" "302 /contrast/favicon.svg"

# The limits of their own, per address. The routes that work a plan out share one (30 a minute, 10 more at once) and
# the route that makes a workspace has a stricter one (10 a minute, 10 more at once); each other route counts only
# against the limit for every request. A request the edge passes on finds no gateway and answers 503; one over a limit
# answers 429 with the edge's line. Each set of requests is sent from the client in one go, so that no more than a
# second passes and a limit gains at most one request back while they are sent.
BUSY="Too many requests from your address: wait a few seconds and try again."
# burst METHOD PATH N, then CHECKS of "METHOD PATH" after it: one line per request, "<status> <method> <path>", and for
# each check also its body.
burst() {
  docker exec "$NAME-client" sh -c '
    m=$1 p=$2 n=$3; shift 3; i=0
    while [ $i -lt $n ]; do echo "$(curl -s -o /dev/null -m 10 -w "%{http_code}" -X "$m" "http://edge$p") $m $p"; i=$((i + 1)); done
    for c in "$@"; do
      set -- $c
      code=$(curl -s -o /tmp/limit-body -m 10 -w "%{http_code}" -X "$1" "http://edge$2")
      echo "$code $1 $2 $(tr -d "\n" < /tmp/limit-body)"
    done' sh "$@"
}
# passed LINES METHOD PATH: how many of the burst's requests were passed on (503) and how many answered 429.
tally() { printf '%s\n' "$1" | awk -v r="$2 $3" '$2 " " $3 == r && NF == 3 { n[$1]++ } END { print n[503] + 0, n[429] + 0 }'; }
# after LINES METHOD PATH: the status and body of a check sent after the burst.
after() { printf '%s\n' "$1" | awk -v r="$2 $3" '$2 " " $3 == r && NF > 3 { $2 = ""; $3 = ""; sub(/   /, " "); print; exit }'; }
within() { if [ "$2" -ge "$3" ] && [ "$2" -le "$4" ]; then ok "$1: $2"; else bad "$1: got $2, want $3 to $4"; fi; }

sleep 3
lines=$(burst POST /contrast/api/v1/plan/refresh 16 \
  "GET /contrast/api/v1/shortages/se-1-PART001-1/packs" "POST /contrast/api/v1/releases/preview" \
  "POST /contrast/api/v1/receipts/preview" "POST /contrast/api/v1/workspace" "GET /contrast/api/v1/health/live" \
  "GET /contrast/api/v1/shortages/se-1-PART001-1" "POST /contrast/api/v1/plan/refresh-not")
read -r passed busy <<<"$(tally "$lines" POST /contrast/api/v1/plan/refresh)"
within "16 plan refreshes in a row: passed on" "$passed" 11 12
expect "16 plan refreshes in a row: the others answer 429" "$((passed + busy))" 16
expect "then a packs read, by the same limit" "$(after "$lines" GET /contrast/api/v1/shortages/se-1-PART001-1/packs)" "429 $BUSY"
expect "then a release preview, by the same limit" "$(after "$lines" POST /contrast/api/v1/releases/preview | cut -d' ' -f1)" 429
expect "then a receipt preview, by the same limit" "$(after "$lines" POST /contrast/api/v1/receipts/preview | cut -d' ' -f1)" 429
expect "then making a workspace, by a limit of its own" "$(after "$lines" POST /contrast/api/v1/workspace)" "503 $SENTENCE"
expect "then a read of health, by no limit of its own" "$(after "$lines" GET /contrast/api/v1/health/live | cut -d' ' -f1)" 503
expect "then a read of the shortage, by no limit of its own" "$(after "$lines" GET /contrast/api/v1/shortages/se-1-PART001-1 | cut -d' ' -f1)" 503
expect "then a path that only starts like a route that works a plan out" "$(after "$lines" POST /contrast/api/v1/plan/refresh-not | cut -d' ' -f1)" 503

lines=$(burst POST /contrast/api/v1/workspace 14 "GET /contrast/api/v1/workspace" "POST /contrast/api/v1/workspace/reset" \
  "POST /contrast/api/v1/workspace")
read -r passed busy <<<"$(tally "$lines" POST /contrast/api/v1/workspace)"
# One workspace was made above, in the same minute.
within "14 workspaces made in a row: passed on" "$passed" 9 11
expect "14 workspaces made in a row: the others answer 429" "$((passed + busy))" 14
expect "then a read of the workspace, by no limit of its own" "$(after "$lines" GET /contrast/api/v1/workspace | cut -d' ' -f1)" 503
expect "then a reset, by no limit of its own" "$(after "$lines" POST /contrast/api/v1/workspace/reset | cut -d' ' -f1)" 503
expect "then another workspace, over the limit" "$(after "$lines" POST /contrast/api/v1/workspace)" "429 $BUSY"

finish
