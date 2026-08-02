#!/usr/bin/env bash
# Packages dist/MacForge.app into a signed DMG with a checksum.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool create-dmg "brew install create-dmg"

VERSION="$(current_version)"
APP_PATH="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"

[ -d "$APP_PATH" ] || die "$APP_PATH not found. Run Scripts/build.sh first."

rm -f "$DMG_PATH"

log "Building DMG"
# create-dmg exits 2 when it succeeds but could not set a custom icon position,
# which happens on headless CI. Treat that as success and let codesign verify.
create-dmg \
  --volname "$APP_NAME $VERSION" \
  --window-size 540 380 \
  --icon-size 128 \
  --icon "$APP_NAME.app" 140 190 \
  --app-drop-link 400 190 \
  --no-internet-enable \
  "$DMG_PATH" \
  "$APP_PATH" || [ -f "$DMG_PATH" ] || die "create-dmg failed"

if [ "${MACFORGE_ALLOW_ADHOC:-0}" != "1" ]; then
  log "Signing DMG"
  codesign --sign "$(sign_identity)" --timestamp "$DMG_PATH"
fi

log "Writing checksum"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_PATH")" >"$(basename "$DMG_PATH").sha256")

log "Packaged $DMG_PATH"
