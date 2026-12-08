#!/usr/bin/env bash
#
#  install.sh — The Gilded Edition, in one command
#
#  Walks the nine phases in order. Every phase is skippable, every phase is
#  journaled, and the whole thing can be undone with one command at the end.
#
#    ./install.sh                 # interactive: asks before each phase
#    ./install.sh --all           # non-interactive: everything
#    ./install.sh --assets-only   # just build the art library
#    ./install.sh --dry-run       # show the plan, run nothing
#    ./install.sh --no-assets     # assume art already exists (faster)
#    ./install.sh --force         # re-render art even if it is already there
#
#  Requirements: macOS 12+, Xcode Command Line Tools (for python3),
#  ImageMagick for the wallpaper forge (brew install imagemagick).
#
set -uo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "$HERE/scripts/lib/common.sh"

ALL=0
DRY=0
ASSETS_ONLY=0
SKIP_ASSETS=0
FORCE_ASSETS=0
for a in "$@"; do
  case "$a" in
    --all)         ALL=1 ;;
    --yes)         GILDED_YES=1 ;;
    --dry-run)     DRY=1 ;;
    --assets-only) ASSETS_ONLY=1 ;;
    --no-assets)   SKIP_ASSETS=1 ;;
    --force)       FORCE_ASSETS=1 ;;
    -h|--help)     awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0"; exit 0 ;;
    *) die "unknown argument: $a (try --help)" ;;
  esac
done
export GILDED_YES

run() { # run <description> <command...>
  local desc="$1"; shift
  if (( DRY )); then
    printf '  %s %s\n' "$(gild_dim 'plan')" "$desc"
    return 0
  fi
  printf '  %s %s\n' "$(gild_gold '·')" "$desc"
  "$@" || { warn "failed: $desc"; return 1; }
}

# ─────────────────────────────────────────────────────────────────────────────
print_header() {
  cat <<'HEADER'

   ◆   THE GILDED EDITION
       a software-only couture skin for macOS

       Evergreen  #0B3B2E      Burgundy  #6B1F2A
       Gold       #C9A227      Ivory     #F4EFE4

       nothing is glued to your machine. everything is reversible.

HEADER
}

phase() { # phase <number> <name>
  printf '\n  %s  %s  %s\n  %s\n\n' \
    "$(gild_gold "$1")" "$(gild_bold "$2")" \
    "$(gild_dim '──────────────────────────────────────')" "" 
}

print_header
require_macos

# ─────────────────────────────────────────────────────────────────────────────
#  Phase 0 — the palette
# ─────────────────────────────────────────────────────────────────────────────
phase 0 "Lock the palette"
if (( ! DRY )); then
  # make sure the journal exists before anything writes to it
  _gilded_init_state || die "cannot create $GILDED_STATE_DIR"
  manifest_put palette __gilded_edition__ "v1:$GILDED_EVERGREEN:$GILDED_BURGUNDY:$GILDED_GOLD:$GILDED_IVORY"
fi
note "four colours, locked in config/palette.sh"
note "evergreen field · burgundy accent · antique gold jewel · ivory text"

(( ASSETS_ONLY )) || {
  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 1 — the asset library
  # ───────────────────────────────────────────────────────────────────────────
  phase 1 "Build the asset library"
  if (( SKIP_ASSETS )); then
    note "skipped (--no-assets)"
  else
    # The repo ships its art. Re-rendering it takes ~7 minutes and produces
    # byte-identical files (the forge is deterministic), so by default we only
    # forge what is actually missing. --force re-renders everything.
    have_wall=0; have_icons=0; have_fold=0; have_snd=0
    [[ $(ls "$HERE"/wallpapers/*.jpg 2>/dev/null | wc -l) -ge 3 ]] && have_wall=1
    [[ $(ls "$HERE"/icons/*.png 2>/dev/null | wc -l) -ge 9 ]] && have_icons=1
    [[ $(ls "$HERE"/folders/*.png 2>/dev/null | wc -l) -ge 6 ]] && have_fold=1
    [[ $(ls "$HERE"/sounds/*.aiff 2>/dev/null | wc -l) -ge 3 ]] && have_snd=1
    if (( have_wall && have_icons && have_fold && have_snd )) && (( ! FORCE_ASSETS )); then
      note "art already present: 3 wallpapers, icons, folder art, 3 bells"
      note "nothing to forge (use --force to re-render)"
    elif ! command -v convert >/dev/null 2>&1 && ! command -v magick >/dev/null 2>&1; then
      warn "ImageMagick not found — the wallpaper forge will be skipped"
      note "install it with:  brew install imagemagick"
      note "the art already in the repo will be used as-is"
    else
      # Detect the machine's native resolution so the stills are pixel-exact.
      size="4k"
      if command -v system_profiler >/dev/null 2>&1; then
        res=$(system_profiler SPDisplaysDataType 2>/dev/null \
              | grep -oE '[0-9]{4} x [0-9]{3,4}' | head -1 | tr -d ' ')
        [[ -n $res ]] && size="$res"
      fi
      (( have_wall )) && (( ! FORCE_ASSETS )) || \
        run "render wallpapers (${size})" "$HERE/scripts/gilded-assets.sh" --size "$size" --only wallpapers
    fi
    (( have_snd )) && (( ! FORCE_ASSETS )) || run "synthesise bell alerts" "$HERE/scripts/gilded-sounds.sh"
    (( have_icons && have_fold )) && (( ! FORCE_ASSETS )) || \
      run "render icon set" "$HERE/scripts/gilded-assets.sh" --only icons,folders --no-forge 2>/dev/null || true
  fi

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 2 — system chrome
  # ───────────────────────────────────────────────────────────────────────────
  phase 2 "Dress the system chrome"
  if (( ALL )) || confirm "Make macOS itself wear the palette?" y; then
    run "accent + gold highlight, lacquer, clean stage" "$HERE/scripts/gilded-chrome.sh" apply
    note "log out and back in once for the accent to reach every window"
  else
    note "skipped"
  fi

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 3 — wallpaper
  # ───────────────────────────────────────────────────────────────────────────
  phase 3 "Hang the wallpapers"
  if (( ALL )) || confirm "Set the evergreen desktop picture?" y; then
    run "desktop → evergreen" "$HERE/scripts/gilded-wallpaper.sh" set evergreen
  fi
  if (( ALL )) || confirm "Stage the burgundy lock screen?" y; then
    run "lock screen → burgundy" "$HERE/scripts/gilded-wallpaper.sh" lock burgundy
  fi
  if (( ALL )) || confirm "Rotate through the day (07:30 frost, 15:00 green, 19:30 wine)?" n; then
    run "day-part schedule" "$HERE/scripts/gilded-wallpaper.sh" daypart on
  fi

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 4 — iconography
  # ───────────────────────────────────────────────────────────────────────────
  phase 4 "Iconography"
  note "icons are generated in icons/ and folders/"
  note "attach them to a folder with:"
  note "  brew install fileicon   # or: brew install folderify"
  note "  fileicon set ~/Projects icons/gilded-projects.png"
  note "restore any icon with Get Info → ⌘X on the folder icon"

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 5 — sound
  # ───────────────────────────────────────────────────────────────────────────
  phase 5 "The bell alerts"
  if (( ALL )) || confirm "Install the three Gilded bells into ~/Library/Sounds?" y; then
    run "install bells" "$HERE/scripts/gilded-sounds.sh" --install
    if (( ALL )) || confirm "Select 'Gilded Bell' as the alert sound?" y; then
      run "select alert bell" "$HERE/scripts/gilded-sounds.sh" --install --select
    fi
  fi

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 6 — ambience
  # ───────────────────────────────────────────────────────────────────────────
  phase 6 "Ambience"
  note "Night Shift, the hearth screensaver and the hot corner are GUI steps:"
  note "  Displays → Night Shift → Sunset to Sunrise, warmth ≈ 75%"
  note "  Screen Saver → Photos → 'Festive' album (add your gilded stills)"
  note "  Desktop & Dock → Hot Corners → bottom-right → Start Screen Saver"
  note "these are documented in docs/RUNBOOK.md with the exact clicks"

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 7 — ritual
  # ───────────────────────────────────────────────────────────────────────────
  phase 7 "The ritual"
  if (( ALL )) || confirm "Create the one-click Festive Mode switch?" y; then
    run "write bin/gilded-festive" "$HERE/scripts/gilded-ritual.sh" shorty
  fi
  if (( ALL )) || confirm "Run Festive Mode at 18:00 daily?" n; then
    run "schedule festive" "$HERE/scripts/gilded-ritual.sh" schedule on
  fi

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 8 — detail
  # ───────────────────────────────────────────────────────────────────────────
  phase 8 "The details"
  if (( ALL )) || confirm "Install the Gilded Shell (Terminal profile + greeting)?" y; then
    run "terminal profile" "$HERE/scripts/gilded-terminal.sh" install
  fi
  note "widgets, the Festive calendar and the account portrait are GUI steps"
  note "see docs/RUNBOOK.md → Phase 8"

  # ───────────────────────────────────────────────────────────────────────────
  #  Phase 9 — QA + reveal
  # ───────────────────────────────────────────────────────────────────────────
  phase 9 "QA + reveal"
  if (( ! DRY )); then
    note "the theme journal:"
    printf '    %s\n' "$(gild_dim "$GILDED_MANIFEST")"
    note "undo everything at any time with:"
    printf '    %s\n' "$(gild_gold "$HERE/scripts/gilded-revert.sh")"
    note "or preview the undo without touching anything:"
    printf '    %s\n' "$(gild_gold "$HERE/scripts/gilded-revert.sh" --dry-run)"
  fi
}

printf '\n  %s %s\n' "$(gild_gold '✔')" "$(gild_bold 'the machine is dressed')"
printf '  %s\n\n' "$(gild_dim 'reboot once, then walk every surface — docs/RUNBOOK.md')"
