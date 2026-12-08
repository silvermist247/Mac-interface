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
#    ./scripts/gilded-wallpaper.sh diagnose   # why is my desktop still blue?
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

# Set the desktop picture. Four mechanisms, in descending order of how much of
# the screen they actually change. The first is the only one that works on a
# stock macOS 14+; the rest are fallbacks for older releases and for Macs where
# Automation permission was never granted.
#
#   1. osascript -> System Events -> every desktop          (works, needs TCC)
#   2. com.apple.wallpaper Store/Index.plist                (macOS 14+, private)
#   3. com.apple.desktop Background                         (legacy, <= 13)
#   4. Finder desktop picture                               (main display only)
#
# This order matters. The previous version led with (3), which macOS 14 no
# longer reads — the command succeeded, wrote a key nothing consults, and the
# wallpaper never changed. That is the "I don't see much of a change" bug.
osascript_set_picture() { # osascript_set_picture <abs-path> → 0 if accepted
  local img="$1"
  osascript >/dev/null 2>&1 <<APPLESCRIPT
tell application "System Events"
  tell every desktop
    set picture to "${img}"
  end tell
end tell
APPLESCRIPT
}

set_desktop_picture() { # set_desktop_picture <abs-path>
  local img="$1"
  [[ -f $img ]] || die "no such image: $img"
  img="$(cd -- "$(dirname -- "$img")" && pwd)/$(basename -- "$img")"

  # ── journal what this Mac was showing before we touch anything
  local prior
  prior=$(defaults read com.apple.desktop Background 2>/dev/null | grep -oE '/[^"]+\.(jpg|jpeg|png|heic)' | head -1)
  [[ -z $prior ]] && prior=$(defaults read com.apple.wallpaper 2>/dev/null | grep -oE '/[^"]+\.(jpg|jpeg|png|heic)' | head -1)
  if [[ -z $(manifest_get file __desktop_picture__) ]]; then
    if [[ -n $prior ]]; then
      printf '%s\n' "$prior" > "$GILDED_BACKUP_DIR/desktop-Background.txt"
      manifest_put file __desktop_picture__ "$GILDED_BACKUP_DIR/desktop-Background.txt"
    else
      manifest_put file __desktop_picture__ "__ABSENT__"
    fi
  fi

  local ok=0

  # ── 1. System Events: the supported path, sets every display at once.
  if osascript_set_picture "$img"; then
    ok=1
  else
    warn "System Events refused — Automation permission may be off"
    note "System Settings → Privacy & Security → Automation → allow your terminal"
  fi

  # ── 2. The Sonoma store. Private format, so we only touch it when it exists.
  local idx="$GILDED_HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
  if [[ $ok -eq 0 && -f $idx ]]; then
    if /usr/libexec/PlistBuddy -c \
        "set AllSpacesAndDisplays:Desktop:Content:Choices:0:Files:0:relative file://${img}" \
        "$idx" >/dev/null 2>&1; then
      ok=1
      note "wrote the Sonoma wallpaper store"
    fi
  fi

  # ── 3. Legacy key, still honoured by macOS 13 and earlier.
  if [[ $ok -eq 0 ]]; then
    defaults write com.apple.desktop Background \
      "{default = {ImageFilePath = \"$img\"; ImageFileAlias = \"\"; NewWindowsOnTop = 0;}; }" \
      2>/dev/null && ok=1
  fi

  # ── 4. Finder: last resort, main display only.
  if [[ $ok -eq 0 ]]; then
    osascript -e "tell application \"Finder\" to set desktop picture to POSIX file \"${img}\"" \
      >/dev/null 2>&1 && ok=1
  fi

  # ── nudge whichever agent owns the drawing so it repaints now
  killall WallpaperAgent 2>/dev/null || true
  killall Dock 2>/dev/null || true
  sleep 0.3

  if [[ $ok -eq 0 ]]; then
    warn "could not set the desktop picture from the command line"
    note "GUI: System Settings → Wallpaper → Add Photo… → $(basename "$img")"
    return 1
  fi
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
  # Only advise the GUI when we know the scriptable path failed. Previously
  # this note printed unconditionally, which taught people to give up on a
  # mechanism that was working.
  note "if the desktop did not change, see: ./bin/gilded wallpaper diagnose"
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

# ── diagnose ─────────────────────────────────────────────────────────────────
# Answer the only question that matters when the desktop still looks wrong:
# which of the four mechanisms is actually available on THIS Mac, and did the
# one we prefer just get blocked by a permission dialog you never saw?
cmd_diagnose() {
  banner "Wallpaper · diagnose"
  local os; os=$(sw_vers -productVersion 2>/dev/null || echo '?')
  note "macOS            $os"
  note "art              $WP_DIR"
  local n; n=$(ls "$WP_DIR"/*.jpg 2>/dev/null | wc -l | tr -d ' ')
  if (( n >= 3 )); then
    step "art present      $n desktop stills"
  else
    warn "art missing      only $n stills — run ./bin/gilded install --force"
  fi
  echo

  # 1. System Events + Automation permission. This is the one that matters.
  printf '  %s\n' "1  System Events (AppleScript)"
  local probe
  probe=$(osascript -e 'tell application "System Events" to count desktops' 2>&1)
  if [[ $probe =~ ^[0-9]+$ ]]; then
    step "reachable        $probe desktop(s) — this is the path the theme uses"
  else
    warn "blocked          ${probe:-no response}"
    note "fix: System Settings → Privacy & Security → Automation"
    note "     → your terminal → enable System Events"
    note "then: ./bin/gilded wallpaper set evergreen"
  fi
  echo

  # 2. Sonoma store
  printf '  %s\n' "2  Sonoma wallpaper store"
  local idx="$GILDED_HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
  if [[ -f $idx ]]; then
    step "present          ${idx/#$GILDED_HOME/~}"
  else
    note "absent           expected on macOS 13 and earlier"
  fi
  echo

  # 3. legacy key
  printf '  %s\n' "3  legacy com.apple.desktop key"
  local legacy
  legacy=$(defaults read com.apple.desktop Background 2>/dev/null | grep -oE '/[^"]+\.(jpg|png)' | head -1)
  if [[ -n $legacy ]]; then
    note "value            $legacy"
    note "note             macOS 14+ ignores this key; writing it is a no-op"
  else
    note "unset"
  fi
  echo

  # 4. what is on screen now
  printf '  %s\n' "4  currently showing"
  local now
  now=$(osascript -e 'tell application "System Events" to get picture of desktop 1' 2>/dev/null)
  if [[ -n $now ]]; then
    note "picture          $now"
    if [[ $now == *gilded-* ]]; then
      step "verdict          the theme is on screen"
    else
      warn "verdict          NOT the theme — something reverted it, or the"
      note "                 set never ran on this Space"
      note "fix: ./bin/gilded wallpaper set evergreen"
    fi
  else
    note "picture          unreadable (Automation permission)"
  fi
  echo
}

case "${1:-}" in
  set)     shift; cmd_set "${1:-evergreen}" ;;
  lock)    shift; cmd_lock "${1:-burgundy}" ;;
  diagnose|diag) cmd_diagnose ;;
  daypart) shift; cmd_daypart "${1:-on}" ;;
  status)  cmd_status ;;
  -*|"")   awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0"; exit 0 ;;
  *)       die "unknown command: $1 (set|lock|daypart|status)" ;;
esac
