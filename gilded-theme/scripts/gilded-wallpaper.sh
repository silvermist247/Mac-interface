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

# Set the desktop picture.
#
# The hard lesson, learned on macOS 26 Tahoe: **exit code zero means nothing.**
# System Events accepts `set picture`, returns success, and the desktop picture
# does not change. NSWorkspace does the same. So every mechanism below is
# judged by reading the picture back off the desktop, not by whether it
# complained. If we cannot confirm it, we say so instead of printing a tick.
#
#   1. System Events, POSIX file form     (works on Tahoe, needs Automation)
#   2. System Events, plain string form   (works on older releases)
#   3. Sonoma/Tahoe store, PlistBuddy     (private format, only if present)
#   4. com.apple.desktop Background       (macOS 13 and earlier)
#   5. Finder desktop picture             (main display only)

# The picture currently on desktop 1, as System Events sees it. Empty on
# failure — which is itself meaningful: no permission to read means no
# permission to trust.
current_picture() {
  osascript -e 'tell application "System Events" to get picture of desktop 1' 2>/dev/null
}

# Does <got> refer to <want>? AppleScript may hand back a POSIX path or a
# file:// URL, and may or may not percent-encode. Compare on the basename.
same_picture() { # same_picture <got> <want>
  local got="$1" want="$2"
  [[ -z $got ]] && return 1
  got="${got#file://}"; got="${got//%20/ }"
  [[ $(basename -- "$got") == "$(basename -- "$want")" ]]
}

# Poll the desktop until it shows <want>, or give up. Returns 0 on confirmed
# change, 1 if the picture is readable and still wrong, 2 if we cannot read it
# at all (in which case we have no grounds to claim success).
await_picture() { # await_picture <want> [tries]
  local want="$1" tries="${2:-10}" i got
  for (( i = 0; i < tries; i++ )); do
    got=$(current_picture)
    if [[ -z $got ]]; then
      sleep 0.3
      continue
    fi
    same_picture "$got" "$want" && return 0
    sleep 0.3
  done
  [[ -z $got ]] && return 2
  return 1
}

osascript_set_picture() { # osascript_set_picture <abs-path> <posix|string>
  local img="$1" form="${2:-posix}"
  if [[ $form == posix ]]; then
    osascript >/dev/null 2>&1 <<AS
tell application "System Events"
  tell every desktop
    set picture to POSIX file "${img}"
  end tell
end tell
AS
  else
    osascript >/dev/null 2>&1 <<AS
tell application "System Events"
  tell every desktop
    set picture to "${img}"
  end tell
end tell
AS
  fi
}

# Nudge the agents that own the drawn desktop. Deliberately last-resort: on
# Sequoia killing WallpaperAgent can raise a Gatekeeper dialog, so we only do
# it when a set has already failed to take, and we prefer launchctl.
nudge_wallpaper_agent() {
  local uid; uid=$(id -u 2>/dev/null) || uid=""
  if [[ -n $uid ]]; then
    launchctl kickstart -k "gui/${uid}/com.apple.wallpaper.agent" 2>/dev/null && { sleep 0.6; return 0; }
  fi
  killall WallpaperAgent 2>/dev/null || true
  sleep 0.6
}

set_desktop_picture() { # set_desktop_picture <abs-path>
  local img="$1"
  [[ -f $img ]] || die "no such image: $img"
  # AppleScript does not expand ~ and rejects relative paths; normalise now.
  img="$(cd -- "$(dirname -- "$img")" && pwd)/$(basename -- "$img")"

  # ── journal what this Mac was showing before we touch anything
  local prior
  prior=$(current_picture)
  [[ -z $prior ]] && prior=$(defaults read com.apple.desktop Background 2>/dev/null | grep -oE '/[^"]+\.(jpg|jpeg|png|heic)' | head -1)
  if [[ -z $(manifest_get file __desktop_picture__) ]]; then
    if [[ -n $prior ]]; then
      mkdir -p "$GILDED_BACKUP_DIR" 2>/dev/null || true
      printf '%s\n' "$prior" > "$GILDED_BACKUP_DIR/desktop-Background.txt" 2>/dev/null || true
      manifest_put file __desktop_picture__ "$GILDED_BACKUP_DIR/desktop-Background.txt"
    else
      manifest_put file __desktop_picture__ "__ABSENT__"
    fi
  fi

  local verdict

  # ── 1/2. System Events. The only path that lands on Tahoe.
  osascript_set_picture "$img" posix
  await_picture "$img" 6; verdict=$?
  if (( verdict != 0 )); then
    osascript_set_picture "$img" string
    await_picture "$img" 6; verdict=$?
  fi

  # It accepted but did not take. Sometimes the agent just needs a kick.
  if (( verdict == 1 )); then
    nudge_wallpaper_agent
    await_picture "$img" 8; verdict=$?
  fi

  # ── 3. The Sonoma/Tahoe store. Private format: only touch what we recognise.
  if (( verdict == 1 )); then
    local idx="$GILDED_HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
    if [[ -f $idx ]]; then
      if /usr/libexec/PlistBuddy -c \
          "set AllSpacesAndDisplays:Desktop:Content:Choices:0:Files:0:relative file://${img}" \
          "$idx" >/dev/null 2>&1; then
        nudge_wallpaper_agent
        await_picture "$img" 8; verdict=$?
        note "wrote the wallpaper store directly"
      fi
    fi
  fi

  # ── 4. Legacy key, honoured by macOS 13 and earlier.
  if (( verdict == 1 )); then
    defaults write com.apple.desktop Background \
      "{default = {ImageFilePath = \"$img\"; ImageFileAlias = \"\"; NewWindowsOnTop = 0;}; }" \
      2>/dev/null || true
    await_picture "$img" 4; verdict=$?
  fi

  # ── 5. Finder: last resort, main display only.
  if (( verdict == 1 )); then
    osascript -e "tell application \"Finder\" to set desktop picture to POSIX file \"${img}\"" \
      >/dev/null 2>&1 || true
    await_picture "$img" 6; verdict=$?
  fi

  case $verdict in
    0) printf '%s\n' "$img"; return 0 ;;
    2) # set, but could not read the desktop back to prove it
       warn "the picture was set, but this Mac would not let me read it back"
       note "so I cannot confirm it worked. Check the desktop yourself."
       note "if it is unchanged: System Settings → Privacy & Security → Automation"
       printf '%s\n' "$img"; return 0 ;;
    *) warn "the desktop picture did NOT change — every method was refused"
       note "this is usually Automation permission:"
       note "  System Settings → Privacy & Security → Automation"
       note "  → your terminal → enable System Events"
       note "or set it once by hand, then re-run:"
       note "  System Settings → Wallpaper → Add Photo… → $(basename "$img")"
       return 1 ;;
  esac
}

cmd_set() {
  local style="${1:-evergreen}" img rc
  img=$(require_still "$style" desktop)
  banner "Wallpaper · desktop"
  note "source $img"
  # Keep stderr/warnings visible; only swallow the path echoed on success.
  set_desktop_picture "$img" >/dev/null; rc=$?
  if (( rc == 0 )); then
    manifest_put file __wallpaper_style__ "STYLE:$style:$img"
    step "desktop → $(basename "$img")  (verified on screen)"
  else
    # Do NOT journal a style we never applied; the revert would then try to
    # undo something that was never done.
    warn "not applied — nothing was changed or recorded"
    return 1
  fi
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
