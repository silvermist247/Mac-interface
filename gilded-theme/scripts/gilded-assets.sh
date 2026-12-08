#!/usr/bin/env bash
#
#  gilded-assets.sh — Phase 1: build the asset library
#
#  Generates, from code, the whole Gilded Edition asset shelf:
#
#    wallpapers/gilded-{evergreen,burgundy,ivory}-<size>.jpg|png
#    wallpapers/lockscreen/gilded-*-lock-<size>.jpg
#    icons/gilded-<glyph>[-burgundy].png         (1024² folder/app art)
#    folders/<Name>[.<ext>].png                  (folderify/custom-icon art)
#    sounds/*.aiff                               (via gilded-sounds.sh)
#
#  Deterministic: same seed ⇒ same art. Palette-locked to Phase 0.
#  Requires ImageMagick (`brew install imagemagick`) and awk — both stock
#  or one Homebrew formula away. Runs on macOS; also runs on Linux so the
#  art can be previewed in CI.
#
#  Usage:
#    ./scripts/gilded-assets.sh [--size 4k|5k|1440p|1080p|WxH]
#                               [--only wallpapers,icons,folders,sounds]
#                               [--seed N] [--out DIR]
#    ./scripts/gilded-assets.sh --only wallpapers --size 1440p --out ~/Desktop/preview
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

SIZE_PRESET="4k"
ONLY="wallpapers,icons,folders,sounds"
SEED=1225
OUT=""

while (( $# )); do
  case "$1" in
    --size)  SIZE_PRESET="${2:?}"; shift 2 ;;
    --only)  ONLY="${2:?}";        shift 2 ;;
    --seed)  SEED="${2:?}";        shift 2 ;;
    --no-forge) shift ;;   # icons/folders never need the wallpaper forge
    --out)   OUT="${2:?}";         shift 2 ;;
    -h|--help)
      awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0"
      exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done

[[ -n $OUT ]] || OUT="$GILDED_ROOT"
require_cmd awk
require_cmd mkdir

IM="convert"
if command -v magick >/dev/null 2>&1; then IM="magick"; fi
readonly IM

case "$SIZE_PRESET" in
  5k)    W=5120; H=2880 ;;
  4k)    W=3840; H=2160 ;;
  qhd|1440p) W=2560; H=1440 ;;
  fhd|1080p) W=1920; H=1080 ;;
  *x*)   W="${SIZE_PRESET%x*}"; H="${SIZE_PRESET#*x}" ;;
  *) die "unknown --size: $SIZE_PRESET (5k, 4k, 1440p, 1080p or WxH)" ;;
esac
[[ $W =~ ^[0-9]+$ && $H =~ ^[0-9]+$ ]] || die "bad size ${W}x${H}"
S=$(awk -v w="$W" 'BEGIN { printf "%.4f", w / 3840 }')
readonly S

WORK="$(mktemp -d "${TMPDIR:-/tmp}/gilded.XXXXXX")" || die "mktemp failed"
trap 'rm -rf -- "$WORK"' EXIT

readonly MOTIF="$GILDED_ROOT/scripts/lib/motif.awk"
readonly WP_DIR="$OUT/wallpapers"
readonly LOCK_DIR="$OUT/wallpapers/lockscreen"
readonly ICON_DIR="$OUT/icons"
readonly FOLDER_DIR="$OUT/folders"
mkdir -p "$WP_DIR" "$LOCK_DIR" "$ICON_DIR" "$FOLDER_DIR" || die "cannot write into $OUT"

want() { [[ ",$ONLY," == *",$1,"* ]]; }

banner "The Gilded Edition · asset forge"
note "output  $OUT"
note "canvas  ${W}×${H}   scale ×${S}   seed ${SEED}"
note "engine  $($IM -version | head -1)"

# ─────────────────────────────────────────────────────────────────────────────
#  If ImageMagick is missing, lay down the recipe and stop politely.
# ─────────────────────────────────────────────────────────────────────────────
if ! command -v "$IM" >/dev/null 2>&1; then
  warn "ImageMagick is not installed."
  note "Install it with:   brew install imagemagick"
  note "Then re-run:       ./scripts/gilded-assets.sh --size $SIZE_PRESET"
  note "The wallpapers are optional — every other phase works without them."
  exit 0
fi

# ─────────────────────────────────────────────────────────────────────────────
#  Image primitives
#
#  Performance note: every soft shape is drawn at 1/4 resolution and scaled up.
#  A gaussian at 4K radius costs seconds; at 1/4 it costs milliseconds and is
#  visually identical because it is upscaled anyway. Only grain and line art
#  are rendered at full resolution.
# ─────────────────────────────────────────────────────────────────────────────
SW=$(( W / 4 )); SH=$(( H / 4 ))          # soft-canvas size
readonly SW SH

# soft_blob <out> <fill> <cx%> <cy%> <rx%> <ry%> <blur-at-4K>
soft_blob() {
  local out="$1" fill="$2" cx="$3" cy="$4" rx="$5" ry="$6" bl="$7" r
  r=$(awk -v b="$bl" 'BEGIN{ printf "%.1f", b/4 }')
  "$IM" -size "${SW}x${SH}" xc:none -fill "$fill" \
    -draw "ellipse $(( SW*cx/100 )),$(( SH*cy/100 )) $(( SW*(cx+rx)/100 )),$(( SH*(cy+ry)/100 )) 0,360" \
    -blur 0x"$r" "$out" || return 1
}

# fill_canvas <out> <hex-hi> <hex-lo> <rotate>
fill_canvas() {
  local out="$1" hi="$2" lo="$3" rot="${4:-0}"
  if (( rot == 0 )); then
    "$IM" -size "${W}x${H}" gradient:"$hi-$lo" "$out"
  else
    "$IM" -size "$(( W + H ))"x"$(( W + H ))" gradient:"$hi-$lo" -distort SRT "$rot" \
      -gravity center -crop "${W}x${H}+0+0" +repage "$out"
  fi
}

# Gold foil plate: luminance field → 3-stop gold LUT, brushed + soft-lit.
make_foil() { # make_foil <out>
  local out="$1" lut="$WORK/foil-lut.png" field="$WORK/foil-field.png" brush="$WORK/foil-brush.png"
  "$IM" -size 1x96 gradient:'#5E440C-#C9A227' -size 1x96 gradient:'#C9A227-#F6E7B8' \
    -append -colorspace sRGB "$lut" || return 1
  "$IM" -size "${SW}x${SH}" gradient:'#2A2A2A-#E4E4E4' -distort SRT -14 +repage \
    -resize "${W}x${H}!" -auto-level "$field" || return 1
  "$IM" -size "${W}x${H}" xc:black -seed "$SEED" -attenuate 0.95 +noise Gaussian \
    -colorspace Gray -motion-blur 0x2+90 -auto-level -level 45%,55% \
    -evaluate multiply 0.26 "$brush" || return 1
  "$IM" "$field" "$brush" -compose screen -composite "$lut" -clut -modulate 103,104,100 "$out"
}

# Velvet: deep gradient + raking light + nap grain
make_velvet() { # make_velvet <out> <hi> <lo> <light-rgba>
  local out="$1" hi="$2" lo="$3" light="$4"
  fill_canvas "$WORK/v0.png" "$hi" "$lo" 10 || return 1
  soft_blob "$WORK/v1s.png" "$light" 24 2 62 56 34 || return 1
  "$IM" "$WORK/v1s.png" -resize "${W}x${H}!" "$WORK/v1.png" || return 1
  "$IM" "$WORK/v0.png" "$WORK/v1.png" -compose screen -composite "$WORK/v2.png" || return 1
  "$IM" -size "${W}x${H}" xc:black -seed "$SEED" -attenuate 0.34 +noise Gaussian \
    -colorspace Gray -blur 0x0.45 -auto-level -level 45.5%,54.5% "$WORK/vnap.png" || return 1
  "$IM" "$WORK/v2.png" "$WORK/vnap.png" -compose softlight -composite \
    -modulate 101,110,100 "$out"
}

# Silk: burgundy drape with diagonal folds
make_silk() { # make_silk <out> <mid> <lo>
  local out="$1" mid="$2" lo="$3" i x0 x1
  fill_canvas "$WORK/s0.png" "$mid" "$lo" 0 || return 1
  "$IM" -size "${W}x${H}" xc:black "$WORK/sfolds.png"
  for i in 1 2 3 4 5 6; do
    x0=$(( W * (4 + i*14) / 100 )); x1=$(( x0 + W * (8 + i % 3 * 5) / 100 ))
    soft_poly "$WORK/sf$i.png" "rgba(255,216,216,0.085)" 22 \
      "$x0,0" "$x1,0" "$(( x1 - W*20/100 )),$H" "$(( x0 - W*20/100 )),$H" || return 1
    "$IM" "$WORK/sfolds.png" "$WORK/sf$i.png" -compose plus -composite "$WORK/sfolds.png" || return 1
  done
  soft_blob "$WORK/s2s.png" 'rgba(236,150,150,0.20)' 26 -4 60 44 28 || return 1
  "$IM" "$WORK/s2s.png" -resize "${W}x${H}!" "$WORK/s2.png" || return 1
  "$IM" "$WORK/s0.png" "$WORK/sfolds.png" -compose screen -composite \
    "$WORK/s2.png" -compose screen -composite "$WORK/s3.png" || return 1
  "$IM" -size "${W}x${H}" xc:black -seed "$((SEED+1))" -attenuate 0.24 +noise Gaussian \
    -colorspace Gray -blur 0x0.55 -auto-level -level 46.5%,53.5% "$WORK/snap.png" || return 1
  "$IM" "$WORK/s3.png" "$WORK/snap.png" -compose softlight -composite -modulate 104,112,100 "$out"
}

# soft_poly <out> <fill> <blur-4k> x0,y0 x1,y1 x2,y2 x3,y3 ...
# Polygon coordinates are given as comma pairs, drawn at 1/4 res, blurred,
# then upscaled — cheap soft light wedges.
soft_poly() {
  local out="$1" fill="$2" bl="$3"; shift 3
  local pts="" p x y
  for p in "$@"; do
    x="${p%%,*}"; y="${p##*,}"
    pts+="$(( x * SW / W )),$(( y * SH / H )) "
  done
  "$IM" -size "${SW}x${SH}" xc:none -fill "$fill" \
    -draw "polygon ${pts% }" \
    -blur 0x"$(awk -v b="$bl" 'BEGIN{printf "%.1f", b/4}')" \
    -resize "${W}x${H}!" "$out"
}

# Ivory frost paper — warm white, gentle blued shadow in one corner only,
# laid-paper fibre. No large soft shapes: they read as bruising at 5K.
make_ivory() { # make_ivory <out>
  local out="$1"
  fill_canvas "$WORK/i0.png" '#FFFDF7' '#F4EDDD' -5 || return 1
  # one corner of cool air (bottom-right), kept faint
  soft_blob "$WORK/i1s.png" 'rgba(160,188,198,0.10)' 96 104 34 32 34 || return 1
  "$IM" "$WORK/i1s.png" -resize "${W}x${H}!" "$WORK/i1.png" || return 1
  "$IM" "$WORK/i0.png" "$WORK/i1.png" -compose multiply -composite "$WORK/i3.png" || return 1
  # laid-paper fibre: two octaves
  "$IM" -size "${W}x${H}" xc:gray50 -seed 991 -attenuate 0.16 +noise Gaussian \
    -colorspace Gray -blur 0x0.3 "$WORK/if1.png" || return 1
  "$IM" -size "${W}x${H}" xc:gray50 -seed 77 -attenuate 0.22 +noise Gaussian \
    -colorspace Gray -motion-blur 0x3+3 "$WORK/if2.png" || return 1
  "$IM" "$WORK/i3.png" "$WORK/if1.png" -compose softlight -composite \
    "$WORK/if2.png" -compose softlight -composite -modulate 100,103,100 "$out"
}

# White-on-black mask from the motif library
render_mask() { # render_mask <style> <variant> <out>
  local style="$1" variant="$2" out="$3"
  awk -v style="$style" -v variant="$variant" -v W="$W" -v H="$H" -v S="$S" \
      -v SEED="$SEED" -f "$MOTIF" > "$WORK/mask.mvg" || return 1
  # ImageMagick 6 mishandles a frame rectangle drawn after "fill none" state
  # (it reverse-fills). Render the frame separately and screen them together.
  grep -v '^rectangle ' "$WORK/mask.mvg" > "$WORK/mask-art.mvg"
  "$IM" -size "${W}x${H}" xc:black -draw "@$WORK/mask-art.mvg" "$WORK/mask-art.png" || return 1
  local m
  m=$(awk -v W="$W" 'BEGIN { printf "%.2f", W * 0.031 }')
  "$IM" -size "${W}x${H}" xc:black \
    -stroke "rgba(255,255,255,0.55)" -strokewidth "$(awk -v W="$W" 'BEGIN{printf "%.2f", W*0.0004}')" -fill none \
    -draw "rectangle ${m},${m} $(awk -v W="$W" -v m="$m" 'BEGIN{printf "%.2f", W-m}'),$(awk -v H="$H" -v m="$m" 'BEGIN{printf "%.2f", H-m}')" \
    "$WORK/mask-frame.png" || return 1
  "$IM" "$WORK/mask-art.png" "$WORK/mask-frame.png" -compose screen -composite "$out"
}

# Composite a serif monogram into the mask. Text is rendered as a label and
# screened on — IM's text-in-draw is unreliable across versions.
stamp_monogram() { # stamp_monogram <mask.png> <cx> <cy> <ptsize> <text> <opacity>
  local mask="$1" cx="$2" cy="$3" ptsize="$4" text="$5" op="${6:-0.85}"
  "$IM" -background none -fill white -font DejaVu-Serif \
    -pointsize "$ptsize" label:"$text" "$WORK/mono.png" || return 1
  local mw mh x y
  mw=$(identify -format '%w' "$WORK/mono.png"); mh=$(identify -format '%h' "$WORK/mono.png")
  "$IM" "$WORK/mono.png" -channel A -evaluate multiply "$op" +channel "$WORK/mono-o.png" || return 1
  x=$(awk -v c="$cx" -v w="$mw" 'BEGIN{printf "%.0f", c - w/2}')
  y=$(awk -v c="$cy" -v h="$mh" 'BEGIN{printf "%.0f", c - h/2}')
  "$IM" "$mask" "$WORK/mono-o.png" -geometry "+${x}+${y}" -compose screen -composite "$mask"
}

# Foil the mask onto the base, with a soft gold bloom underneath
foil_compose() { # foil_compose <base> <mask> <out> <glow> <blur-at-4K>
  local base="$1" mask="$2" out="$3" glow="${4:-0.32}" blur="${5:-20}"
  "$IM" "$WORK/foil.png" "$mask" -alpha off -compose CopyOpacity -composite \
    "$WORK/foil-cut.png" || return 1
  # bloom is computed at quarter res then lifted — cheap and smooth
  "$IM" "$mask" -resize "${SW}x${SH}!" -blur 0x"$(awk -v b="$blur" 'BEGIN{printf "%.1f", b/4}')" \
    -level 0,42% -resize "${W}x${H}!" -alpha off "$WORK/glowmask.png" || return 1
  "$IM" "$WORK/foil.png" "$WORK/glowmask.png" -alpha off -compose CopyOpacity -composite \
    -channel A -evaluate multiply "$glow" +channel "$WORK/glow-cut.png" || return 1
  "$IM" "$base" "$WORK/glow-cut.png" -compose screen -composite \
    "$WORK/foil-cut.png" -compose over -composite "$out"
}

add_sheens() { # add_sheens <in> <out>
  local in="$1" out="$2"
  soft_poly "$WORK/sh1.png" 'rgba(255,250,232,0.05)' 70 \
    "$((W*8/100)),0" "$((W*20/100)),0" "$((W*44/100)),$H" "$((W*32/100)),$H" || return 1
  soft_poly "$WORK/sh2.png" 'rgba(255,250,232,0.035)' 70 \
    "$((W*28/100)),0" "$((W*35/100)),0" "$((W*59/100)),$H" "$((W*52/100)),$H" || return 1
  "$IM" "$in" "$WORK/sh1.png" -compose screen -composite "$WORK/sh2.png" -compose screen -composite "$out"
}

add_vignette() { # add_vignette <in> <out> <corner-multiplier 0..1>
  local in="$1" out="$2" floor="${3:-0.55}" lift
  # radial-gradient paints the *circle*; -flatten extends the outermost stop
  # so corners are black. Colorising toward white by `floor` yields a
  # multiplier of 1.0 at centre and `floor` in the corners.
  lift=$(awk -v f="$floor" 'BEGIN{ printf "%.0f", f*100 }')
  "$IM" -size "${SW}x${SH}" radial-gradient:'#ffffff-#000000' -flatten \
    -fill '#ffffff' -colorize "$lift" -resize "${W}x${H}!" "$WORK/vig.png" || return 1
  "$IM" "$in" "$WORK/vig.png" -compose multiply -composite "$out"
}

# ─────────────────────────────────────────────────────────────────────────────
#  The three stills
# ─────────────────────────────────────────────────────────────────────────────
render_still() { # render_still <evergreen|burgundy|ivory> <desktop|lock> <out.jpg>
  local style="$1" variant="$2" out="$3" base="$WORK/base.png" mask="$WORK/mask.png" glow=0.30
  case "$style" in
    evergreen) make_velvet "$base" '#16593F' '#04160E' 'rgba(120,214,168,0.14)' || return 1 ;;
    burgundy)  make_silk   "$base" '#521722' '#1B060A' || return 1 ;;
    ivory)     make_ivory  "$base" || return 1 ;;
    *) die "unknown style $style" ;;
  esac
  make_foil "$WORK/foil.png" || return 1
  render_mask "$style" "$variant" "$mask" || return 1
  case "$style:$variant" in
    evergreen:desktop) stamp_monogram "$mask" $(( W*848/1000 )) $(( H*470/1000 )) $(( W*22/1000 )) "MMXXV" 0.88 ;;
    evergreen:lock)    ;;
    burgundy:desktop)  stamp_monogram "$mask" $(( W*822/1000 )) $(( H*500/1000 )) $(( W*21/1000 )) "MMXXV" 0.80 ;;
    ivory:desktop)     ;;
    *) ;;
  esac
  case "$style:$variant" in
    evergreen:*) glow=0.30 ;;
    burgundy:*)  glow=0.26 ;;
    ivory:*)     glow=0.16 ;;
  esac
  if [[ $style == ivory ]]; then
    # pale paper needs a deeper, redder gold to hold its line
    "$IM" -size 1x96 gradient:'#3F2C04-#7E5F10' -size 1x96 gradient:'#7E5F10-#B8952E' \
      -append -colorspace sRGB "$WORK/lut-ivory.png" || return 1
    "$IM" "$WORK/foil.png" "$WORK/lut-ivory.png" -clut "$WORK/foil-tmp.png" && mv "$WORK/foil-tmp.png" "$WORK/foil.png"
  fi
  foil_compose "$base" "$mask" "$WORK/foiled.png" "$glow" 22 || return 1
  add_sheens "$WORK/foiled.png" "$WORK/sheened.png" || return 1
  case "$style" in
    evergreen) add_vignette "$WORK/sheened.png" "$WORK/out.png" 0.52 || return 1 ;;
    burgundy)  add_vignette "$WORK/sheened.png" "$WORK/out.png" 0.50 || return 1 ;;
    ivory)     add_vignette "$WORK/sheened.png" "$WORK/out.png" 0.94 || return 1 ;;
  esac
  "$IM" "$WORK/out.png" -colorspace sRGB -depth 8 -filter Lanczos \
    -unsharp 0x0.55+0.30+0.02 -strip -quality 93 "$out"
}

wallpaper_pass() {
  banner "Wallpapers"
  local tag="$SIZE_PRESET" s v name
  for s in evergreen burgundy ivory; do
    for v in desktop lock; do
      name="gilded-${s}${v:+$( [[ $v == lock ]] && echo -lock )}-${tag}"
      if [[ $v == lock ]]; then
        render_still "$s" lock "$LOCK_DIR/${name}.jpg" || die "render failed: ${s} lock"
        note "lockscreen/${name}.jpg  $(du -k "$LOCK_DIR/${name}.jpg" | cut -f1) KB"
      else
        render_still "$s" desktop "$WP_DIR/${name}.jpg" || die "render failed: ${s}"
        # A lossless master is useful for screensaver-quality re-use but is
        # regenerable, so it is git-ignored rather than shipped.
        if [[ ${GILDED_KEEP_PNG:-0} == 1 ]]; then
          cp -f "$WORK/out.png" "$WP_DIR/${name}.png" 2>/dev/null || true
        fi
        step "${name}.jpg  ${W}×${H} · $(du -k "$WP_DIR/${name}.jpg" | cut -f1) KB"
      fi
    done
  done
}

# ─────────────────────────────────────────────────────────────────────────────
#  ICONS — 1024² folder art, gold field / evergreen field, monogram medallion
#  Every icon is drawn as vector primitives then trimmed to the macOS icon
#  safe area. Naming follows folderify conventions: <Name>.png or <Name>.<ext>
# ─────────────────────────────────────────────────────────────────────────────
icon_svg() { # icon_svg <out.svg> <variant gold|evergreen> <glyph-text> <glyph-mode monogram|tree|note|flame>
  local out="$1" variant="$2" glyph="$3" mode="$4"
  local field ring text bg fg accent
  if [[ $variant == gold ]]; then
    bg="#C9A227"; fg="#0B3B2E"; accent="#F4EFE4"; ring="#8A6A18"
  else
    bg="#0B3B2E"; fg="#C9A227"; accent="#F4EFE4"; ring="#C9A227"
  fi
  {
    printf '<?xml version="1.0" encoding="UTF-8"?>\n'
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
    printf '  <defs>\n'
    printf '    <linearGradient id="f" x1="0" y1="0" x2="1" y2="1">\n'
    if [[ $variant == gold ]]; then
      printf '      <stop offset="0" stop-color="#E9D48E"/><stop offset="0.45" stop-color="#C9A227"/><stop offset="1" stop-color="#8E6E19"/>\n'
    else
      printf '      <stop offset="0" stop-color="#14533C"/><stop offset="0.55" stop-color="#0B3B2E"/><stop offset="1" stop-color="#05170F"/>\n'
    fi
    printf '    </linearGradient>\n'
    printf '    <radialGradient id="g" cx="0.5" cy="0.28" r="0.75">\n'
    printf '      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.20"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>\n'
    printf '    </radialGradient>\n'
    printf '  </defs>\n'
    printf '  <rect x="76" y="76" width="872" height="872" rx="196" fill="url(#f)"/>\n'
    printf '  <rect x="76" y="76" width="872" height="872" rx="196" fill="url(#g)"/>\n'
    printf '  <rect x="104" y="104" width="816" height="816" rx="172" fill="none" stroke="%s" stroke-opacity="0.55" stroke-width="4"/>\n' "$ring"
    case "$mode" in
      monogram)
        printf '  <circle cx="512" cy="512" r="268" fill="none" stroke="%s" stroke-opacity="0.85" stroke-width="7"/>\n' "$fg"
        printf '  <circle cx="512" cy="512" r="238" fill="none" stroke="%s" stroke-opacity="0.40" stroke-width="3"/>\n' "$fg"
        printf '  <text x="512" y="512" font-family="Didot, Baskerville, Georgia, serif" font-size="190" letter-spacing="6" fill="%s" text-anchor="middle" dominant-baseline="central">%s</text>\n' "$fg" "$glyph"
        ;;
      tree)
        printf '  <g stroke="%s" stroke-width="9" stroke-linecap="round" fill="none">\n' "$fg"
        printf '    <path d="M512 300 L512 700"/>\n'
        printf '    <path d="M512 380 L400 300"/><path d="M512 380 L624 300"/>\n'
        printf '    <path d="M512 500 L380 400"/><path d="M512 500 L644 400"/>\n'
        printf '    <path d="M512 620 L360 500"/><path d="M512 620 L664 500"/>\n'
        printf '  </g>\n'
        printf '  <g fill="%s"><circle cx="512" cy="700" r="16"/><circle cx="512" cy="286" r="12"/></g>\n' "$fg"
        ;;
      note)
        printf '  <g fill="none" stroke="%s" stroke-width="10" stroke-linejoin="round">\n' "$fg"
        printf '    <path d="M430 640 V330 L700 270 V580"/>\n'
        printf '    <ellipse cx="386" cy="650" rx="52" ry="38" fill="%s"/>\n' "$fg"
        printf '    <ellipse cx="656" cy="590" rx="52" ry="38" fill="%s"/>\n' "$fg"
        printf '  </g>\n'
        ;;
      flame)
        printf '  <path d="M512 268 C560 380 660 420 660 540 C660 640 594 712 512 712 C430 712 364 640 364 540 C364 470 404 430 448 392 C452 452 486 470 508 470 C516 400 494 330 512 268 Z" fill="%s" fill-opacity="0.95"/>\n' "$fg"
        printf '  <path d="M512 470 C532 520 580 540 580 592 C580 636 550 664 512 664 C474 664 444 636 444 592 C444 556 466 534 490 512 C492 540 508 548 518 548 C522 514 506 496 512 470 Z" fill="%s" fill-opacity="0.9"/>\n' "$accent"
        ;;
    esac
    printf '</svg>\n'
  } > "$out"
}

icon_png() { # icon_png <out.png> <variant gold|emerald> <glyph> <mode>
  local out="$1" variant="$2" glyph="$3" mode="$4"
  local grad_stops field ring ink light
  if [[ $variant == gold ]]; then
    grad_stops="#F0DFA6-#C9A227-#7E6012"; ring="#8A6A18"; ink="#0B3B2E"; light="#FFF6D8"
  else
    grad_stops="#1B6350-#0B3B2E-#03110B"; ring="#C9A227"; ink="#C9A227"; light="#3EA57F"
  fi
  local hi="${grad_stops%%-*}"; local rest="${grad_stops#*-}"; local mid="${rest%%-*}"; local lo="${rest#*-}"

  # base plate: vertical gradient inside a rounded rect, drawn at 1024 with
  # IM primitives only — no SVG/rsvg dependency, identical on IM6 and IM7.
  "$IM" -size 1024x1024 gradient:"$hi-$mid" "$WORK/iplate0.png" || return 1
  "$IM" -size 1024x1024 gradient:"$mid-$lo" "$WORK/iplate1.png" || return 1
  "$IM" "$WORK/iplate0.png" -gravity north -crop 1024x512+0+0 +repage "$WORK/iplate-top.png" || return 1
  "$IM" "$WORK/iplate1.png" -gravity south -crop 1024x512+0+0 +repage "$WORK/iplate-bot.png" || return 1
  "$IM" "$WORK/iplate-top.png" "$WORK/iplate-bot.png" -append "$WORK/iplate.png" || return 1
  # rounded-rect mask
  "$IM" -size 1024x1024 xc:none -fill white -draw "roundrectangle 0,0 1023,1023 196,196" "$WORK/imask.png" || return 1
  "$IM" "$WORK/iplate.png" "$WORK/imask.png" -alpha off -compose CopyOpacity -composite "$WORK/iplate.png" || return 1
  # top sheen
  "$IM" -size 1024x1024 xc:none -fill 'rgba(255,255,255,0.16)' \
    -draw "ellipse 512,300 620,300 0,360" -blur 0x90 "$WORK/isheen.png" || return 1
  "$IM" "$WORK/iplate.png" "$WORK/isheen.png" -compose over -composite "$WORK/i0.png" || return 1
  # inner hairline
  "$IM" "$WORK/i0.png" -stroke "$ring" -strokewidth 3 -fill none \
    -draw "roundrectangle 44,44 980,980 170,170" "$WORK/i1.png" || return 1

  # glyph
  case "$mode" in
    monogram)
      "$IM" -background none -fill "$ink" -font DejaVu-Serif -pointsize 300 label:"$glyph" "$WORK/iglyph.png" || return 1
      "$IM" "$WORK/iglyph.png" -resize 460x460 "$WORK/iglyph-r.png" || return 1
      local gw gh gx gy
      gw=$(identify -format '%w' "$WORK/iglyph-r.png"); gh=$(identify -format '%h' "$WORK/iglyph-r.png")
      gx=$(( (1024 - gw) / 2 )); gy=$(( (1024 - gh) / 2 ))
      ;;
    note)
      "$IM" -size 1024x1024 xc:none -stroke "$ink" -strokewidth 22 -fill none \
        -draw "path 'M 420,660 V 330 L 700,270 V 600'" "$WORK/iglyph-r.png" || return 1
      "$IM" "$WORK/iglyph-r.png" -fill "$ink" -draw "ellipse 380,668 60,44 0,360" \
        -draw "ellipse 660,608 60,44 0,360" "$WORK/iglyph-r.png" || return 1
      printf -v gx '%d' 0; gy=0
      ;;
    tree)
      "$IM" -size 1024x1024 xc:none -stroke "$ink" -strokewidth 18 -fill none \
        -draw "line 512,300 512,700" \
        -draw "line 512,360 400,290" -draw "line 512,360 624,290" \
        -draw "line 512,470 390,380" -draw "line 512,470 634,380" \
        -draw "line 512,580 370,490" -draw "line 512,580 654,490" \
        -fill "$ink" -stroke none -draw "circle 512,712 512,734" "$WORK/iglyph-r.png" || return 1
      printf -v gx '%d' 0; gy=0
      ;;
    flame)
      "$IM" -size 1024x1024 xc:none -fill "$ink" \
        -draw "path 'M 512 260 C 566 380 664 424 664 548 C 664 648 596 720 512 720 C 428 720 360 648 360 548 C 360 476 402 436 448 396 C 452 456 488 474 510 474 C 518 402 494 330 512 260 Z'" \
        "$WORK/iglyph-r.png" || return 1
      printf -v gx '%d' 0; gy=0
      ;;
  esac
  "$IM" "$WORK/i1.png" "$WORK/iglyph-r.png" -geometry "+${gx}+${gy}" -compose over -composite "$out" || return 1
}

# Homebrew FolderPainter (the modern fork of folderify) — optional, best-effort.
apply_folder_icon() { # apply_folder_icon <dir> <png>
  local dir="$1" png="$2"
  if command -v fileicon >/dev/null 2>&1; then
    fileicon set "$dir" "$png" 2>/dev/null && note "icon → $(basename "$dir")"
  elif command -v folderify >/dev/null 2>&1; then
    folderify "$png" "$dir" 2>/dev/null && note "icon → $(basename "$dir")"
  else
    return 2
  fi
}

icon_pass() {
  banner "Icons"
  icon_png "$ICON_DIR/gilded-folders-gold.png"    gold      "◆"  monogram || die "icon render failed (gold folders)"
  icon_svg "$ICON_DIR/gilded-folders-gold.svg"    gold      "◆"  monogram
  icon_svg "$ICON_DIR/gilded-folders-evergreen.svg" evergreen "◆" monogram
  icon_png "$ICON_DIR/gilded-folders-evergreen.png" evergreen "◆" monogram || die "icon render failed (evergreen folders)"
  icon_png "$ICON_DIR/gilded-projects.png"        evergreen "P"  monogram || die "icon render failed (P)"
  icon_png "$ICON_DIR/gilded-photos.png"          gold      "PH" monogram || die "icon render failed (PH)"
  icon_png "$ICON_DIR/gilded-music.png"           evergreen "♫"  note     || die "icon render failed (music)"
  icon_png "$ICON_DIR/gilded-archives.png"        gold      "A"  monogram || die "icon render failed (A)"
  icon_png "$ICON_DIR/gilded-festive.png"         evergreen "❋"  tree     || die "icon render failed (festive)"
  icon_png "$ICON_DIR/gilded-hearth.png"          gold      ""   flame    || die "icon render failed (hearth)"
  icon_png "$ICON_DIR/gilded-terminal.png"        evergreen ">_" monogram || die "icon render failed (terminal)"
  icon_png "$ICON_DIR/gilded-gift.png"            gold      "XII" monogram || die "icon render failed (gift)"
  for f in "$ICON_DIR"/gilded-*.png; do step "$(basename "$f")"; done
}

folder_pass() {
  banner "Folder art"
  # Common macOS folders get their own art; drop them in and let
  # apply-folder-icons.sh attach them.
  local pair
  for pair in \
      "Projects:gilded-projects.png" \
      "Pictures:gilded-photos.png" \
      "Music:gilded-music.png" \
      "Archives:gilded-archives.png" \
      "Festive:gilded-festive.png" \
      "Hearth:gilded-hearth.png"; do
    local name="${pair%%:*}" art="${pair#*:}"
    cp -f "$ICON_DIR/$art" "$FOLDER_DIR/${name}.png" || die "cannot stage ${name}.png"
    step "folders/${name}.png"
  done
  # Extension-badged folders — Finder reads <Name>.<ext>.png as the folder
  # icon for folders ending in that extension (e.g. "2025.festive").
  cp -f "$ICON_DIR/gilded-folders-gold.png"      "$FOLDER_DIR/Festive.gold.png" 2>/dev/null || true
  cp -f "$ICON_DIR/gilded-folders-evergreen.png" "$FOLDER_DIR/Festive.emerald.png" 2>/dev/null || true
  note "Tip: name a folder 'X.gold' to inherit the gold folder icon in Finder"
}

sounds_pass() {
  if [[ -x "$GILDED_ROOT/scripts/gilded-sounds.sh" ]]; then
    banner "Sounds"
    "$GILDED_ROOT/scripts/gilded-sounds.sh" --out "$OUT/sounds" || warn "sound generation failed (optional)"
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
#  RUN
# ─────────────────────────────────────────────────────────────────────────────
want wallpapers && wallpaper_pass
want icons      && icon_pass
want folders    && folder_pass
want sounds     && sounds_pass

printf '\n  %s %s\n\n' "$(gild_gold '✔')" "asset library complete → $(gild_dim "$OUT")"
if [[ $ONLY != *sounds* ]]; then
  note "next: ./scripts/gilded-wallpaper.sh set evergreen   # dress the desktop"
fi
exit 0
