#!/usr/bin/env bash
# Collects the credentials a release needs and uploads them to GitHub.
#
# Run this yourself. Nothing it reads is printed, logged, or written anywhere except
# straight into `gh secret set`, which encrypts on this machine before sending. The one
# temporary file it creates — Sparkle's exported private key — is overwritten before it
# is deleted.
#
# Everything here is idempotent: run it again to replace a value you got wrong.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_tool gh "brew install gh"
require_tool security "part of macOS"
require_tool xcrun "install Xcode"

cd "$REPO_ROOT"

gh auth status >/dev/null 2>&1 || die "Not signed in. Run: gh auth login"
TARGET="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
log "Uploading to $TARGET"

# Never echo a secret, and never leave one on the argument list where `ps` can see it.
set_secret() {
  local name="$1" value="$2"
  printf '%s' "$value" | gh secret set "$name" --repo "$TARGET" --body -
  printf '    %-30s set\n' "$name"
}

ask_hidden() {
  local prompt="$1" __var="$2" value=""
  printf '  %s: ' "$prompt" >&2
  read -rs value
  printf '\n' >&2
  [ -n "$value" ] || die "Nothing entered for $prompt"
  printf -v "$__var" '%s' "$value"
}

# ---------------------------------------------------------------- signing identity

log "1/4  Developer ID certificate"

IDENTITY_LINE="$(security find-identity -v -p codesigning 2>/dev/null |
  grep "Developer ID Application" | head -1 || true)"

if [ -z "$IDENTITY_LINE" ]; then
  cat >&2 <<'MISSING'

  No "Developer ID Application" certificate is in your keychain.

  Xcode ▸ Settings ▸ Accounts ▸ (your Apple ID) ▸ Manage Certificates
    ▸ + ▸ Developer ID Application

  Then run this again.

MISSING
  die "Certificate missing."
fi

# The team ID is the parenthesised suffix of the identity name, so it never has to be
# typed and cannot be mistyped.
APPLE_TEAM_ID="$(printf '%s' "$IDENTITY_LINE" | sed -n 's/.*(\([A-Z0-9]\{10\}\))".*/\1/p')"
[ -n "$APPLE_TEAM_ID" ] || die "Could not read a team ID from: $IDENTITY_LINE"
printf '    found %s\n' "$(printf '%s' "$IDENTITY_LINE" | sed 's/^ *[0-9]*) [0-9A-F]* //')"

cat >&2 <<'EXPORT'

  Export that certificate so CI can use it:

    Keychain Access ▸ My Certificates ▸ right-click the Developer ID Application
      certificate ▸ Export ▸ save as a .p12 ▸ set a password when asked

EXPORT

printf '  Path to the exported .p12: ' >&2
read -r P12_PATH
P12_PATH="${P12_PATH/#\~/$HOME}"
# Drag-and-drop from Finder leaves the path quoted or escaped.
P12_PATH="$(printf '%s' "$P12_PATH" | sed "s/^['\"]//;s/['\"]$//;s/\\\\ / /g")"
[ -f "$P12_PATH" ] || die "No file at: $P12_PATH"

ask_hidden "Password you set when exporting it" P12_PASSWORD

# Verify before uploading, so a wrong password fails here rather than inside a release.
security cms -D -i "$P12_PATH" >/dev/null 2>&1 || true
printf '%s' "$P12_PASSWORD" | openssl pkcs12 -in "$P12_PATH" -nokeys -passin stdin \
  >/dev/null 2>&1 || die "That password does not open the .p12."
printf '    certificate and password check out\n'

# ---------------------------------------------------------------- notarization

log "2/4  Notarization"

printf '  Apple ID email: ' >&2
read -r APPLE_ID
[ -n "$APPLE_ID" ] || die "An Apple ID is required."

cat >&2 <<'APPPW'

  Notarization needs an app-specific password, not your Apple ID password:
    appleid.apple.com ▸ Sign-In and Security ▸ App-Specific Passwords ▸ +

APPPW

ask_hidden "App-specific password (xxxx-xxxx-xxxx-xxxx)" APPLE_APP_PASSWORD

# ---------------------------------------------------------------- sparkle

log "3/4  Update signing key"

SPARKLE_VERSION="2.9.5"
TOOLS="$BUILD_DIR/sparkle-$SPARKLE_VERSION"
if [ ! -x "$TOOLS/bin/generate_keys" ]; then
  mkdir -p "$TOOLS"
  ARCHIVE="$BUILD_DIR/sparkle-$SPARKLE_VERSION.tar.xz"
  [ -f "$ARCHIVE" ] || curl -fsSL -o "$ARCHIVE" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
  tar -xJf "$ARCHIVE" -C "$TOOLS"
fi

# generate_keys is idempotent: with a key already in the keychain it prints that one
# rather than replacing it, which matters because a new key orphans every copy of
# MacForge already installed.
SPARKLE_PUBLIC_KEY="$("$TOOLS/bin/generate_keys" -p 2>/dev/null | tr -d '[:space:]')"
if [ -z "$SPARKLE_PUBLIC_KEY" ]; then
  "$TOOLS/bin/generate_keys" >/dev/null 2>&1 || true
  SPARKLE_PUBLIC_KEY="$("$TOOLS/bin/generate_keys" -p 2>/dev/null | tr -d '[:space:]')"
fi
[ -n "$SPARKLE_PUBLIC_KEY" ] || die "Sparkle would not produce a key pair."

KEY_DIR="$(mktemp -d)"
chmod 700 "$KEY_DIR"
KEY_FILE="$KEY_DIR/private"
cleanup_key() {
  # Overwrite before unlinking: deleting a file leaves its contents on disk.
  if [ -f "$KEY_FILE" ]; then
    dd if=/dev/urandom of="$KEY_FILE" bs=1k count=4 conv=notrunc >/dev/null 2>&1 || true
  fi
  rm -f "$KEY_FILE"
  rmdir "$KEY_DIR" 2>/dev/null || true
}
trap cleanup_key EXIT

"$TOOLS/bin/generate_keys" -x "$KEY_FILE" >/dev/null 2>&1 ||
  die "Could not export the Sparkle private key."
SPARKLE_PRIVATE_KEY="$(cat "$KEY_FILE")"
printf '    key pair ready (public key ends %s)\n' "${SPARKLE_PUBLIC_KEY: -6}"

# ---------------------------------------------------------------- upload

log "4/4  Uploading"

set_secret MACOS_CERTIFICATE "$(base64 -i "$P12_PATH")"
set_secret MACOS_CERTIFICATE_PASSWORD "$P12_PASSWORD"
# Only ever used to unlock a keychain CI creates and deletes in the same job, so it is
# generated here rather than being one more thing to invent and remember.
set_secret KEYCHAIN_PASSWORD "$(openssl rand -base64 24)"
set_secret APPLE_ID "$APPLE_ID"
set_secret APPLE_TEAM_ID "$APPLE_TEAM_ID"
set_secret APPLE_APP_PASSWORD "$APPLE_APP_PASSWORD"
set_secret SPARKLE_PRIVATE_KEY "$SPARKLE_PRIVATE_KEY"

# Public by design: it is the half that verifies, and a build that silently lost it
# would ship an app refusing every update.
gh variable set SPARKLE_PUBLIC_KEY --repo "$TARGET" --body "$SPARKLE_PUBLIC_KEY"
printf '    %-30s set\n' "SPARKLE_PUBLIC_KEY (variable)"

log "Done. $(gh secret list --repo "$TARGET" | wc -l | tr -d ' ') secrets on $TARGET"

cat <<'NEXT'

  Release when ready:

    git tag v0.1.0 && git push origin v0.1.0

  Keep the Sparkle private key. It lives in your login keychain under
  "Sparkle EdDSA private key". Losing it means no installed copy of MacForge can
  ever be updated again — a new key does not verify against what is already out
  there, and every user would have to download it by hand.

NEXT
