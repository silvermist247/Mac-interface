#!/usr/bin/env bash
#
#  common.sh — shared helpers for The Gilded Edition
#  Sourced by every gilded-*.sh entry point. Do not execute directly.
#
#  Provides:
#    palette constants, colour conversion, banner/step/die, backups
#    (manifest-based, idempotent), plist read/write helpers, reload hooks.
#
#  Design rules this file enforces:
#    • every mutation is journaled to a manifest before it happens
#    • every helper is idempotent — running twice changes nothing extra
#    • nothing is user-specific — paths are derived at runtime
#
set -uo pipefail

# ─────────────────────────────────────────────────────────────────────────────
#  Palette — Phase 0. Treat as law.
# ─────────────────────────────────────────────────────────────────────────────
readonly GILDED_EVERGREEN="#0B3B2E"
readonly GILDED_BURGUNDY="#6B1F2A"
readonly GILDED_GOLD="#C9A227"
readonly GILDED_IVORY="#F4EFE4"

# Derived tones (never promote these to public docs without a reason).
# Ivory at 80% toward the noir ground — used for secondary label text on the
# lock-screen compositions and any future icon set.
readonly GILDED_IVORY_DIM="#CBC4B4"
readonly GILDED_NOIR="#0A0908"

# ─────────────────────────────────────────────────────────────────────────────
#  Paths
# ─────────────────────────────────────────────────────────────────────────────
GILDED_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly GILDED_ROOT

GILDED_HOME="${HOME:?HOME must be set}"
readonly GILDED_HOME

GILDED_STATE_DIR="${GILDED_HOME}/.gilded"
readonly GILDED_STATE_DIR
readonly GILDED_MANIFEST="${GILDED_STATE_DIR}/manifest.tsv"
readonly GILDED_BACKUP_DIR="${GILDED_STATE_DIR}/backups"
readonly GILDED_LOG="${GILDED_STATE_DIR}/gilded.log"

# ─────────────────────────────────────────────────────────────────────────────
#  Logging
# ─────────────────────────────────────────────────────────────────────────────
_gilded_init_state() {
  mkdir -p "$GILDED_STATE_DIR" "$GILDED_BACKUP_DIR" || return 1
  [[ -f $GILDED_MANIFEST ]] || printf '# action\tkey\tdetail\n' > "$GILDED_MANIFEST"
}

_gilded_log() {
  local level="$1"; shift
  [[ -d $GILDED_STATE_DIR ]] || mkdir -p "$GILDED_STATE_DIR" 2>/dev/null || return 0
  printf '%s  %-5s  %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$level" "$*" >> "$GILDED_LOG" 2>/dev/null || true
}

# Public chrome for the CLI. Colour is suppressed when stdout is not a TTY.
_c() { # _c <ansi> <text>
  if [[ -t 1 ]]; then printf '\033[%sm%s\033[0m' "$1" "$2"; else printf '%s' "$2"; fi
}
gild_gold()  { _c "38;5;179" "$*"; }
gild_green() { _c "38;5;29"  "$*"; }
gild_burg()  { _c "38;5;88"  "$*"; }
gild_dim()   { _c "2"        "$*"; }
gild_bold()  { _c "1"        "$*"; }

banner() {
  printf '\n  %s\n' "$(gild_gold '◆') $(gild_bold "$1")"
  printf '  %s\n\n' "$(gild_dim '────────────────────────────────────────────────────────────')"
}

step()  { printf '  %s %s\n' "$(gild_gold '·')" "$*"; gilded_log INFO  "$*"; }
note()  { printf '  %s %s\n' "$(gild_dim '–')" "$(gild_dim "$*")"; }
warn()  { printf '  %s %s\n' "$(gild_burg '!')" "$*"; gilded_log WARN  "$*"; }
die()   { printf '\n  %s %s\n\n' "$(gild_burg '✕')" "$*" >&2; gilded_log ERROR "$*"; exit 1; }
gilded_log() { _gilded_log "$@"; }

# ─────────────────────────────────────────────────────────────────────────────
#  Guards
# ─────────────────────────────────────────────────────────────────────────────
require_macos() {
  [[ $(uname -s) == Darwin ]] || die "This is a macOS skin — Darwin required (found $(uname -s))."
  local major minor
  major=$(sw_vers -productVersion | cut -d. -f1) || die "cannot read macOS version"
  (( major >= 12 )) || die "macOS 12 (Monterey) or later required — found $(sw_vers -productVersion)."
  note "macOS $(sw_vers -productVersion) on $(uname -m)"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1${2:+ — $2}"
}

# ─────────────────────────────────────────────────────────────────────────────
#  Colour maths
# ─────────────────────────────────────────────────────────────────────────────
# hex_to_rgb "C9A227" → sets RED GREEN BLUE (0-255) and RGB01 ("0.788 0.635 0.153")
hex_to_rgb() {
  local hex="${1#\#}"
  [[ $hex =~ ^[0-9a-fA-F]{6}$ ]] || return 1
  RED=$((16#${hex:0:2}))
  GREEN=$((16#${hex:2:2}))
  BLUE=$((16#${hex:4:2}))
  printf -v RGB01 '%.4f %.4f %.4f' \
    "$(bc_float "$RED" 255)" "$(bc_float "$GREEN" 255)" "$(bc_float "$BLUE" 255)"
}

# POSIX float division without python/ruby dependence
bc_float() {
  awk -v a="$1" -v b="$2" 'BEGIN { printf "%.4f", a / b }'
}

# hex_to_rgba "0B3B2E" 0.85 → "rgba(11,59,46,0.85)" (for SVG/HTML)
hex_to_rgba() {
  local hex="${1#\#}" alpha="${2:-1}"
  printf 'rgba(%d,%d,%d,%s)' "0x${hex:0:2}" "0x${hex:2:2}" "0x${hex:4:2}" "$alpha"
}

# ─────────────────────────────────────────────────────────────────────────────
#  Manifest — the spine of the revert engine.
#
#  Each line:  action <TAB> key <TAB> detail
#    defaults <TAB> NSGlobalDomain AppleHighlightColor <TAB> ^<space><value>
#    file     <TAB> /absolute/path <TAB> backup-path|(absent)
#    dir      <TAB> /absolute/path <TAB> created
#    app-install <TAB> /Applications/Foo.app <TAB> present|(absent)
#
#  Writing a key twice rewrites its line, so the manifest always describes
#  the *current* debt the theme owes to the pristine system — not its history.
# ─────────────────────────────────────────────────────────────────────────────
manifest_put() { # manifest_put <action> <key> <detail>
  _gilded_init_state || die "cannot create $GILDED_STATE_DIR"
  local action="$1" key="$2" detail="${3:-}"
  key="${key//$'\t'/ }"; detail="${detail//$'\t'/ }"
  detail="${detail//$'\x1f'/$'\x1e'}"   # keep US reserved for newline encoding
  local tmp
  tmp=$(mktemp "${GILDED_MANIFEST}.XXXXXX") || die "mktemp failed"
  # Drop any existing record for this action+key, keep everything else.
  awk -F'\t' -v a="$action" -v k="$key" '!( $1 == a && $2 == k )' \
    "$GILDED_MANIFEST" > "$tmp" || { rm -f "$tmp"; die "manifest rewrite failed"; }
  printf '%s\t%s\t%s\n' "$action" "$key" "$detail" >> "$tmp"
  mv "$tmp" "$GILDED_MANIFEST"
}

manifest_get() { # manifest_get <action> <key> → detail or empty
  awk -F'\t' -v a="$1" -v k="$2" '$1 == a && $2 == k { print $3; exit }' \
    "$GILDED_MANIFEST" 2>/dev/null
}

manifest_keys() { # manifest_keys <action> → keys, one per line
  awk -F'\t' -v a="$1" '$1 == a { print $2 }' "$GILDED_MANIFEST" 2>/dev/null
}

manifest_has() { [[ -n $(manifest_get "$1" "$2") ]]; }

# ─────────────────────────────────────────────────────────────────────────────
#  defaults — journaled reads/writes
# ─────────────────────────────────────────────────────────────────────────────
# defaults_get <domain> <key> → prints value; returns 1 if unset
defaults_get() {
  local d="$1"
  [[ $d == -g || $d == -globalDomain ]] && d="NSGlobalDomain"
  defaults read "$d" "$2" 2>/dev/null
}

# Record the pre-theme value exactly once per domain+key, marker in detail.
# Detail grammar:  CURRENT:<value|__ABSENT__>
defaults_snapshot() { # defaults_snapshot <domain> <key>
  local domain="$1" key="$2" current marker
  [[ $domain == -g || $domain == -globalDomain ]] && domain="NSGlobalDomain"
  marker="__GILDED_ORIG__:${domain}:${key}"
  [[ -n $(manifest_get defaults "$marker") ]] && return 0
  if current=$(defaults_get "$domain" "$key"); then
    # newlines are encoded as US (0x1f) and decoded by gilded-revert.sh
    manifest_put defaults "$marker" "CURRENT:${current//$'\n'/$'\x1f'}"
  else
    manifest_put defaults "$marker" "CURRENT:__ABSENT__"
  fi
}

defaults_set() { # defaults_set <domain> <key> <-type> <value...>
  local domain="$1" key="$2"; shift 2
  # Normalise the global domain so the journal key and the write target agree.
  local norm="$domain"
  [[ $norm == -g || $norm == -globalDomain ]] && norm="NSGlobalDomain"
  defaults_snapshot "$norm" "$key"
  defaults write "$norm" "$key" "$@" || { warn "defaults write $norm $key failed"; return 1; }
}

# ─────────────────────────────────────────────────────────────────────────────
#  Files — journaled installs
# ─────────────────────────────────────────────────────────────────────────────
# file_install <src> <dest>
# Backs up any pre-existing destination (once) and copies src over dest.
file_install() {
  local src="$1" dest="$2" backup
  [[ -e $src ]] || { warn "file_install: missing source $src"; return 1; }
  if [[ -e $dest ]]; then
    if [[ -z $(manifest_get file "$dest") ]]; then
      local base; base="$(basename "$dest")"
      backup="${GILDED_BACKUP_DIR}/$(printf '%s' "$dest" | tr '/' '_')-${base}"
      cp -p "$dest" "$backup" || { warn "backup of $dest failed"; return 1; }
      manifest_put file "$dest" "$backup"
    fi
  else
    manifest_put file "$dest" "__ABSENT__"
  fi
  mkdir -p "$(dirname "$dest")" || return 1
  cp -p "$src" "$dest" || { warn "copy $src → $dest failed"; return 1; }
  step "$(basename "$dest")"
}

dir_create() { # dir_create <path>
  local path="$1"
  if [[ -e $path ]]; then
    [[ -d $path ]] || { warn "$path exists and is not a directory"; return 1; }
    return 0
  fi
  manifest_put dir "$path" created
  mkdir -p "$path" || { warn "mkdir $path failed"; return 1; }
  step "$path"
}

# ─────────────────────────────────────────────────────────────────────────────
#  App reload hooks — no logout required for the effects we touch.
# ─────────────────────────────────────────────────────────────────────────────
reload_dock()   { killall Dock   2>/dev/null || true; }
reload_finder() { killall Finder 2>/dev/null || true; }
reload_systemui() { killall SystemUIServer 2>/dev/null || true; reload_dock; }

# Grow a plist array without duplicates: plist_array_add <domain> <key> <value>
plist_array_add() {
  local domain="$1" key="$2" value="$3" existing
  defaults_snapshot "$domain" "$key"
  existing=$(defaults read "$domain" "$key" 2>/dev/null || true)
  if [[ $existing == *"\"$value\""* || $existing == *"$value"* ]]; then
    return 0
  fi
  defaults write "$domain" "$key" -array-add "$value"
}

# ─────────────────────────────────────────────────────────────────────────────
#  Confirmation gate — destructive-ish phases opt in.
# ─────────────────────────────────────────────────────────────────────────────
confirm() { # confirm "prompt" [default:y|n]
  local prompt="$1" default="${2:-n}" reply hint
  [[ ${GILDED_YES:-0} == 1 ]] && return 0
  hint="[y/N]"; [[ $default == y ]] && hint="[Y/n]"
  [[ -t 0 ]] || return 1
  printf '  %s %s ' "$(gild_gold '?')" "$prompt $hint"
  read -r reply || return 1
  reply="${reply:-$default}"
  [[ $reply =~ ^[Yy] ]]
}

# ─────────────────────────────────────────────────────────────────────────────
#  Misc
# ─────────────────────────────────────────────────────────────────────────────
days_until() { # days_until MM-DD → whole days from today (negative in the past)
  python3 - "$1" <<'PY' 2>/dev/null || awk -v d="$1" 'BEGIN{print 0}'
import sys, datetime
m, d = map(int, sys.argv[1].split("-"))
today = datetime.date.today()
t = datetime.date(today.year, m, d)
print((t - today).days)
PY
}

current_christmas_target() {
  local y; y=$(date +%Y)
  local t="${y}-12-25"
  printf '%s\n' "$t"
}
