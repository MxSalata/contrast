# Does a named test exist with that name? Sourced by run.sh.
# test_exists KIND NAME: exit 0 when it exists; otherwise prints why it is not built.

test_exists() {
  local kind=$1 name=$2
  case $kind in
    pytest)
      # python/tests/<file>.py, python/tests/<file>.py::<test>, or ::<test>[<param>]
      local file=${name%%::*} fn=""
      [[ $name == *::* ]] && fn=${name#*::} && fn=${fn%%[*}
      [ -f "$ROOT/$file" ] || { echo "no file $file"; return 1; }
      if [ -n "$fn" ] && ! grep -Eq "^[[:space:]]*(async[[:space:]]+)?def[[:space:]]+$fn[[:space:]]*\(" "$ROOT/$file"; then
        echo "no test $fn in $file"; return 1
      fi ;;
    instance)
      # Contrast.Test.<Class>:<Method>, a %UnitTest class in tests/instance/cls/
      local cls=${name%%:*} m=${name#*:}
      local file="tests/instance/cls/$(printf '%s' "$cls" | tr . /).cls"
      [ -f "$ROOT/$file" ] || { echo "no class file $file"; return 1; }
      grep -Eq "^[[:space:]]*(Class)?Method[[:space:]]+$m[[:space:]]*\(" "$ROOT/$file" || { echo "no method $m in $file"; return 1; } ;;
    step)
      # Class:Method, a class method of a class in src/, tests/instance/cls/ or the harness's own steps
      # (scripts/checks/lib/steps/) that takes the hand-over object
      local cls=${name%%:*} m=${name#*:} rel f found=""
      rel="$(printf '%s' "$cls" | tr . /).cls"
      for f in "src/$rel" "tests/instance/cls/$rel" "scripts/checks/lib/steps/$rel"; do [ -f "$ROOT/$f" ] && found=$f; done
      [ -n "$found" ] || { echo "no class file src/$rel, tests/instance/cls/$rel or scripts/checks/lib/steps/$rel"; return 1; }
      grep -Eq "^[[:space:]]*ClassMethod[[:space:]]+$m[[:space:]]*\(" "$ROOT/$found" || { echo "no class method $m in $found"; return 1; } ;;
    route)
      # tests/route/<name>.spec.ts, optionally followed by a test title in double quotes
      local file=${name%% *} title=""
      [[ $name == *' "'*'"' ]] && title=${name#* \"} && title=${title%\"}
      [ -f "$ROOT/$file" ] || { echo "no spec $file"; return 1; }
      if [ -n "$title" ] && ! grep -Fq -e "'$title'" -e "\"$title\"" -e "\`$title\`" "$ROOT/$file"; then
        echo "no test titled \"$title\" in $file"; return 1
      fi ;;
    ci)
      # A CI job: its workflow file, and the script the harness runs for it until CI runs it
      [ -f "$ROOT/.github/workflows/$name.yml" ] || { echo "no workflow .github/workflows/$name.yml"; return 1; }
      [ -f "$LIB_DIR/jobs/$name.sh" ] || { echo "no job script scripts/checks/lib/jobs/$name.sh"; return 1; } ;;
    file)
      [ -f "$ROOT/$name" ] || { echo "no file $name"; return 1; } ;;
    manifest)
      [ -n "${MANIFEST:-}" ] && [ -f "$MANIFEST" ] || { echo "no manifest given (--manifest FILE)"; return 1; }
      manifest_record "$name" >/dev/null || { echo "no record of $name in the manifest"; return 1; } ;;
    unnamed)
      echo "no test named yet: $name"; return 1 ;;
    keep)
      return 0 ;;
    *)
      echo "unknown test kind $kind"; return 1 ;;
  esac
  return 0
}
