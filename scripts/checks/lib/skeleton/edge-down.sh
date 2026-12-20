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
#   the page's own address (/contrast/, /contrast/index.html): the edge's own page, as HTML, with Retry-After: 30 and
#     Cache-Control: no-store: an HTML document in English whose title, first line and two links are as written below,
#     that reloads itself every 30 seconds and says so, draws Contrast's mark from the paths of web/public/favicon.svg,
#     holds the README's start lines (its first fenced block that starts with git clone, less its comments) as one
#     block of code, links the repository, the first article as the README's row First Article on Developer
#     Community links it, the second article and the listing on Open Exchange, links nothing else, holds no script
#     and fetches nothing, and has a dark style for a reader who asks for one;
#   the same address with ?reload=off: the same page without the reload, its first line and two links as written
#     below and every other byte the same;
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
# The edge's own page: what each copy has of its own, and the rest of the page, which the two share.
TOP='<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">'
TITLE='<title>Contrast: the demo is restarting</title>'
REFRESH='<meta http-equiv="refresh" content="30">'
TRIES='<p class="lead">The demo is restarting. This page tries again by itself every 30 seconds.</p>
<p class="acts"><a href="/contrast/">Try again now</a> <a href="/contrast/?reload=off">Stop trying by itself</a></p>'
STAYS='<p class="lead">The demo is restarting. This page does not try again by itself.</p>
<p class="acts"><a href="/contrast/?reload=off">Try again now</a> <a href="/contrast/">Try again by itself every 30 seconds</a></p>'
REPO=https://github.com/MxSalata/contrast
ARTICLE2=https://community.intersystems.com/post/120th-pack-where-late-delivery-starts-cost-orders-already-ready
LISTING=https://openexchange.intersystems.com/package/Contrast
# What the page must agree with in the tree: the README's start lines and first article, and the mark's six paths.
START=$(awk '/^```/ { if (inb && found) exit; inb = !inb; first = 1; next }
  inb && first { first = 0; found = ($0 ~ /^git clone /) }
  inb && found && !/^#/ { print }' "$ROOT/README.md")
ARTICLE1=$(grep -m1 '^| First Article on Developer Community |' "$ROOT/README.md" | grep -o 'https://community\.intersystems\.com/post/[^)]*' | head -1)
PATHS=$(grep -o '<path d="[^"]*"/>' "$ROOT/web/public/favicon.svg")
expect "the README's start lines, read from it" "$(printf '%s\n' "$START" | wc -l | tr -d ' ') $(printf '%s\n' "$START" | head -1 | cut -d' ' -f1-2)" "3 git clone"
case $ARTICLE1 in https://community.intersystems.com/post/?*) ok "the README's first article, read from it: $ARTICLE1" ;; *) bad "the README has no address in its row First Article on Developer Community: [$ARTICLE1]" ;; esac
expect "the mark's paths, read from web/public/favicon.svg" "$(printf '%s\n' "$PATHS" | wc -l | tr -d ' ')" 6

# page WHAT BODY OWN: the edge's own page, a copy with OWN (TRIES or STAYS) as its first line and links.
page() {
  local what=$1 body=$2 own=$3 hrefs want
  case $body in "$TOP"*) ok "$what: an HTML document in English, for a phone's width" ;; *) bad "$what: does not open with [$TOP]" ;; esac
  case $body in *'</main></body></html>') ok "$what: ends the document" ;; *) bad "$what: does not end with </main></body></html>" ;; esac
  expect "$what: its title, once" "$(printf '%s' "$body" | grep -o '<title>[^<]*</title>' | sort | uniq -c | sed 's/^ *//')" "1 $TITLE"
  case $body in *"$own"*) ok "$what: its first line and two links" ;; *) bad "$what: does not hold [$own]" ;; esac
  case $body in *'<pre><code>'"$START"'</code></pre>'*) ok "$what: the README's start lines, as one block of code" ;; *) bad "$what: does not hold the README's start lines [$START]" ;; esac
  case $body in *'<svg '*'viewBox="0 0 64 64"'*'</svg><h1>Contrast</h1>'*) ok "$what: Contrast's name beside its mark" ;; *) bad "$what: no mark drawn beside the name" ;; esac
  expect "$what: the mark's six paths, in order" "$(printf '%s' "$body" | grep -o '<path d="[^"]*"/>' | tr '\n' ' ')" "$(printf '%s\n' "$PATHS" | tr '\n' ' ')"
  want=$(printf '%s\n' "${own_links[@]}" "$REPO" "$ARTICLE1" "$ARTICLE2" "$LISTING" | sort | tr '\n' ' ')
  hrefs=$(printf '%s' "$body" | grep -o 'href="[^"]*"' | sed 's/^href="//; s/"$//' | sort | tr '\n' ' ')
  expect "$what: links the page, the repository, both articles and the listing, and nothing else" "$hrefs" "$want"
  expect "$what: no script, no frame, no form, nothing fetched" \
    "$(printf '%s' "$body" | grep -ciE '<script|<iframe|<form|<link|<img|src=|@import|url\(["'"'"']?(https?:)?//')" 0
  case $body in *'@media (prefers-color-scheme:dark)'*) ok "$what: a dark style for a reader who asks for one" ;; *) bad "$what: no dark style" ;; esac
}
GUARDS=("X-Content-Type-Options: nosniff" "X-Frame-Options: DENY" "Referrer-Policy: same-origin"
  "Content-Security-Policy: frame-ancestors 'none'; base-uri 'none'; object-src 'none'")

# check WHAT HOST PATH TYPE BODY HEADER...: one answer, its status 503, each HEADER (and each of the four the edge
# sends on every answer) once with its value, the body exactly BODY, or the edge's own page for TRIES and STAYS, and
# whether it reloads (the page that says so reloads, and no other answer does).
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
  refresh=$(printf '%s' "$body" | grep -o 'http-equiv="refresh"[^>]*' | sort | uniq -c | sed 's/^ *//')
  case $want in
    TRIES)
      own_links=(/contrast/ /contrast/?reload=off); page "$what" "$body" "$TRIES"
      expect "$what: reloads by itself every 30 seconds" "$refresh" '1 http-equiv="refresh" content="30"'
      RELOADING=$body ;;
    STAYS)
      own_links=(/contrast/?reload=off /contrast/); page "$what" "$body" "$STAYS"
      expect "$what: does not reload by itself" "$refresh" ""
      STILL=$body ;;
    *)
      expect "$what: the body" "$body" "$want"
      expect "$what: does not reload by itself" "$refresh" "" ;;
  esac
}
HTML="text/html; charset=utf-8" TEXT="text/plain; charset=utf-8"
check "GET /contrast/ (the page)" edge /contrast/ "$HTML" TRIES "Retry-After: 30" "Cache-Control: no-store"
first=$RELOADING
check "GET /contrast/index.html (the page by its file)" edge /contrast/index.html "$HTML" TRIES "Retry-After: 30" "Cache-Control: no-store"
expect "GET /contrast/index.html: the same page as /contrast/" "$([ "$RELOADING" = "$first" ] && echo same || echo differs)" same
check "GET /contrast/?reload=off (the page, not reloading)" edge "/contrast/?reload=off" "$HTML" STAYS "Retry-After: 30" "Cache-Control: no-store"
# The copy that stays still is the page that reloads with its own first line and links, and every other byte the same.
same=${RELOADING/"$REFRESH"/}; same=${same/"$TRIES"/"$STAYS"}
expect "GET /contrast/?reload=off: the page that reloads, less the reload, with its own first line and links" \
  "$([ "$same" = "$STILL" ] && echo same || echo differs)" same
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
# the route that makes a workspace has a stricter one (10 a minute, 10 more at once); every other route counts
# against the limit for every request and no other. A request the edge passes on finds no gateway and answers 503;
# one over a limit answers 429 with the edge's line. Each set of requests is sent from the client in one go, so that
# no more than a second passes and a limit gains at most one request back while they are sent.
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
expect "then a path that starts like a route that works a plan out but is not one" "$(after "$lines" POST /contrast/api/v1/plan/refresh-not | cut -d' ' -f1)" 503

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
