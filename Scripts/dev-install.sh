#!/usr/bin/env bash
# Builds MacForge and installs it to /Applications for local testing.
#
# Why this exists: macOS records an app's code signature when you grant it a permission
# and checks it on every request. A build signed on this Mac gets a new signature every
# time it is rebuilt, so the entry stays ticked in System Settings while the new build
# is refused — and the app looks broken when nothing is wrong with it.
#
# A stable install path does not fix that on its own, but it makes the app easy to find
# and re-grant, and it stops the permission being tied to a DerivedData path that Xcode
# can delete from under you.
#
# Re-granting after a rebuild is unavoidable until the app is signed with a Developer ID
# certificate, whose signature is stable across builds. See docs/RELEASING.md.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool xcodebuild "install Xcode"

TARGET="/Applications/$APP_NAME.app"

cd "$REPO_ROOT"
generate_project

log "Building"
DERIVED="$BUILD_DIR/dev"
xcodebuild build \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=YES \
  -quiet

BUILT="$DERIVED/Build/Products/Release/$APP_NAME.app"
[ -d "$BUILT" ] || die "Build produced no app at $BUILT"

if pgrep -x "$APP_NAME" >/dev/null; then
  log "Quitting the running copy"
  osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
  sleep 2
  pkill -x "$APP_NAME" 2>/dev/null || true
fi

log "Installing to $TARGET"
rm -rf "$TARGET"
cp -R "$BUILT" "$TARGET"

# Sign the whole bundle, inside out. Nested code has to be sealed before the outer
# bundle, or the outer signature covers a stale seal and macOS rejects the lot.
log "Signing ad-hoc"
find "$TARGET/Contents/Frameworks" "$TARGET/Contents/PlugIns" \
  -maxdepth 1 -mindepth 1 \( -name "*.framework" -o -name "*.appex" \) -print0 2>/dev/null |
  while IFS= read -r -d '' item; do
    codesign --force --sign - --timestamp=none "$item" 2>/dev/null || true
  done
codesign --force --deep --sign - --timestamp=none "$TARGET"
codesign --verify --deep --strict "$TARGET" || die "The installed app does not validate."

# --verbose=4 is what prints CDHash; the default -dv does not, so reading from it left
# the line blank.
CDHASH="$(codesign -d --verbose=4 "$TARGET" 2>&1 | sed -n 's/^CDHash=//p')"
log "Installed. Signature ${CDHASH:0:16}…"
log "Grant permissions to this copy, not the one in DerivedData."

cat <<NOTE

  Next, and only needed after a rebuild:

    1. Quit MacForge if it is running.
    2. Clear the stale permission record:

         tccutil reset Accessibility com.rohindh.MacForge
         tccutil reset ListenEvent   com.rohindh.MacForge
         tccutil reset ScreenCapture com.rohindh.MacForge

    3. Open MacForge from /Applications and grant when it asks.

  Skipping step 2 is what produces "System Settings says granted, the app says not":
  the tick is still there, but it belongs to the previous build's signature.

NOTE
