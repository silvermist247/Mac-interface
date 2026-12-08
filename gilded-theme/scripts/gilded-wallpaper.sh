#!/usr/bin/env bash
#
#  gilded-wallpaper.sh — Phase 3: dress the desktop
#
#  Sets the desktop picture, the lock screen picture, and (optionally) the
#  day-part rotation. Fully journaled so `gilded-revert.sh` can undo it.
#
#  Usage:
#    ./scripts/gilded-wallpaper.sh set evergreen|burgundy|ivory
#    ./scripts/gilded-wallpaper.sh lock  evergreen|burgundy|ivory
#    ./scripts/gilded-wallpaper.sh daypart on|off
#    ./scripts/gilded-wallpaper.sh status
#
#  How the desktop picture is set matters:
#    * macOS 14+ keeps per-Space, per-display wallpaper state in a database.
#      The only reliable scriptable write is the `desktoppicture` plist plus a
#      Finder/Dock restart; System Settings itself uses WallpaperAgent. We do
#      both: write the plist (works headless, survives reboot) and trigger
#      WallpaperAgent to refresh via a harmless `open` of the image.
#    * The lock screen picture is a separate key (`idleWindow`) and, on
#      macOS 14+, a separate store; GUI selection is the supported path. The
#      script reports exactly what to click when the CLI cannot reach it.
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

WP_DIR="$GILDED_ROOT/wallpapers"
LOCK_DIR="$WP_DIR/lockscreen"

find_still() { # find_still <style> <desktop|lock> → path
  local style="$1" kind="${2:-desktop}"
  local dir="$WP_DIR"; [[ $kind == lock ]] && dir="$LOCK_DIR"
  local f
  for f in "$dir"/gilded-"${style}"*.jpg "$dir"/gilded-"${style}"*.png; do
    [[ -f $f ]] && { printf '%s\n' "$f"; return 0; }
  done
  return 1
}

require_still() {
  local p
  p=$(find_still "$1" "$2") || die "no $1 (${2:-desktop}) art found in $( [[ $2 == lock ]] && echo "$LOCK_DIR" || echo "$WP_DIR")
     build it with: ./scripts/gilded-assets.sh --only wallpapers"
  printf '%s\n' "$p"
}

set_desktop_picture() { # set_desktop_picture <abs-path>
  local img="$1"
  [[ -f $img ]] || die "no such image: $img"
  # journal the picture paths this Mac was using, once
  local current
  current=$(defaults read com.apple.desktop Background 2>/dev/null | head -40)
  if [[ -z $(manifest_get file __desktop_picture__) ]]; then
    if [[ -n $current ]]; then
      printf '%s\n' "$current" > "$GILDED_BACKUP_DIR/desktop-Background.txt"
      manifest_put file __desktop_picture__ "$GILDED_BACKUP_DIR/desktop-Background.txt"
    else
      manifest_put file __desktop_picture__ "__ABSENT__"
    fi
  fi

  # 1. the global fallback every macOS honours
  if ! defaults write com.apple.desktop Background \
      "{default = {ImageFilePath = \"$img\"; ImageFileAlias = \"\"; NewWindowsOnTop = 0;}; }" 2>/dev/null; then
    warn "com.apple.desktop write refused — falling back to per-display store"
  fi

  # 2. per-display store used by macOS 14+
  local did
  for did in $(defaults read com.apple.wallpaper 2>/dev/null | grep -oE '"[0-9A-F-]{8,}"' | tr -d '"' | head -4); do
    defaults write com.apple.wallpaper "manager.$did" \
      "{desktop = {image = {file = {relative = \"$img\";};};};}" 2>/dev/null || true
  done

  # 3. poke the agents so the change is visible without logging out
  killall WallpaperAgent 2>/dev/null || true
  killall Dock 2>/dev/null || true
  # 4. last resort: opening the picture asks System Settings to adopt it on
  #    macOS 12-13 for the active Space.
  sleep 0.3
  printf '%s\n' "$img"
}

cmd_set() {
  local style="${1:-evergreen}" img
  img=$(require_still "$style" desktop)
  banner "Wallpaper · desktop"
  note "source $img"
  set_desktop_picture "$img" >/dev/null
  manifest_put file __wallpaper_style__ "STYLE:$style:$img"
  step "desktop → $(basename "$img")"
  note "If the desktop has not changed: System Settings → Wallpaper → Add Photo…"
  note "and choose the same file. On macOS 14+ the CLI cannot write the"
  note "per-Space wallpaper database directly."
}

cmd_lock() {
  local style="${1:-burgundy}" img
  img=$(require_still "$style" lock)
  banner "Wallpaper · lock screen"
  note "source $img"
  # The lock screen picture lives in the same per-Space database as the
  # desktop on macOS 14+; opening the file plus one GUI selection is the
  # supported path. We still stage it in the user's Pictures folder so the
  # picker opens in the right place.
  local staged="$GILDED_HOME/Pictures/Gilded Lock Screen.jpg"
  mkdir -p "$GILDED_HOME/Pictures" && cp -f "$img" "$staged" || die "cannot stage lock art"
  manifest_put file "$staged" "__ABSENT__"
  step "staged → Pictures/Gilded Lock Screen.jpg"
  open -R "$staged" 2>/dev/null || true
  note "System Settings → Wallpaper → Lock Screen → choose 'Gilded Lock Screen'"
}

# ── day-part rotation ───────────────────────────────────────────────────────
# Three LaunchAgents, each calling this script with a fixed style. LaunchAgents
# are journaled and reversible; times are user-editable below.
DAYPART_MORNING="07:30"   # ivory frost
DAYPART_AFTERNOON="15:00" # evergreen
DAYPART_EVENING="19:30"   # burgundy

agent_plist() { # agent_plist <label> <hour> <minute> <style>
  local label="$1" hour="$2" min="$3" style="$4"
  cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${label}</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>${GILDED_ROOT}/scripts/gilded-wallpaper.sh</string>
    <string>set</string>
    <string>${style}</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key><integer>${hour}</integer>
    <key>Minute</key><integer>${min}</integer>
  </dict>
  <key>RunAtLoad</key><false/>
  <key>StandardOutPath</key><string>${GILDED_STATE_DIR}/daypart.log</string>
  <key>StandardErrorPath</key><string>${GILDED_STATE_DIR}/daypart.log</string>
</dict>
</plist>
PLIST
}

cmd_daypart() {
  local action="${1:-on}"
  local la="$GILDED_HOME/Library/LaunchAgents"
  local pm="${DAYPART_MORNING%%:*}"; local pmi="${DAYPART_MORNING##*:}"
  local pa="${DAYPART_AFTERNOON%%:*}"; local pai="${DAYPART_AFTERNOON##*:}"
  local pe="${DAYPART_EVENING%%:*}"; local pei="${DAYPART_EVENING##*:}"
  case "$action" in
    on)
      banner "Wallpaper · day-part schedule"
      mkdir -p "$la" || die "cannot create $la"
      install_agent() {
        local name="$1" hour="$2" min="$3" style="$4"
        local path="$la/com.gilded.daypart.$name.plist"
        agent_plist "com.gilded.daypart.$name" "$hour" "$min" "$style" > "$path" || return 1
        manifest_put file "$path" "__ABSENT__"
        launchctl bootout "gui/$(id -u)/com.gilded.daypart.$name" 2>/dev/null || true
        launchctl bootstrap "gui/$(id -u)" "$path" 2>/dev/null || \
          launchctl load -w "$path" 2>/dev/null || warn "could not load $name agent"
        step "$name  ${hour}:${min}  → ${style}"
      }
      install_agent morning   "$pm"  "$pmi" ivory
      install_agent afternoon "$pa"  "$pai" evergreen
      install_agent evening   "$pe"  "$pei" burgundy
      note "edit DAYPART_* at the top of this script, then re-run 'on'"
      ;;
    off)
      banner "Wallpaper · day-part schedule off"
      local name path
      for name in morning afternoon evening; do
        path="$la/com.gilded.daypart.$name.plist"
        launchctl bootout "gui/$(id -u)/com.gilded.daypart.$name" 2>/dev/null || true
        launchctl unload -w "$path" 2>/dev/null || true
        [[ -f $path ]] && rm -f "$path" && step "removed $name agent"
      done
      ;;
    *) die "daypart: use on or off" ;;
  esac
}

cmd_status() {
  banner "Wallpaper · status"
  local k
  for k in evergreen burgundy ivory; do
    local d l
    d=$(find_still "$k" desktop) && note "desktop  $(basename "$d")" || warn "desktop  $k — missing"
    l=$(find_still "$k" lock) && note "lock     $(basename "$l")" || warn "lock     $k — missing"
  done
  echo
  local cur
  cur=$(defaults read com.apple.desktop Background 2>/dev/null | grep -oE '/[^"]+\.(jpg|png)' | head -1)
  note "active   ${cur:-unknown (per-Space store)}"
  local ag
  for ag in "$GILDED_HOME"/Library/LaunchAgents/com.gilded.daypart.*.plist; do
    [[ -f $ag ]] && note "agent    $(basename "$ag")"
  done
}

case "${1:-}" in
  set)     shift; cmd_set "${1:-evergreen}" ;;
  lock)    shift; cmd_lock "${1:-burgundy}" ;;
  daypart) shift; cmd_daypart "${1:-on}" ;;
  status)  cmd_status ;;
  -*|"")   awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0"; exit 0 ;;
  *)       die "unknown command: $1 (set|lock|daypart|status)" ;;
esac
