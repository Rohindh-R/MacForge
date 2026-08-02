#!/usr/bin/env bash
# Submits dist/MacForge.app to Apple's notary service and staples the ticket.
#
# Credentials, in order of preference:
#   1. $MACFORGE_NOTARY_PROFILE — a `xcrun notarytool store-credentials` profile.
#   2. $APPLE_ID + $APPLE_TEAM_ID + $APPLE_APP_PASSWORD — used by CI.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool xcrun "install Xcode"
require_tool ditto "part of macOS"

APP_PATH="$DIST_DIR/$APP_NAME.app"
ZIP_PATH="$BUILD_DIR/$APP_NAME-notarize.zip"

[ -d "$APP_PATH" ] || die "$APP_PATH not found. Run Scripts/build.sh first."

notary_args() {
  if [ -n "${MACFORGE_NOTARY_PROFILE:-}" ]; then
    printf '%s\n' --keychain-profile "$MACFORGE_NOTARY_PROFILE"
    return
  fi
  require_env APPLE_ID "Or set \$MACFORGE_NOTARY_PROFILE. See docs/RELEASING.md."
  require_env APPLE_TEAM_ID "Your 10-character Apple Developer team ID."
  require_env APPLE_APP_PASSWORD "An app-specific password from appleid.apple.com."
  printf '%s\n' \
    --apple-id "$APPLE_ID" \
    --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD"
}

mapfile -t NOTARY_ARGS < <(notary_args)

log "Zipping for submission"
mkdir -p "$BUILD_DIR"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

log "Submitting to Apple (this usually takes a few minutes)"
xcrun notarytool submit "$ZIP_PATH" "${NOTARY_ARGS[@]}" --wait ||
  die "Notarization failed. Inspect with: xcrun notarytool log <submission-id>"

log "Stapling ticket"
xcrun stapler staple "$APP_PATH"

log "Validating"
xcrun stapler validate "$APP_PATH"
spctl --assess --type execute --verbose=2 "$APP_PATH" 2>&1 | sed 's/^/    /'

rm -f "$ZIP_PATH"
log "Notarized $APP_PATH"
