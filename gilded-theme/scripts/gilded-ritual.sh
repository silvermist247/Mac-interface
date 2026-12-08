#!/usr/bin/env bash
#
#  gilded-ritual.sh — Phase 7: the ritual layer
#
#  Phase 7 is where the theme stops being decoration and becomes a ritual:
#  one command that transforms the whole machine for the evening, and one that
#  puts it back. Plus the automation that fires it at 18:00 without being asked.
#
#  Sub-commands:
#    ./scripts/gilded-ritual.sh festive      dress the machine for the evening
#    ./scripts/gilded-ritual.sh retire       put the evening to bed
#    ./scripts/gilded-ritual.sh shorty       create the one-click Shortcut
#    ./scripts/gilded-ritual.sh schedule on  run festive at 18:00 daily
#    ./scripts/gilded-ritual.sh schedule off
#    ./scripts/gilded-ritual.sh status
#
#  "festive" is deliberately idempotent and fast: it changes wallpaper, focus,
#  music and screen warmth, and never anything that would need a reboot.
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

FESTIVE_FOCUS="${GILDED_FOCUS_NAME:-Festive Hours}"
PLAYLIST="${GILDED_PLAYLIST:-Gilded Evenings}"

# ─────────────────────────────────────────────────────────────────────────────
#  Focus mode
# ─────────────────────────────────────────────────────────────────────────────
# macOS keeps Focus modes in a database that is not safely writable from the
# CLI. Rather than pretend otherwise, we detect whether the mode exists and,
# if it does not, print the four clicks needed to create it — then keep going.
focus_mode_exists() {
  local d
  d="$GILDED_HOME/Library/DoNotDisturb/DB/Assertions.json"
  [[ -f $d ]] && grep -qF "$FESTIVE_FOCUS" "$d" 2>/dev/null
}

enable_focus() {
  if ! focus_mode_exists; then
    note "Focus mode '${FESTIVE_FOCUS}' is not set up yet."
    note "  System Settings → Focus → + → Custom → name it '${FESTIVE_FOCUS}'"
    note "  Choose the green icon, then: Schedule → 18:00–23:00, Mon–Fri off."
    return 0
  fi
  if command -v shortcuts >/dev/null 2>&1; then
    shortcuts run "Turn On Focus" -i "$FESTIVE_FOCUS" 2>/dev/null || \
      osascript -e "tell application \"System Events\" to key code 0" 2>/dev/null || true
  fi
  # The supported non-GUI route: ask Control Centre via UI scripting is fragile,
  # so prefer the user's own Shortcut if it exists.
  local short
  short=$(shortcuts list 2>/dev/null | grep -i "^${FESTIVE_FOCUS}$" | head -1)
  if [[ -n $short ]]; then
    shortcuts run "$short" 2>/dev/null && step "focus      ${FESTIVE_FOCUS} on" && return 0
  fi
  step "focus      ${FESTIVE_FOCUS} (toggle from Control Centre if not automatic)"
}

disable_focus() {
  local short
  short=$(shortcuts list 2>/dev/null | grep -i "Turn Off Focus" | head -1)
  [[ -n $short ]] && shortcuts run "$short" 2>/dev/null || true
  step "focus      released"
}

# ─────────────────────────────────────────────────────────────────────────────
#  Night Shift "candle schedule" — warmth pushed toward amber after sunset.
#  There is no supported CLI for Night Shift intensity, so this reports the
#  settings and offers the exact values, rather than writing an undocumented
#  key that a macOS update can silently drop.
# ─────────────────────────────────────────────────────────────────────────────
nightshift_note() {
  note "Night Shift: Displays → Night Shift → Sunset to Sunrise, warmth ≈ 75%"
  note "  (no supported CLI writes Night Shift intensity — this stays a GUI step)"
}

# ─────────────────────────────────────────────────────────────────────────────
#  Music
# ─────────────────────────────────────────────────────────────────────────────
play_playlist() {
  if ! command -v osascript >/dev/null 2>&1; then return 0; fi
  local result
  result=$(osascript <<APPLESCRIPT 2>&1
tell application "Music"
  if not running then return "closed"
  if exists playlist "${PLAYLIST}" then
    play playlist "${PLAYLIST}"
    return "playing"
  else
    return "missing"
  end if
end tell
APPLESCRIPT
)
  case "$result" in
    playing) step "music      ${PLAYLIST} playing" ;;
    missing) note "music      playlist '${PLAYLIST}' not found — create it once" ;;
    *)       note "music      skipped (Music not running)" ;;
  esac
}

stop_music() {
  osascript -e 'tell application "Music" to if it is running then pause' 2>/dev/null || true
  step "music      paused"
}

# ─────────────────────────────────────────────────────────────────────────────
#  The ritual
# ─────────────────────────────────────────────────────────────────────────────
cmd_festive() {
  banner "Gilded · festive mode"
  local wp="$GILDED_ROOT/scripts/gilded-wallpaper.sh"
  if [[ -x $wp ]]; then
    "$wp" set burgundy >/dev/null 2>&1 && step "wallpaper  burgundy silk" || \
      warn "wallpaper  could not be set (see gilded-wallpaper.sh status)"
  fi
  enable_focus
  play_playlist
  nightshift_note
  # the ambient touch: a notification that reads like a room being lit
  osascript -e 'display notification "The evening is on. Burgundy silk, gold foil, and a low fire." with title "Festive Mode" subtitle "The Gilded Edition"' 2>/dev/null || true
  printf '\n  %s %s\n\n' "$(gild_gold '✔')" "festive"
}

cmd_retire() {
  banner "Gilded · retiring"
  local wp="$GILDED_ROOT/scripts/gilded-wallpaper.sh"
  if [[ -x $wp ]]; then
    "$wp" set evergreen >/dev/null 2>&1 && step "wallpaper  evergreen velvet" || true
  fi
  disable_focus
  stop_music
  printf '\n  %s %s\n\n' "$(gild_gold '✔')" "the evening is put away"
}

# ─────────────────────────────────────────────────────────────────────────────
#  The one-click Shortcut
# ─────────────────────────────────────────────────────────────────────────────
# Shortcut files are not something a shell script can author, but the *logic*
# can be: we generate a shell script that does the whole transformation and
# then hand the user a Shortcut whose single action is `Run Shell Script`.
# That is more robust than a bundle of actions and survives Shortcuts updates.
cmd_shorty() {
  banner "Gilded · the one-click switch"
  local out="$GILDED_ROOT/bin/gilded-festive"
  mkdir -p "$GILDED_ROOT/bin" || die "cannot create bin/"
  cat > "$out" <<'SCRIPT'
#!/usr/bin/env bash
# The one command. Put this behind a Shortcut, a Stream Deck key, or a hot
# corner. `gilded-festive off` retires the evening.
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
case "${1:-on}" in
  on|festive|"") exec "$HERE/../scripts/gilded-ritual.sh" festive ;;
  off|retire)    exec "$HERE/../scripts/gilded-ritual.sh" retire ;;
  *) printf 'usage: gilded-festive [on|off]\n' >&2; exit 2 ;;
esac
SCRIPT
  chmod +x "$out"
  step "wrote bin/gilded-festive"
  echo
  note "To place it on the Dock or Spotlight:"
  note "  Shortcuts → New → 'Run Shell Script' → paste:"
  note "    $out on"
  note "  Save as 'Festive Mode'. Then: Dock icon, menu bar, or ⌥⌘F via a"
  note "  Keyboard Shortcut (Shortcuts → Services)."
}

# ─────────────────────────────────────────────────────────────────────────────
#  The 18:00 automation
# ─────────────────────────────────────────────────────────────────────────────
cmd_schedule() {
  local action="${1:-on}"
  local label="com.gilded.festive"
  local plist="$GILDED_HOME/Library/LaunchAgents/${label}.plist"
  case "$action" in
    on)
      banner "Gilded · schedule 18:00"
      mkdir -p "$(dirname "$plist")" || die "cannot create LaunchAgents"
      "$GILDED_ROOT/scripts/gilded-ritual.sh" shorty >/dev/null 2>&1 || true
      cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${label}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${GILDED_ROOT}/bin/gilded-festive</string>
    <string>on</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>18</integer><key>Minute</key><integer>0</integer></dict>
  <key>RunAtLoad</key><false/>
  <key>StandardOutPath</key><string>${GILDED_STATE_DIR}/festive.log</string>
  <key>StandardErrorPath</key><string>${GILDED_STATE_DIR}/festive.log</string>
</dict>
</plist>
PLIST
      manifest_put file "$plist" "__ABSENT__"
      launchctl bootout "gui/$(id -u)/${label}" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || \
        launchctl load -w "$plist" 2>/dev/null || warn "could not load agent"
      step "daily 18:00 → festive"
      ;;
    off)
      launchctl bootout "gui/$(id -u)/${label}" 2>/dev/null || true
      launchctl unload -w "$plist" 2>/dev/null || true
      rm -f "$plist"
      step "schedule removed"
      ;;
    *) die "schedule: on|off" ;;
  esac
}

cmd_status() {
  banner "Gilded · ritual status"
  if focus_mode_exists; then
    step "focus      '${FESTIVE_FOCUS}' exists"
  else
    warn "focus      '${FESTIVE_FOCUS}' not created yet"
  fi
  local plist="$GILDED_HOME/Library/LaunchAgents/com.gilded.festive.plist"
  [[ -f $plist ]] && step "schedule   18:00 daily" || note "schedule   not installed"
  [[ -x $GILDED_ROOT/bin/gilded-festive ]] && step "switch     bin/gilded-festive present" || note "switch     run 'shorty' to create"
  if osascript -e 'application "Music" is running' 2>/dev/null | grep -q true; then
    note "music      Music is running"
  else
    note "music      Music is closed"
  fi
}

case "${1:-}" in
  festive|on)   cmd_festive ;;
  retire|off)   cmd_retire ;;
  shorty)       cmd_shorty ;;
  schedule)     shift; cmd_schedule "${1:-on}" ;;
  status)       cmd_status ;;
  -h|--help|"") awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0" ;;
  *) die "unknown command: $1 (festive|retire|shorty|schedule|status)" ;;
esac
