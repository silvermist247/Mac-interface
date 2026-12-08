#!/usr/bin/env bash
#
#  gilded-chrome.sh — Phase 2: the system chrome pass
#
#  The highest-leverage file in the whole theme: it makes macOS *itself* wear
#  the palette. Selection highlights, accent colour, dark mode, opacity,
#  the Dock, the desktop icons, the menu bar — all of it, journaled, all of it
#  reversible with one command.
#
#  Every key this script writes is captured before it is touched. Nothing here
#  needs sudo, nothing here touches SIP-protected state, and nothing here
#  survives `gilded-revert.sh`.
#
#  Usage:
#    ./scripts/gilded-chrome.sh apply     # dress the chrome
#    ./scripts/gilded-chrome.sh status    # show current vs gilded values
#    ./scripts/gilded-chrome.sh accent    # accent + highlight only
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

require_macos

# ── palette → defaults values ───────────────────────────────────────────────
hex_to_rgb "$GILDED_GOLD"          # sets RED GREEN BLUE RGB01
readonly GOLD_RGB01="$RGB01"
readonly GOLD_RED="$RED" GOLD_GREEN="$GREEN" GOLD_BLUE="$BLUE"

hex_to_rgb "$GILDED_EVERGREEN"; readonly EVG_RGB01="$RGB01"
hex_to_rgb "$GILDED_BURGUNDY";  readonly BRG_RGB01="$RGB01"

# AppleAccentColor: -1 graphite, 0 red, 1 orange, 2 yellow, 3 green, 4 blue,
# 5 purple, 6 pink. There is no emerald: 3 (green) is the closest system
# choice, and the *highlight* — the part you actually see — is set to our gold.
readonly ACCENT_GREEN=3

# ── accent + highlight ──────────────────────────────────────────────────────
apply_accent() {
  banner "Chrome · accent + highlight"
  # The accent tints buttons, focus rings and the menu selection.
  defaults_set -g AppleAccentColor -int "$ACCENT_GREEN"
  step "accent      green (system 3) — the nearest system emerald"

  # The highlight is the colour of every selected file and every highlighted
  # menu row. AppleHighlightColor takes "r g b <name>" in 0..1 floats.
  defaults_set -g AppleHighlightColor -string "${GOLD_RGB01} Gold"
  step "highlight   ${GOLD_RGB01}  Gold  (${GILDED_GOLD})"

  # Keep the two in step when the accent is changed in the GUI later.
  defaults_set -g AppleAquaColorVariant -int 1

  # Selection text must stay legible on gold: macOS chooses automatically,
  # but forcing the contrast value keeps pale greys readable on foil.
  defaults_set -g AppleInterfaceStyleSwitchesAutomatically -bool true
  step "appearance  auto (dark at night, per macOS)"

  note "Log out and back in once for the accent to reach every window."
  note "The highlight applies immediately to new selections."
}

# ── black lacquer ───────────────────────────────────────────────────────────
apply_lacquer() {
  banner "Chrome · black lacquer"
  # Reduce transparency turns menus and panels from frosted glass into solid
  # slate — the surface the gold reads as foil against.
  defaults_set -g AppleReduceDesktopTinting -bool true
  defaults_set com.apple.universalaccess reduceTransparency -bool true
  step "reduce transparency"
  defaults_set com.apple.universalaccess reduceMotion -bool false
  step "motion kept (the theme is still allowed to breathe)"
  defaults_set -g AppleInterfaceStyle -string Dark
  step "interface style dark (explicit; Auto still flips it)"
}

# ── the clean stage ─────────────────────────────────────────────────────────
apply_stage() {
  banner "Chrome · the clean stage"
  # Dock: hidden until summoned, translucent when it appears
  defaults_set com.apple.dock autohide -bool true
  defaults_set com.apple.dock autohide-delay -float 0.15
  defaults_set com.apple.dock autohide-time-modifier -float 0.35
  defaults_set com.apple.dock orientation -string bottom
  defaults_set com.apple.dock tilesize -int 52
  defaults_set com.apple.dock magnification -bool true
  defaults_set com.apple.dock largesize -int 74
  defaults_set com.apple.dock mineffect -string scale
  defaults_set com.apple.dock show-recents -bool false
  step "dock        hidden, magnifying, scale, recents off"

  # Desktop icons: hidden (the wallpaper is the artwork)
  defaults_set com.apple.finder CreateDesktop -bool false
  defaults_set com.apple.finder ShowExternalHardDrivesOnDesktop -bool false
  defaults_set com.apple.finder ShowRemovableMediaOnDesktop -bool false
  defaults_set com.apple.finder ShowHardDrivesOnDesktop -bool false
  step "desktop     icons hidden"

  # Finder: list view, no preview pane clutter, sorted folders first
  defaults_set com.apple.finder FXPreferredViewStyle -string Nlsv
  defaults_set com.apple.finder ShowPathbar -bool true
  defaults_set com.apple.finder ShowStatusBar -bool false
  defaults_set com.apple.finder _FXSortFoldersFirst -bool true
  step "finder      list view, path bar, folders first"

  # Menu bar: no transparency, no reveal-on-hover, clock only
  defaults_set -g AppleEnableMenuBarTransparency -bool false
  defaults_set com.apple.menuextra.clock DateFormat -string "EEE d MMM  HH:mm"
  defaults_set com.apple.menuextra.clock ShowSeconds -bool false
  step "menu bar    solid, serif-friendly date format"

  # "Click wallpaper to reveal desktop"
  defaults_set com.apple.WindowManager EnableStandardClickToShowDesktop -bool true
  step "stage       click wallpaper to reveal desktop"

  reload_dock
  reload_finder
}

# ── status ──────────────────────────────────────────────────────────────────
show_value() { # show_value <label> <domain> <key>
  local v
  v=$(defaults_get "$2" "$3") || v="(unset)"
  printf '  %-16s %s\n' "$1" "$(gild_dim "$v")"
}

cmd_status() {
  banner "Chrome · current state"
  show_value accent    -g AppleAccentColor
  show_value highlight -g AppleHighlightColor
  show_value style     -g AppleInterfaceStyle
  show_value opacity   com.apple.universalaccess reduceTransparency
  show_value dockhide  com.apple.dock autohide
  show_value deskicons com.apple.finder CreateDesktop
  echo
  if [[ -f $GILDED_MANIFEST ]]; then
    local n
    n=$(awk -F'\t' '$1=="defaults" && $2 ~ /^__GILDED_ORIG__/ {c++} END {print c+0}' "$GILDED_MANIFEST")
    note "journaled defaults keys: $n  ($GILDED_MANIFEST)"
  else
    note "no journal yet — chrome has not been applied"
  fi
}

case "${1:-apply}" in
  apply)
    gilded_log INFO "chrome apply"
    apply_accent
    apply_lacquer
    apply_stage
    printf '\n  %s chrome dressed. %s\n\n' "$(gild_gold '✔')" "$(gild_dim 'log out/in once for accent')"
    ;;
  accent) apply_accent ;;
  status) cmd_status ;;
  -h|--help) awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0" ;;
  *) die "unknown command: $1 (apply|accent|status)" ;;
esac
