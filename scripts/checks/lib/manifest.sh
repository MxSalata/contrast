# Lines by hand (G-29, G-30, G-35, AC-61, the J checks of the manifest) read their record in the release manifest.
# The manifest is in the project folder, not in the repository; run.sh is given it with --manifest FILE.
# A record is one table row of the manifest:  | <id> | <YYYY-MM-DD> | passing or failing | <what was recorded, and by whom> |
# The last row for an id is its record.

manifest_record() {
  [ -n "${MANIFEST:-}" ] && [ -f "$MANIFEST" ] || return 1
  awk -F'|' -v id="$1" '
    { for (i = 2; i <= 5; i++) { g = $i; gsub(/^[ \t]+|[ \t]+$/, "", g); f[i] = g } }
    f[2] == id && f[3] ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && (f[4] == "passing" || f[4] == "failing") { line = f[3] " " f[4] }
    END { if (line == "") exit 1; print line }' "$MANIFEST"
}

# run_manifest ID LOG: passing when the last record says passing.
run_manifest() {
  local rec
  rec=$(manifest_record "$1") || { echo "no record of $1 in $MANIFEST" >>"$2"; return 3; }
  echo "manifest $MANIFEST: $1 $rec" >>"$2"
  [ "${rec#* }" = passing ]
}
