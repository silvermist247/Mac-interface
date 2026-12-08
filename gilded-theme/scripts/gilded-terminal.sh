#!/usr/bin/env bash
#
#  gilded-terminal.sh — Idea 19: the Gilded Shell
#
#  Builds a complete Terminal.app profile ("Gilded") and makes it the default,
#  then optionally installs a shell greeting. Everything is journaled; the
#  profile can be removed without touching your other profiles.
#
#  Palette:
#     background   #0A0908   (black lacquer, warmer than #000)
#     text         #F4EFE4   (ivory)
#     cursor       #C9A227   (gold, blinking)
#     selection    #0B3B2E   (evergreen, 60% opacity)
#     ANSI 0-15    derived from evergreen / burgundy / gold / ivory only
#
#  Usage:
#    ./scripts/gilded-terminal.sh install     # profile + default + greeting
#    ./scripts/gilded-terminal.sh install --no-zsh
#    ./scripts/gilded-terminal.sh remove
#    ./scripts/gilded-terminal.sh preview     # print the ANSI palette
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
source "$GILDED_ROOT/config/palette.sh"

WITH_ZSH=1
case "${2:-}" in --no-zsh) WITH_ZSH=0 ;; esac

readonly PROFILE_NAME="Gilded"
readonly PROFILE_PLIST="$GILDED_ROOT/config/Gilded.terminal"
readonly TERM_DOMAIN="com.apple.Terminal"

# ─────────────────────────────────────────────────────────────────────────────
#  The profile itself, as a .terminal plist. Generated (not shipped as an
#  opaque binary) so it is reviewable in the diff.
# ─────────────────────────────────────────────────────────────────────────────
write_profile() { # write_profile [out]
  local out="${1:-$PROFILE_PLIST}"
  # Terminal stores NSColors as 16-bit big-endian RGBA. Building the plist with
  # plistlib guarantees valid base64 and a linting file, and keeps the profile
  # reviewable (text, not an opaque binary blob).
  python3 - "$out" "$GILDED_NOIR_TONE" "$GILDED_IVORY" "$GILDED_GOLD" <<'PYEOF'
import sys, plistlib
from plistlib import UID
out, bg, fg, cursor = sys.argv[1:5]

def nscolor(hexstr, alpha=0xFFFF):
    h = hexstr.lstrip('#')
    return bytes.fromhex(h + '%04X' % alpha)

ansi = {
    "ANSIBlackColor":         ("#0A0908", 1.0),
    "ANSIRedColor":           ("#8A2A38", 1.0),
    "ANSIGreenColor":         ("#16593F", 1.0),
    "ANSIYellowColor":        ("#C9A227", 1.0),
    "ANSIBlueColor":          ("#3D666A", 1.0),
    "ANSIMagentaColor":       ("#6B1F2A", 1.0),
    "ANSICyanColor":          ("#7FA89B", 1.0),
    "ANSIWhiteColor":         ("#F4EFE4", 1.0),
    "ANSIBrightBlackColor":   ("#2A2A28", 1.0),
    "ANSIBrightRedColor":     ("#B04552", 1.0),
    "ANSIBrightGreenColor":   ("#3EA57F", 1.0),
    "ANSIBrightYellowColor":  ("#F2DFA4", 1.0),
    "ANSIBrightBlueColor":    ("#6E8A8E", 1.0),
    "ANSIBrightMagentaColor": ("#8A2A38", 1.0),
    "ANSIBrightCyanColor":    ("#A9C7BB", 1.0),
    "ANSIBrightWhiteColor":   ("#FFFDF7", 1.0),
}

profile = {
    "name": "Gilded",
    "type": "Window Settings",
    "BackgroundColor": nscolor(bg),
    "ForegroundColor": nscolor(fg),
    "CursorColor": nscolor(cursor),
    "SelectionColor": nscolor("#0B3B2E", 0x9999),
    "Font": "Menlo-Regular",
    "FontAntialias": True,
    "FontHeightSpacing": 1.0,
    "FontWidthSpacing": 1.0,
    "UseFont": True,
    "UseBoldFont": True,
    "columnCount": 120,
    "rowCount": 36,
    "CursorBlink": True,
    "CursorType": 0,
    "ScrollbackLines": 10000,
    "Blur": False,
    "BackgroundBlur": 0.0,
    "DisableANSIColor": False,
    "TerminalType": "xterm-256color",
    "CommandString": "",
    "ShellExitAction": 1,
    "WindowSizeIsCharacterSize": True,
}
for key, (hexv, a) in ansi.items():
    profile[key] = nscolor(hexv, int(a * 0xFFFF))

with open(out, "wb") as f:
    plistlib.dump(profile, f, fmt=plistlib.FMT_XML)
print(f"  wrote {out} ({len(profile)} keys, {len(open(out,'rb').read())} bytes)")
PYEOF
}

cmd_install() {
  banner "Terminal · Gilded Shell"
  require_macos
  write_profile "$PROFILE_PLIST"
  note "profile written: config/Gilded.terminal"

  # Terminal keeps one plist for all profiles. We journal only the two keys we
  # change, so revert leaves every other profile untouched.
  defaults_snapshot "$TERM_DOMAIN" "Default Window Settings"
  defaults_snapshot "$TERM_DOMAIN" "Startup Window Settings"

  # Import the profile: `open` makes Terminal adopt it as a new Window Setting
  open "$PROFILE_PLIST" 2>/dev/null || true
  sleep 0.8

  defaults write "$TERM_DOMAIN" "Default Window Settings" -string "$PROFILE_NAME"
  defaults write "$TERM_DOMAIN" "Startup Window Settings" -string "$PROFILE_NAME"
  manifest_put defaults "__GILDED_ORIG__:${TERM_DOMAIN}:Default Window Settings" \
    "$(manifest_get defaults "__GILDED_ORIG__:${TERM_DOMAIN}:Default Window Settings")"
  step "default profile → ${PROFILE_NAME}"
  note "new windows open gilded; existing windows keep their profile"

  if (( WITH_ZSH )); then
    local rc snippet
    rc="$GILDED_HOME/.zshrc"
    snippet="$GILDED_ROOT/zsh/gilded.zsh"
    [[ -f $snippet ]] || { warn "missing $snippet"; return 0; }
    if [[ -f $rc ]] && grep -q "gilded.zsh" "$rc" 2>/dev/null; then
      note ".zshrc already sources gilded.zsh"
      return 0
    fi
    file_install "$rc" "$GILDED_HOME/.zshrc.gilded-backup" 2>/dev/null || true
    if [[ -f $rc ]]; then
      manifest_put file "$rc" "$GILDED_HOME/.zshrc.gilded-backup"
      cp -p "$rc" "$GILDED_HOME/.zshrc.gilded-backup" 2>/dev/null || true
    else
      manifest_put file "$rc" "__ABSENT__"
      : > "$rc"
    fi
    {
      printf '\n# ── The Gilded Edition ─────────────────────────────\n'
      printf '# sourced by gilded-terminal.sh — remove this block to undo\n'
      printf 'source "%s"\n' "$snippet"
    } >> "$rc"
    step "~/.zshrc sources zsh/gilded.zsh"
  fi
}

cmd_remove() {
  banner "Terminal · removing Gilded Shell"
  require_macos
  local cur
  cur=$(defaults_get "$TERM_DOMAIN" "Startup Window Settings")
  if [[ $cur == "$PROFILE_NAME" ]]; then
    defaults delete "$TERM_DOMAIN" "Startup Window Settings" 2>/dev/null || true
    defaults delete "$TERM_DOMAIN" "Default Window Settings" 2>/dev/null || true
    step "default profile cleared (Terminal will prompt on next launch)"
  fi
  local rc="$GILDED_HOME/.zshrc"
  if [[ -f $rc ]] && grep -q "zsh/gilded.zsh" "$rc" 2>/dev/null; then
    python3 - "$rc" <<'PY' && step "removed the gilded block from ~/.zshrc"
import sys, re
p = sys.argv[1]
s = open(p).read()
s = re.sub(r"\n# ── The Gilded Edition.*?source \"[^\"]*zsh/gilded\.zsh\"\n", "\n", s, flags=re.S)
open(p, "w").write(s)
PY
  fi
  rm -f "$PROFILE_PLIST"
  note "the Gilded profile may still appear in Terminal's profile list — delete it there"
}

cmd_preview() {
  banner "Terminal · palette preview"
  printf '  %s\n' "$(printf '\033[48;2;10;9;8m\033[38;2;244;239;228m  ivory on lacquer                                              \033[0m')"
  printf '  %s\n' "$(printf '\033[48;2;10;9;8m\033[38;2;201;162;39m  gold on lacquer                                               \033[0m')"
  printf '  %s\n' "$(printf '\033[48;2;11;59;46m\033[38;2;244;239;228m  ivory on evergreen                                            \033[0m')"
  printf '  %s\n' "$(printf '\033[48;2;107;31;42m\033[38;2;244;239;228m  ivory on burgundy                                             \033[0m')"
  echo
  local i
  for i in 0 1 2 3 4 5 6 7; do
    printf '  %s' "$(printf "\033[48;5;%dm   " $((i)) ; printf '\033[0m')"
  done
  echo
}

case "${1:-install}" in
  install) cmd_install ;;
  remove)  cmd_remove ;;
  preview) cmd_preview ;;
  write-profile) write_profile "${2:-$PROFILE_PLIST}"; note "wrote ${2:-$PROFILE_PLIST}" ;;
  -h|--help) awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0" ;;
  *) die "unknown command: $1 (install|remove|preview)" ;;
esac
