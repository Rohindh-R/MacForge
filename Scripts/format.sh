#!/usr/bin/env bash
# Applies formatting and every lint fix that can be applied automatically.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool swiftformat "brew install swiftformat"
require_tool swiftlint "brew install swiftlint"

cd "$REPO_ROOT"

log "Formatting Swift sources"
swiftformat .

log "Applying autocorrectable lint rules"
swiftlint lint --quiet --fix

log "Done"
