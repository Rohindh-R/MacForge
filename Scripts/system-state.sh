#!/usr/bin/env bash
# Snapshots, restores, and verifies the system preferences MacForge can change.
#
# This is the safety net for testing on a real Mac, and is independent of the app:
# if MacForge itself misbehaves, `restore` still puts everything back.
#
#   Scripts/system-state.sh snapshot [file]   Record current values
#   Scripts/system-state.sh show              Print current values
#   Scripts/system-state.sh verify [file]     Compare current values to a snapshot
#   Scripts/system-state.sh restore [file]    Put every value back
set -euo pipefail

# shellcheck source=Scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SNAPSHOT_DEFAULT="$BUILD_DIR/system-state.snapshot"

# domain<TAB>key — every preference any MacForge feature can write.
# Add a row here whenever a new DefaultsBackedTweak lands.
TRACKED=(
  "com.apple.dock	showhidden"
  "com.apple.dock	autohide-delay"
  "com.apple.finder	CreateDesktop"
  "com.apple.screencapture	show-thumbnail"
  "com.apple.screencapture	showsCursor"
  "NSGlobalDomain	com.apple.keyboard.fnState"
  "NSGlobalDomain	AppleInterfaceStyle"
  "com.apple.WindowManager	StandardHideWidgets"
  "com.apple.WindowManager	StageManagerHideWidgets"
  "com.apple.dock	wvous-tl-corner"
  "com.apple.dock	wvous-tr-corner"
  "com.apple.dock	wvous-bl-corner"
  "com.apple.dock	wvous-br-corner"
  "com.apple.dock	wvous-tl-modifier"
  "com.apple.dock	wvous-tr-modifier"
  "com.apple.dock	wvous-bl-modifier"
  "com.apple.dock	wvous-br-modifier"
  "com.apple.dock	workspaces-swoosh-animation-off"
  "com.apple.WindowManager	GloballyEnabled"
  "NSGlobalDomain	AppleAccentColor"
  "com.apple.controlcenter	NSStatusItem Visible Sound"
)

# Processes to restart so a restored value is actually picked up.
RESTART_AFTER=(Dock Finder SystemUIServer WindowManager)

# Prints "domain<TAB>key<TAB>type<TAB>value", using __UNSET__ when the key is absent.
#
# The type is recorded because `defaults read` prints 0 for both boolean false and
# numeric zero. Restoring a float as a boolean would silently change the stored type,
# so the original type is captured rather than guessed from the value's shape.
read_state() {
  local entry domain key value type
  for entry in "${TRACKED[@]}"; do
    domain="${entry%%	*}"
    key="${entry##*	}"
    if value=$(defaults read "$domain" "$key" 2>/dev/null); then
      type=$(defaults read-type "$domain" "$key" 2>/dev/null | sed 's/^Type is //')
      # Newlines would break the line-per-key format; no tracked key is multi-line.
      value=${value//$'\n'/ }
      printf '%s\t%s\t%s\t%s\n' "$domain" "$key" "${type:-unknown}" "$value"
    else
      printf '%s\t%s\t__UNSET__\t__UNSET__\n' "$domain" "$key"
    fi
  done
}

# Restores one key using the type it originally had.
write_state() {
  local domain="$1" key="$2" type="$3" value="$4"

  if [ "$type" = "__UNSET__" ]; then
    defaults delete "$domain" "$key" 2>/dev/null || true
    return
  fi

  case "$type" in
  boolean) defaults write "$domain" "$key" -bool "$([ "$value" = "1" ] && echo true || echo false)" ;;
  integer) defaults write "$domain" "$key" -int "$value" ;;
  float) defaults write "$domain" "$key" -float "$value" ;;
  string) defaults write "$domain" "$key" -string "$value" ;;
  *)
    warn "Cannot restore $domain $key: unsupported type '$type'"
    return 1
    ;;
  esac
}

cmd_snapshot() {
  local file="${1:-$SNAPSHOT_DEFAULT}"
  mkdir -p "$(dirname "$file")"
  read_state >"$file"
  log "Snapshot written to $file"
  sed 's/^/    /' "$file"
}

cmd_show() {
  read_state | sed 's/^/    /'
}

cmd_verify() {
  local file="${1:-$SNAPSHOT_DEFAULT}"
  [ -f "$file" ] || die "No snapshot at $file. Run: Scripts/system-state.sh snapshot"

  local current drift=0
  current=$(read_state)

  while IFS=$'\t' read -r domain key type value; do
    local actual
    actual=$(printf '%s\n' "$current" |
      awk -F'\t' -v d="$domain" -v k="$key" '$1==d && $2==k {print $3 "\t" $4}')
    if [ "$actual" != "$(printf '%s\t%s' "$type" "$value")" ]; then
      printf '    DRIFT %s %s: expected [%s] %s, found [%s]\n' \
        "$domain" "$key" "$type" "$value" "$actual"
      drift=$((drift + 1))
    fi
  done <"$file"

  if [ "$drift" -eq 0 ]; then
    log "System matches the snapshot"
    return 0
  fi
  warn "$drift preference(s) differ from the snapshot"
  return 1
}

cmd_restore() {
  local file="${1:-$SNAPSHOT_DEFAULT}"
  [ -f "$file" ] || die "No snapshot at $file. Run: Scripts/system-state.sh snapshot"

  log "Restoring from $file"
  while IFS=$'\t' read -r domain key type value; do
    write_state "$domain" "$key" "$type" "$value" || true
  done <"$file"

  # MacForge's own record of prior values is now meaningless, and leaving it would
  # make a later disable restore stale state.
  defaults delete com.rohindh.MacForge 2>/dev/null || true

  local process
  for process in "${RESTART_AFTER[@]}"; do
    killall "$process" 2>/dev/null || true
  done

  log "Restored. Verifying"
  cmd_verify "$file"
}

case "${1:-}" in
snapshot) cmd_snapshot "${2:-}" ;;
show) cmd_show ;;
verify) cmd_verify "${2:-}" ;;
restore) cmd_restore "${2:-}" ;;
*) die "Usage: Scripts/system-state.sh {snapshot|show|verify|restore} [file]" ;;
esac
