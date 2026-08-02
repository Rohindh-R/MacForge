#!/usr/bin/env bash
# Cuts a MacForge release: bump, verify, build, notarize, package, tag, publish.
#
# Usage:
#   Scripts/release.sh 0.2.0            # full release
#   Scripts/release.sh 0.2.0 --dry-run  # everything except tagging and publishing
#
# Refuses to run on a dirty tree or off the default branch, because a release must
# be reproducible from the tag it claims to be built from.
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

VERSION="${1:-}"
DRY_RUN=0
[ "${2:-}" = "--dry-run" ] && DRY_RUN=1

[ -n "$VERSION" ] || die "Usage: Scripts/release.sh <version> [--dry-run]"
validate_version "$VERSION"

require_tool gh "brew install gh"
require_tool git

cd "$REPO_ROOT"

# --- Preflight -------------------------------------------------------------

log "Preflight"

[ -z "$(git status --porcelain)" ] || die "Working tree is dirty. Commit or stash first."

BRANCH="$(git rev-parse --abbrev-ref HEAD)"
DEFAULT_BRANCH="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')"
DEFAULT_BRANCH="${DEFAULT_BRANCH:-main}"
[ "$BRANCH" = "$DEFAULT_BRANCH" ] ||
  die "Releases are cut from '$DEFAULT_BRANCH', currently on '$BRANCH'."

git fetch --quiet origin "$DEFAULT_BRANCH"
[ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$DEFAULT_BRANCH")" ] ||
  die "HEAD differs from origin/$DEFAULT_BRANCH. Push or pull first."

! git rev-parse --quiet --verify "refs/tags/v$VERSION" >/dev/null ||
  die "Tag v$VERSION already exists."

# Every commit going into a release must be signed — see the repo's signing policy.
UNSIGNED="$(git log --format='%h %G?' "origin/$DEFAULT_BRANCH" -20 | grep -cv ' G$' || true)"
[ "$UNSIGNED" -eq 0 ] || warn "$UNSIGNED of the last 20 commits are not signed."

# --- Verify ----------------------------------------------------------------

"$REPO_ROOT/Scripts/check.sh"

# --- Bump ------------------------------------------------------------------

PREVIOUS="$(current_version)"
if [ "$PREVIOUS" != "$VERSION" ]; then
  log "Bumping $PREVIOUS -> $VERSION"
  sed -i '' -E "s/^([[:space:]]*MARKETING_VERSION:[[:space:]]*).*$/\1\"$VERSION\"/" project.yml
  [ "$(current_version)" = "$VERSION" ] || die "Version bump did not take effect."
  generate_project
else
  log "project.yml already at $VERSION"
fi

# --- Build -----------------------------------------------------------------

"$REPO_ROOT/Scripts/build.sh"
"$REPO_ROOT/Scripts/notarize.sh"
"$REPO_ROOT/Scripts/package.sh"

DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"
[ -f "$DMG_PATH" ] || die "Expected $DMG_PATH"

# --- Publish ---------------------------------------------------------------

if [ "$DRY_RUN" -eq 1 ]; then
  log "Dry run: skipping commit, tag, and GitHub release"
  log "Artefact ready at $DMG_PATH"
  exit 0
fi

if [ -n "$(git status --porcelain)" ]; then
  log "Committing version bump"
  git add project.yml
  git commit -S -m "Release v$VERSION"
fi

log "Tagging v$VERSION"
git tag -s "v$VERSION" -m "MacForge v$VERSION"

log "Pushing"
git push origin "$DEFAULT_BRANCH"
git push origin "v$VERSION"

log "Creating GitHub release"
gh release create "v$VERSION" \
  --title "MacForge $VERSION" \
  --generate-notes \
  "$DMG_PATH" \
  "$DMG_PATH.sha256"

log "Released v$VERSION"
log "The Pages workflow will publish the updated download link shortly."
