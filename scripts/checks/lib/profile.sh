# --profile <name>: the switches it flips are exported for Compose, which passes every CONTRAST_*
# setting to contrast. Sourced by run.sh.

PROFILES="$LIB_DIR/profiles.tsv"
PROFILE=""

profile_default() { awk -F'\t' '$1 == "default" { print $2; exit }' "$PROFILES"; }
profile_known() { awk -F'\t' -v p="$1" '$1 == p && $1 != "default" { f = 1 } END { exit !f }' "$PROFILES"; }
profile_switches() { awk -F'\t' -v p="$1" '$1 == p { for (i = 2; i <= NF; i++) print $i; exit }' "$PROFILES"; }
profile_export() {
  local kv
  while read -r kv; do [ -n "$kv" ] && export "${kv?}"; done < <(profile_switches "$PROFILE")
}
