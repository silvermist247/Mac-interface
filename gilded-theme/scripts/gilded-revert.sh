#!/usr/bin/env bash
#
#  gilded-revert.sh — Idea 20: the Holiday Return Policy, executed
#
#  Restores every mutation the theme has ever made to this Mac, using the
#  journal written at the moment of each change. Three modes:
#
#    --dry-run     print exactly what would be restored, touch nothing
#    (default)     restore everything, keep the journal
#    --purge       restore everything, then delete ~/.gilded and the journal
#
#  What rises again:
#    • every defaults key the theme wrote, with its pre-theme value
#      (keys that were absent before are deleted, not guessed)
#    • every file or plist the theme installed, from its backup
#    • every directory the theme created, removed if empty
#    • Dock / Finder / SystemUIServer restarted so the change is visible
#
#  It is safe to run twice. It is safe to run on a Mac that was never dressed.
#  It never touches anything outside the journal.
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

DRY=0
PURGE=0
for a in "$@"; do
  case "$a" in
    --dry-run|-n) DRY=1 ;;
    --purge)      PURGE=1 ;;
    -h|--help)    awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0"; exit 0 ;;
    *) die "unknown argument: $a (--dry-run, --purge)" ;;
  esac
done

require_macos

[[ -f $GILDED_MANIFEST ]] || {
  printf '\n  %s nothing to revert — no journal at %s\n\n' "$(gild_gold '·')" "$GILDED_MANIFEST"
  exit 0
}

say() { # say <text> — respects --dry-run
  if (( DRY )); then printf '  %s %s\n' "$(gild_dim 'would')" "$*"
  else printf '  %s %s\n' "$(gild_gold '·')" "$*"; fi
}

banner "The Gilded Edition · holiday return"
(( DRY )) && note "dry run — nothing will be changed"

# ─────────────────────────────────────────────────────────────────────────────
#  1. defaults — put every captured value back
# ─────────────────────────────────────────────────────────────────────────────
# Journal records look like:
#   defaults  __GILDED_ORIG__:NSGlobalDomain:AppleHighlightColor  CURRENT:0.5 0.5 0.5
# The marker encodes domain and key so values containing spaces survive.
restore_defaults() {
  banner "Restoring preferences"
  local marker payload domain key value restored=0 skipped=0
  while IFS=$'\t' read -r action marker payload; do
    [[ $action == defaults ]] || continue
    [[ $marker == __GILDED_ORIG__:* ]] || continue
    # marker = __GILDED_ORIG__:<domain>:<key>
    local rest="${marker#__GILDED_ORIG__:}"
    domain="${rest%%:*}"
    key="${rest#*:}"
    value="${payload#CURRENT:}"
    # Undo the newline flattening the writer applied, 1:1
    value="${value//$'\x1f'/$'\n'}"

    if [[ $value == "__ABSENT__" ]]; then
      say "delete  $domain $key   (was unset)"
      if (( ! DRY )); then
        defaults delete "$domain" "$key" 2>/dev/null || true
      fi
      restored=$(( restored + 1 ))
    else
      say "write   $domain $key = $value"
      if (( ! DRY )); then
        # --type inference: if it smells numeric, let defaults decide
        if [[ $value =~ ^-?[0-9]+$ ]]; then
          defaults write "$domain" "$key" -int "$value" 2>/dev/null || \
            defaults write "$domain" "$key" "$value" 2>/dev/null || skipped=$((skipped+1))
        elif [[ $value =~ ^-?[0-9]*\.[0-9]+$ ]]; then
          defaults write "$domain" "$key" -float "$value" 2>/dev/null || skipped=$((skipped+1))
        elif [[ $value == "1" || $value == "0" ]]; then
          defaults write "$domain" "$key" -bool "$([[ $value == 1 ]] && echo true || echo false)" 2>/dev/null || skipped=$((skipped+1))
        else
          defaults write "$domain" "$key" "$value" 2>/dev/null || skipped=$((skipped+1))
        fi
      fi
      restored=$(( restored + 1 ))
    fi
  done < "$GILDED_MANIFEST"

  # The desktop picture is journaled separately as raw text because its plist
  # value is a nested dictionary that `defaults write` cannot round-trip from
  # a captured string. Restore from the saved plist if we have one.
  local dp
  dp=$(manifest_get file __desktop_picture__)
  case "$dp" in
    __ABSENT__)
      say "delete  com.apple.desktop Background   (was unset)"
      (( DRY )) || defaults delete com.apple.desktop 2>/dev/null || true
      ;;
    /)  ;; # defensive: never treat a bare slash as a backup path
    *)
      if [[ -f $dp ]]; then
        say "restore desktop picture from $dp"
        if (( ! DRY )); then
          # Recreate a minimal Background dict from the saved text if it holds
          # an ImageFilePath we can extract; otherwise ask the user to pick.
          local img
          img=$(grep -oE '/[^"]+\.(jpg|png)' "$dp" | head -1)
          if [[ -n $img && -f $img ]]; then
            defaults write com.apple.desktop Background \
              "{default = {ImageFilePath = \"$img\"; ImageFileAlias = \"\"; NewWindowsOnTop = 0;}; }" 2>/dev/null || true
          else
            warn "could not recover the original desktop picture path"
            note "saved capture: $dp — set the picture once in System Settings"
          fi
        fi
      fi
      ;;
  esac

  note "restored $restored preference(s)${skipped:+, skipped $skipped}"
}

# ─────────────────────────────────────────────────────────────────────────────
#  2. files — put back, or delete
# ─────────────────────────────────────────────────────────────────────────────
restore_files() {
  banner "Restoring files"
  local action path detail removed=0
  while IFS=$'\t' read -r action path detail; do
    [[ $action == file ]] || continue
    [[ $path == __desktop_picture__ ]] && continue   # handled above
    [[ $path == __wallpaper_style__ ]] && continue    # bookkeeping only
    case "$detail" in
      __ABSENT__)
        say "remove  $path"
        if (( ! DRY )) && [[ -e $path ]]; then
          rm -f -- "$path" && removed=$((removed+1))
        fi
        ;;
      /)
        warn "skipping suspicious backup path for $path"
        ;;
      *)
        if [[ -f $detail ]]; then
          say "restore $path  ← $detail"
          if (( ! DRY )); then
            mkdir -p "$(dirname "$path")" 2>/dev/null
            cp -p "$detail" "$path" || warn "could not restore $path"
          fi
        else
          warn "missing backup for $path ($detail)"
        fi
        ;;
    esac
  done < "$GILDED_MANIFEST"
  (( DRY )) || note "removed $removed file(s)"
}

# ─────────────────────────────────────────────────────────────────────────────
#  3. directories and LaunchAgents
# ─────────────────────────────────────────────────────────────────────────────
restore_dirs() {
  banner "Removing created folders"
  local action path
  while IFS=$'\t' read -r action path _; do
    [[ $action == dir ]] || continue
    say "rmdir   $path"
    if (( ! DRY )); then
      rmdir -- "$path" 2>/dev/null || note "kept $path (not empty)"
    fi
  done < "$GILDED_MANIFEST"
}

restore_agents() {
  banner "Unloading scheduled agents"
  local f label
  for f in "$GILDED_HOME"/Library/LaunchAgents/com.gilded.*.plist; do
    [[ -f $f ]] || continue
    label=$(basename "$f" .plist)
    say "bootout $label"
    if (( ! DRY )); then
      launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
      launchctl unload -w "$f" 2>/dev/null || true
      rm -f -- "$f"
    fi
  done
}

restore_sounds() {
  banner "Removing bespoke alert sounds"
  local f
  for f in "$GILDED_HOME"/Library/Sounds/Gilded*.aiff "$GILDED_HOME"/Library/Sounds/Gilded*.caf; do
    [[ -f $f ]] || continue
    say "rm      $f"
    (( DRY )) || rm -f -- "$f"
  done
}

# ─────────────────────────────────────────────────────────────────────────────
#  4. restart what needs a nudge
# ─────────────────────────────────────────────────────────────────────────────
refresh_ui() {
  (( DRY )) && return 0
  banner "Reloading the shell"
  step "Dock"
  reload_dock
  step "Finder"
  reload_finder
  step "menu bar"
  reload_systemui
  step "WallpaperAgent"
  killall WallpaperAgent 2>/dev/null || true
  note "log out and back in once to fully unsee the gold"
}

# ─────────────────────────────────────────────────────────────────────────────
#  RUN
# ─────────────────────────────────────────────────────────────────────────────
gilded_log INFO "revert requested (dry=$DRY purge=$PURGE)"
restore_defaults
restore_files
restore_agents
restore_sounds
restore_dirs
refresh_ui

if (( PURGE && ! DRY )); then
  banner "Purging the journal"
  # keep a copy of the log — it is a receipt, not a secret
  cp -f "$GILDED_LOG" "$GILDED_HOME/Desktop/gilded-log-$(date +%Y%m%d).txt" 2>/dev/null || true
  rm -rf -- "$GILDED_STATE_DIR"
  step "removed $GILDED_STATE_DIR"
fi

printf '\n  %s %s\n\n' "$(gild_gold '✔')" "$( (( DRY )) && echo 'dry run complete — nothing changed' || echo 'the machine is undressed' )"
(( DRY )) || note "one reboot completes the illusion of having never happened"
