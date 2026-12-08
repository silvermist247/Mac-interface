#!/usr/bin/env bash
#
#  gilded-countdown.sh — Idea 16: the menu-bar countdown
#
#  Prints "17 days to Christmas" in gold, formatted for xbar / SwiftBar.
#  Runs headless too: `./scripts/gilded-countdown.sh` prints one line.
#
#  This is a plugin, not an app. Copy (or symlink) it into your plugin folder
#  with a refresh interval in the filename:
#
#    ln -sf "$PWD/scripts/gilded-countdown.sh" \
#           "$HOME/Library/Application Support/xbar/plugins/gilded.15m.sh"
#
#  …and xbar refreshes it every 15 minutes. SwiftBar uses the same convention.
#  A LaunchAgent is provided as well for people who would rather not install a
#  menu-bar manager: see `--agent install`.
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

# ── the date maths ──────────────────────────────────────────────────────────
# Days until 25 December. Counts sleeps, not calendar page-flips: on the 24th
# it says "1 day", on the 25th it says "today", on the 26th it moves to next
# year rather than going negative.
countdown() {
  python3 - <<'PY'
import datetime
today = datetime.date.today()
year = today.year
target = datetime.date(year, 12, 25)
if today > target:
    target = datetime.date(year + 1, 12, 25)
days = (target - today).days
if days == 0:
    label = "Christmas, today"
elif days == 1:
    label = "1 day to Christmas"
else:
    label = f"{days} days to Christmas"
print(days, label)
PY
}

# ── xbar / SwiftBar rendering ───────────────────────────────────────────────
emit_plugin() {
  local days label
  read -r days label < <(countdown)

  # Title line. xbar params: color=, size=, font=, sfimage=
  printf '%s | color=#C9A227 size=13 font=Menlo-Regular\n' "$label"

  # Drop-down
  printf -- '---\n'
  printf '%s | color=#C9A227\n' "$label"

  # The next few days, so you can watch it fall
  python3 - <<'PY'
import datetime
today = datetime.date.today()
year = today.year
target = datetime.date(year, 12, 25)
if today > target:
    target = datetime.date(year + 1, 12, 25)
for back in (7, 3, 1):
    d = target - datetime.timedelta(days=back)
    if d >= today:
        print(f"{d.strftime('%A %-d %B')} — {back} day{'s' if back > 1 else ''} out | color=#F4EFE4")
PY

  printf -- '---\n'
  printf 'The Gilded Edition | color=#6B1F2A\n'
  printf 'Open the theme folder | bash=/usr/bin/open param1=%s terminal=false\n' "$GILDED_ROOT"
  printf 'Rebuild countdown | refresh=true\n'
}

# ── flat output for scripts, cron, and tests ────────────────────────────────
emit_flat() {
  local days label
  read -r days label < <(countdown)
  printf '%s\n' "$label"
}

# ── LaunchAgent (optional, for people without xbar) ─────────────────────────
cmd_agent() {
  local action="${1:-install}"
  local label="com.gilded.countdown"
  local plist="$GILDED_HOME/Library/LaunchAgents/${label}.plist"
  case "$action" in
    install)
      banner "Countdown · LaunchAgent"
      mkdir -p "$(dirname "$plist")" || die "cannot create LaunchAgents"
      cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${label}</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>${GILDED_ROOT}/scripts/gilded-countdown.sh</string>
    <string>--notify</string>
  </array>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>9</integer><key>Minute</key><integer>0</integer></dict>
  <key>RunAtLoad</key><false/>
</dict>
</plist>
PLIST
      manifest_put file "$plist" "__ABSENT__"
      launchctl bootout "gui/$(id -u)/${label}" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || \
        launchctl load -w "$plist" 2>/dev/null || warn "could not load agent"
      step "daily 09:00 notification installed"
      ;;
    remove)
      launchctl bootout "gui/$(id -u)/${label}" 2>/dev/null || true
      launchctl unload -w "$plist" 2>/dev/null || true
      rm -f "$plist"
      step "agent removed"
      ;;
    *) die "agent: install|remove" ;;
  esac
}

# ── notification (used by the agent) ───────────────────────────────────────
notify() {
  local days label
  read -r days label < <(countdown)
  local body="$label."
  case "$days" in
    0) body="Merry Christmas. The machine is dressed, the bells are cast, and the tree is up." ;;
    1) body="Tomorrow. Put the playlist on and light the hearth screensaver." ;;
    12) body="Twelve days. The twelve days of gold, green and burgundy begin." ;;
  esac
  osascript -e "display notification \"${body}\" with title \"The Gilded Edition\" subtitle \"${label}\"" 2>/dev/null || true
}

case "${1:-}" in
  --plugin) emit_plugin ;;
  --notify) notify ;;
  --agent)  shift; cmd_agent "${1:-install}" ;;
  --flat|"") emit_flat ;;
  -h|--help) awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0" ;;
  *) emit_flat ;;
esac
