# The Gilded Edition — palette
# Phase 0. Four colours, non-negotiable.
#
# Sourced by every script in this theme — both as shell variables and as
# zsh-compatible exports. Read by `gilded-terminal.sh` when it builds the
# Terminal profile, and by the wallpaper forge when it renders foil.
#
# If you change a colour here, everything downstream follows: run
# ./scripts/gilded-assets.sh --only wallpapers to re-render the stills.

# NB: GILDED_EVERGREEN / BURGUNDY / GOLD / IVORY are declared readonly in
# scripts/lib/common.sh, which is always sourced first. Re-use, don't redefine.
: "${GILDED_EVERGREEN:=#0B3B2E}"
: "${GILDED_BURGUNDY:=#6B1F2A}"
: "${GILDED_GOLD:=#C9A227}"
: "${GILDED_IVORY:=#F4EFE4}"

# Derived tones for iconography and Terminal. Darker and lighter steps of the
# same four, so nothing in the theme leaves the palette.
GILDED_EVERGREEN_DEEP="#04160E"
GILDED_EVERGREEN_LIFT="#16593F"
GILDED_BURGUNDY_DEEP="#1B060A"
GILDED_BURGUNDY_LIFT="#8A2A38"
GILDED_GOLD_BRIGHT="#F2DFA4"
GILDED_GOLD_DEEP="#7E6012"
GILDED_NOIR_TONE="#0A0908"

# Hextech (Phase 0b). The Arcane pass adds a cold light-source colour. It is
# used ONLY for emitted light and arcane script — the four Phase-0 colours
# remain the whole composition, so the palette is still four plus one glow.
GILDED_HEXTECH="#6FB3C9"
GILDED_HEXTECH_DEEP="#2E5F73"
GILDED_HEXTECH_CORE="#C8ECF5"
GILDED_ASH="#2A2A28"

# Derived RGB triplets for defaults / ANSI (r g b, 0-255)
GILDED_RGB_EVERGREEN="11 59 46"
GILDED_RGB_BURGUNDY="107 31 42"
GILDED_RGB_GOLD="201 162 39"
GILDED_RGB_IVORY="244 239 228"
GILDED_RGB_NOIR="10 9 8"
GILDED_RGB_ASH="42 42 40"

export GILDED_EVERGREEN_DEEP GILDED_EVERGREEN_LIFT
export GILDED_BURGUNDY_DEEP GILDED_BURGUNDY_LIFT
export GILDED_GOLD_BRIGHT GILDED_GOLD_DEEP
export GILDED_NOIR_TONE GILDED_ASH
export GILDED_RGB_EVERGREEN GILDED_RGB_BURGUNDY GILDED_RGB_GOLD
export GILDED_RGB_IVORY GILDED_RGB_NOIR GILDED_RGB_ASH
