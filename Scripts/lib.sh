#!/usr/bin/env bash
# Shared helpers for the MacForge build and release scripts.
# Sourced, never executed directly.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly REPO_ROOT

# SC2034: these are read by the scripts that source this file, not by this file.
# shellcheck disable=SC2034
{
  readonly APP_NAME="MacForge"
  readonly SCHEME="MacForge"
  readonly PROJECT="$REPO_ROOT/MacForge.xcodeproj"
  readonly BUILD_DIR="$REPO_ROOT/build"
  readonly DIST_DIR="$REPO_ROOT/dist"
  # owner/name, used to build the download URLs in the appcast. Taken from CI's own
  # value when there is one, so a fork releases its own binaries rather than pointing
  # everyone at this repository.
  readonly REPO_SLUG="${GITHUB_REPOSITORY:-Rohindh-R/MacForge}"
}

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die() {
  printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
  exit 1
}

# Fails with an actionable message when a required tool is missing.
require_tool() {
  local tool="$1" hint="${2:-}"
  command -v "$tool" >/dev/null 2>&1 && return 0
  if [ -n "$hint" ]; then
    die "'$tool' is required but not installed. Install it with: $hint"
  fi
  die "'$tool' is required but not installed."
}

# Fails when a required environment variable is unset or empty.
require_env() {
  local name="$1" hint="${2:-}"
  local value="${!name-}"
  [ -n "$value" ] && return 0
  if [ -n "$hint" ]; then
    die "\$$name must be set. $hint"
  fi
  die "\$$name must be set."
}

# Reads MARKETING_VERSION out of project.yml, which is the single source of truth.
current_version() {
  local version
  version=$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"?([0-9]+\.[0-9]+\.[0-9]+)"?[[:space:]]*$/\1/p' \
    "$REPO_ROOT/project.yml" | head -1)
  [ -n "$version" ] || die "Could not read MARKETING_VERSION from project.yml"
  printf '%s' "$version"
}

# Rejects anything that is not plain semver, so a typo cannot produce a bad tag.
validate_version() {
  local version="$1"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    die "Version must be MAJOR.MINOR.PATCH, got '$version'"
}

# Regenerates MacForge.xcodeproj from project.yml.
generate_project() {
  require_tool xcodegen "brew install xcodegen"
  log "Generating Xcode project"
  (cd "$REPO_ROOT" && xcodegen generate --quiet)
}

# The code signing identity used for Release builds.
sign_identity() {
  printf '%s' "${MACFORGE_SIGN_IDENTITY:-Developer ID Application}"
}
