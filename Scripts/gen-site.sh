#!/usr/bin/env bash
# Generates website/features.json from docs/FEATURES.md.
#
# The checklist is the single source of truth: ticking a box there is what moves a
# feature from "planned" to "shipped" on the website. Nothing is hand-maintained in
# two places, so the site cannot claim a feature that does not exist.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

FEATURES_MD="$REPO_ROOT/docs/FEATURES.md"
OUTPUT="$REPO_ROOT/website/features.json"

[ -f "$FEATURES_MD" ] || die "$FEATURES_MD not found"
mkdir -p "$(dirname "$OUTPUT")"

VERSION="$(current_version)"

log "Generating features.json from docs/FEATURES.md"

awk -v version="$VERSION" '
function json_escape(s) {
  gsub(/\\/, "\\\\", s)
  gsub(/"/, "\\\"", s)
  return s
}

# Section headings become categories. Internal sections are excluded from the site.
/^## / {
  category = substr($0, 4)
  skip = (category == "Core infrastructure" || category == "Feasibility tiers" \
          || category == "Not features")
  next
}

/^- \[[ x]\] `/ {
  if (skip) next

  line = $0
  status = (substr(line, 4, 1) == "x") ? "shipped" : "planned"

  # ID sits between the first pair of backticks.
  first = index(line, "`")
  rest = substr(line, first + 1)
  second = index(rest, "`")
  id = substr(rest, 1, second - 1)

  # Title runs from after the ID to the em-dash that introduces the tier.
  tail = substr(rest, second + 2)
  dash = index(tail, " \342\200\224 ")
  if (dash == 0) next
  title = substr(tail, 1, dash - 1)

  # Tier is the single letter inside the ** ** that follows.
  tier_part = substr(tail, dash + 5)
  tier = substr(tier_part, 3, 1)

  if (status == "shipped") shipped++
  total++

  printf "%s%s\t%s\t%s\t%s\t%s", (total > 1 ? "\n" : ""), id, title, tier, status, category
}

END {
  printf "\n__META__\t%d\t%d\t%s\n", shipped, total, version
}
' "$FEATURES_MD" >"$BUILD_DIR/features.tsv.tmp" 2>/dev/null || {
  mkdir -p "$BUILD_DIR"
  die "Failed to parse $FEATURES_MD"
}

# Second pass turns the TSV into JSON, keeping the escaping in one place.
awk -F'\t' '
function json_escape(s) {
  gsub(/\\/, "\\\\", s)
  gsub(/"/, "\\\"", s)
  return s
}
BEGIN { print "{"; first = 1 }
$1 == "__META__" {
  shipped = $2; total = $3; version = $4; next
}
NF >= 5 {
  if (first) { print "  \"features\": ["; first = 0 } else { print "," }
  printf "    {\"id\": \"%s\", \"title\": \"%s\", \"tier\": \"%s\", \"status\": \"%s\", \"category\": \"%s\"}",
    json_escape($1), json_escape($2), json_escape($3), json_escape($4), json_escape($5)
}
END {
  print "\n  ],"
  printf "  \"shipped\": %d,\n", shipped
  printf "  \"total\": %d,\n", total
  printf "  \"version\": \"%s\"\n", version
  print "}"
}
' "$BUILD_DIR/features.tsv.tmp" >"$OUTPUT"

rm -f "$BUILD_DIR/features.tsv.tmp"

require_tool python3 "part of macOS"
python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$OUTPUT" ||
  die "Generated $OUTPUT is not valid JSON"

SHIPPED="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['shipped'])" "$OUTPUT")"
TOTAL="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['total'])" "$OUTPUT")"

log "Wrote $OUTPUT ($SHIPPED of $TOTAL features shipped)"
