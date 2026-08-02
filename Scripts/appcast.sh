#!/usr/bin/env bash
# Builds the Sparkle appcast for the DMG in dist/ and signs it.
#
# The signing key never leaves the environment: Sparkle's own tool reads it from
# $SPARKLE_PRIVATE_KEY and writes the signature into the appcast. Without the key
# the appcast is not produced at all — an unsigned one would be refused by every
# copy of MacForge anyway, so emitting it would only look like it worked.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SPARKLE_VERSION="2.9.5"
SPARKLE_SHA256="015336b601493e05c237964954bff6191370003d94edefe663724c88840d73cc"
SPARKLE_URL="https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"

cd "$REPO_ROOT"

if [ -z "${SPARKLE_PRIVATE_KEY:-}" ]; then
  warn "SPARKLE_PRIVATE_KEY is not set. Skipping the appcast; this release will not be"
  warn "offered as an update. See docs/RELEASING.md to create the key pair."
  exit 0
fi

shopt -s nullglob
dmgs=("$DIST_DIR"/*.dmg)
shopt -u nullglob
[ ${#dmgs[@]} -gt 0 ] || die "No .dmg in $DIST_DIR. Run Scripts/package.sh first."

tools="$BUILD_DIR/sparkle-$SPARKLE_VERSION"
if [ ! -x "$tools/bin/generate_appcast" ]; then
  log "Fetching Sparkle $SPARKLE_VERSION tools"
  mkdir -p "$tools"
  archive="$BUILD_DIR/sparkle-$SPARKLE_VERSION.tar.xz"
  curl -fsSL -o "$archive" "$SPARKLE_URL"

  # Pinned by hash as well as version: a release asset can be replaced in place, and
  # this tool is handed the private signing key.
  actual="$(shasum -a 256 "$archive" | cut -d' ' -f1)"
  [ "$actual" = "$SPARKLE_SHA256" ] ||
    die "Sparkle tarball hash mismatch. Expected $SPARKLE_SHA256, got $actual."

  tar -xJf "$archive" -C "$tools"
fi

log "Generating appcast for ${#dmgs[@]} archive(s)"
# --download-url-prefix points at the release assets rather than the Pages site: the
# appcast is served from Pages but the DMG never is.
"$tools/bin/generate_appcast" \
  --ed-key-file - \
  --download-url-prefix "https://github.com/$REPO_SLUG/releases/download/v$(current_version)/" \
  --link "https://github.com/$REPO_SLUG/releases" \
  -o "$DIST_DIR/appcast.xml" \
  "$DIST_DIR" <<<"$SPARKLE_PRIVATE_KEY"

log "Wrote $DIST_DIR/appcast.xml"
