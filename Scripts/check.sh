#!/usr/bin/env bash
# Runs every gate that CI runs: format, lint, build, test.
# This is the script to run before pushing.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool swiftformat "brew install swiftformat"
require_tool swiftlint "brew install swiftlint"
require_tool xcodebuild "install Xcode"

cd "$REPO_ROOT"
generate_project

log "Checking formatting"
swiftformat --lint . || die "Formatting issues. Run: Scripts/format.sh"

log "Linting"
swiftlint lint --quiet --strict

log "Building and testing"
xcodebuild test \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -quiet

log "All checks passed"
