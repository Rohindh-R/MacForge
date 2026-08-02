#!/usr/bin/env bash
# Archives MacForge and exports a signed .app into dist/.
#
# Signing identity comes from $MACFORGE_SIGN_IDENTITY, defaulting to
# "Developer ID Application". Set MACFORGE_ALLOW_ADHOC=1 to produce an unsigned
# build for local testing — that build cannot be notarized or distributed.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool xcodebuild "install Xcode"

VERSION="$(current_version)"
ARCHIVE="$BUILD_DIR/$APP_NAME.xcarchive"
EXPORT_PLIST="$BUILD_DIR/ExportOptions.plist"
APP_PATH="$DIST_DIR/$APP_NAME.app"

cd "$REPO_ROOT"
generate_project

mkdir -p "$BUILD_DIR" "$DIST_DIR"
rm -rf "$ARCHIVE" "$APP_PATH"

if [ "${MACFORGE_ALLOW_ADHOC:-0}" = "1" ]; then
  warn "Building ad-hoc signed. This build cannot be notarized or distributed."
  SIGN_ARGS=(CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO)
  EXPORT_METHOD="mac-application"
else
  IDENTITY="$(sign_identity)"
  security find-identity -v -p codesigning | grep -q "$IDENTITY" ||
    die "No '$IDENTITY' certificate in the keychain. See docs/RELEASING.md."
  SIGN_ARGS=("CODE_SIGN_IDENTITY=$IDENTITY")
  EXPORT_METHOD="developer-id"
fi

log "Archiving $APP_NAME $VERSION"
# Passed on the command line so the same project.yml produces both a local build
# with no update key and a release build with one. An empty value is fine: Sparkle
# then refuses every update rather than trusting an unverifiable one.
if [ -z "${SPARKLE_PUBLIC_KEY:-}" ]; then
  warn "SPARKLE_PUBLIC_KEY is unset. This build will not accept any update."
fi

xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  "SPARKLE_PUBLIC_KEY=${SPARKLE_PUBLIC_KEY:-}" \
  "${SIGN_ARGS[@]}" \
  -quiet

log "Exporting .app"
cat >"$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>$EXPORT_METHOD</string>
	<key>signingStyle</key>
	<string>manual</string>
</dict>
</plist>
PLIST

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  -exportPath "$DIST_DIR" \
  -quiet

[ -d "$APP_PATH" ] || die "Export did not produce $APP_PATH"

log "Verifying signature"
codesign --verify --deep --strict --verbose=2 "$APP_PATH" 2>&1 | sed 's/^/    /'

log "Built $APP_PATH ($VERSION)"
