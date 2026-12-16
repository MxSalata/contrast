#!/usr/bin/env bash
# The check that every route of the REST application has its handler. Run from anywhere, with no instance:
#   bash scripts/checks/lib/skeleton/dispatch.sh
# The dispatcher answers 404 not_found for a route whose class method is not compiled, and fails at run time for one it
# cannot call, so a handler missing, misspelt, private or with the wrong arguments shows only when the route is asked.
# This reads the route table of src/Contrast/API/Dispatch.cls instead:
#  (a) In this tree, every Call="Class:Method" of the table names a ClassMethod declared in its class file
#      (src/<Class as a path>.cls), or in the file of a class of ours it extends when its own file has none, not marked
#      Private, whose arguments are as many as the route's :parameters (the
#      dispatcher passes each one in order), except the known gaps listed below with their reason; a known gap whose
#      method exists fails too, so the list never outlives the gap.
#  (b) In a copy of the tree with one route's method misspelt, the check fails and names that route.
#  (c) In a copy of the tree with a known gap's method declared, the check fails and says the gap is built.
#  (d) In a copy of the tree with one route's method marked Private, the check fails and says it is private.
#  (e) In a copy of the tree with the argument of a route that has a :parameter taken out, the check fails and gives
#      both counts.
# Exit 0 when every step passes.

set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
FAILS=0 STEPS=0

ok()  { STEPS=$((STEPS + 1)); printf 'ok    %s\n' "$*"; }
bad() { STEPS=$((STEPS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL  %s\n' "$*"; }
finish() { echo "$((STEPS - FAILS)) of $STEPS steps passed"; [ "$FAILS" -eq 0 ]; exit $?; }

# The routes whose handler is not written yet, one per line: the route's Call value, then why. None is left.
GAPS=''

gap() { printf '%s\n' "$GAPS" | cut -f1 | grep -qxF "$1"; }

# routes TREE: one line per route of TREE's table: its Call value, a tab, its Url.
routes() {
  sed -n 's/.*<Route .*Url="\([^"]*\)".*Call="\([^"]*\)".*/\2\t\1/p' "$1/src/Contrast/API/Dispatch.cls"
}

# file TREE CLASS: the class file of CLASS in TREE.
file() { printf '%s/src/%s.cls' "$1" "$(printf '%s' "$2" | tr . /)"; }

# decl TREE CLASS METHOD: the line declaring METHOD in CLASS's file, else in the file of the first class it extends,
# while that class has a file in TREE.
decl() {
  local f d c=$2 i
  for i in 1 2 3 4; do
    f=$(file "$1" "$c")
    [ -f "$f" ] || return 0
    d=$(grep -m1 -E "^ClassMethod ${3}\(" "$f")
    [ -n "$d" ] && { printf '%s' "$d"; return 0; }
    c=$(sed -n 's/^Class [A-Za-z0-9.]* Extends (\{0,1\}\([A-Za-z0-9.%]*\).*/\1/p' "$f" | head -1)
    [ -n "$c" ] || return 0
  done
}

# table TREE: one line per route of TREE: "ok", "gap", "built" (a gap whose method exists), "missing", "private" or
# "arity N M" (N arguments declared, M parameters in the Url), then the route. Exit 1 when the table names no route.
table() {
  local tree=$1 call url class method f decl args nargs nparams n=0
  while IFS=$'\t' read -r call url; do
    n=$((n + 1))
    class=${call%%:*} method=${call#*:}
    decl=$(decl "$tree" "$class" "$method")
    if [ -z "$decl" ]; then
      if gap "$call"; then echo "gap $call"; else echo "missing $call"; fi
      continue
    fi
    if gap "$call"; then echo "built $call"; continue; fi
    if printf '%s' "$decl" | grep -qE '\[[^]]*\<Private\>'; then echo "private $call"; continue; fi
    args=$(printf '%s' "$decl" | sed -E "s/^ClassMethod ${method}\(([^)]*)\).*/\1/" | tr -d ' \t')
    if [ -z "$args" ]; then nargs=0; else nargs=$(printf '%s' "$args" | awk -F, '{ print NF }'); fi
    nparams=$(printf '%s' "$url" | grep -o ':[A-Za-z]*' | wc -l | tr -d ' ')
    if [ "$nargs" -ne "$nparams" ]; then echo "arity $nargs $nparams $call"; continue; fi
    echo "ok $call"
  done < <(routes "$tree")
  [ "$n" -gt 0 ]
}

# (a) This tree.
if out=$(table "$ROOT"); then
  ok "(a) the route table names $(printf '%s\n' "$out" | wc -l | tr -d ' ') routes"
else
  bad "(a) no route found in src/Contrast/API/Dispatch.cls"
fi
while read -r verdict rest; do
  [ -n "$verdict" ] || continue
  case $verdict in
    ok) ok "(a) $rest has its handler" ;;
    gap) ok "(a) $rest is a known gap: $(printf '%s\n' "$GAPS" | grep -F "$rest	" | cut -f2)" ;;
    built) bad "(a) $rest is listed as a known gap but its handler exists: take it off the list" ;;
    missing) bad "(a) $rest names no ClassMethod in its class file" ;;
    private) bad "(a) $rest is private, so the dispatcher cannot call it" ;;
    arity) set -- $rest; bad "(a) $3 declares $1 arguments for the $2 parameters of its route" ;;
  esac
done <<< "$out"

# A copy of the files the table reads, for the planted faults.
WORK=$(mktemp -d)
trap 'rm -rf "${WORK:?}"' EXIT
copy() {
  mkdir -p "$WORK/$1/src/Contrast"
  cp -r "$ROOT/src/Contrast/." "$WORK/$1/src/Contrast/"
}

# The first served route of this tree, and the first whose Url has a parameter: Call values.
first=$(routes "$ROOT" | cut -f1 | while IFS= read -r c; do gap "$c" || { echo "$c"; break; }; done)
withparam=$(routes "$ROOT" | while IFS=$'\t' read -r c u; do case $u in *:*) gap "$c" || { echo "$c"; break; } ;; esac; done)

# (b) One route's method misspelt in the table.
copy misspelt
if [ -z "$first" ]; then
  bad "(b) no served route to misspell"
else
  wrong="${first}x"
  sed -i "s|Call=\"${first}\"|Call=\"${wrong}\"|" "$WORK/misspelt/src/Contrast/API/Dispatch.cls"
  out=$(table "$WORK/misspelt")
  if printf '%s\n' "$out" | grep -qxF "missing $wrong"; then
    ok "(b) a misspelt method fails the check: $wrong names no ClassMethod"
  else
    bad "(b) the misspelt $wrong was not found missing"
  fi
fi

# (c) A known gap's method declared. With no gap left, the first served route is planted in the list as one, and
# its handler, which exists, must be found built.
copy built
call=$(printf '%s\n' "$GAPS" | head -1 | cut -f1)
if [ -n "$call" ]; then
  class=${call%%:*} method=${call#*:}
  printf '\nClassMethod %s() As %%Status\n{\n\tQuit $$$OK\n}\n' "$method" >> "$(file "$WORK/built" "$class")"
  out=$(table "$WORK/built")
else
  call=$first
  out=$(GAPS="$first	planted" table "$WORK/built")
fi
if [ -z "$call" ]; then
  bad "(c) no gap and no served route to plant as one"
elif printf '%s\n' "$out" | grep -qxF "built $call"; then
  ok "(c) a known gap whose handler exists fails the check: $call"
else
  bad "(c) $call was declared but not found built"
fi

# (d) One route's method marked Private.
copy private
if [ -z "$first" ]; then
  bad "(d) no served route to make private"
else
  class=${first%%:*} method=${first#*:}
  sed -i -E "s/^(ClassMethod ${method}\(.*)$/\1 [ Private ]/" "$(file "$WORK/private" "$class")"
  out=$(table "$WORK/private")
  if printf '%s\n' "$out" | grep -qxF "private $first"; then
    ok "(d) a private handler fails the check: $first"
  else
    bad "(d) $first was made private but not found so"
  fi
fi

# (e) The arguments of a route with a parameter taken out.
copy arity
if [ -z "$withparam" ]; then
  bad "(e) no served route with a parameter"
else
  class=${withparam%%:*} method=${withparam#*:}
  sed -i -E "s/^ClassMethod ${method}\([^)]*\)/ClassMethod ${method}()/" "$(file "$WORK/arity" "$class")"
  out=$(table "$WORK/arity")
  if printf '%s\n' "$out" | grep -qE "^arity 0 [1-9][0-9]* ${withparam}$"; then
    ok "(e) a handler with too few arguments fails the check: $withparam"
  else
    bad "(e) $withparam lost its argument but was not found wrong"
  fi
fi

finish
