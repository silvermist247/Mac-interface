#!/usr/bin/env bash
#
#  gilded-sounds.sh — Phase 5: bespoke bell alerts
#
#  Synthesises three short bell tones from the palette's own musical idea —
#  no royalty-free library, no download, no licence question, because the
#  files are generated here. Each is a two-partial struck bell with a soft
#  attack, an exponential decay and a gentle pitch fall: the sound of a small
#  brass instrument, not a Christmas jingle.
#
#    Gilded Bell.aiff     C6 + octave fifth — the general alert
#    Gilded Chime.aiff    E6 + B6        — mail
#    Gilded Hour.aiff     A5 + E6        — calendar / hour
#
#  Rendered as 44.1 kHz 16-bit mono AIFF, which macOS reads natively from
#  ~/Library/Sounds with no conversion step.
#
#  Usage:
#    ./scripts/gilded-sounds.sh --out sounds     # render into the repo
#    ./scripts/gilded-sounds.sh --install        # render + copy to ~/Library/Sounds
#    ./scripts/gilded-sounds.sh --install --select
#        also sets the alert sound and UI sound defaults (journaled)
#
#  Requires python3 (installed with Xcode CLT on every Mac that has git).
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

OUT="$GILDED_ROOT/sounds"
INSTALL=0
SELECT=0
while (( $# )); do
  case "$1" in
    --out)     OUT="${2:?}"; shift 2 ;;
    --install) INSTALL=1; shift ;;
    --select)  SELECT=1; INSTALL=1; shift ;;
    -h|--help) awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0"; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

require_cmd python3 "install Xcode Command Line Tools: xcode-select --install"
mkdir -p "$OUT" || die "cannot write to $OUT"

banner "Sounds · synthesising bells"
note "output $OUT"

# ─────────────────────────────────────────────────────────────────────────────
#  The synthesiser. A bell = a few inharmonic partials, each with its own
#  decay. Written as one embedded program so the whole voice is auditable.
# ─────────────────────────────────────────────────────────────────────────────
render_bell() { # render_bell <path.aiff> <root-hz> <partial-spec>
  local out="$1" root="$2" spec="$3"
  python3 - "$out" "$root" "$spec" <<'PY' || return 1
import sys, math, struct, aifc, os

out, root, spec = sys.argv[1], float(sys.argv[2]), sys.argv[3]
SR = 44100
DUR = 2.6                     # long enough for the tail to disappear
N = int(SR * DUR)

# spec: "ratio:gain:decay,ratio:gain:decay,..."  (harmonics of a real bell)
partials = []
for p in spec.split(","):
    r, g, d = p.split(":")
    partials.append((float(r), float(g), float(d)))

samples = []
# a very short noise transient gives the strike its "metal" edge
import random
random.seed(1225)
prev = 0.0
for i in range(N):
    t = i / SR
    # gentle pitch fall in the first 40 ms — the signature of a struck bell
    bend = 1.0 + 0.012 * math.exp(-t / 0.020)
    v = 0.0
    for ratio, gain, decay in partials:
        f = root * ratio * bend
        env = math.exp(-t / decay)
        v += gain * env * math.sin(2 * math.pi * f * t)
    # strike noise: 3 ms of low-passed white, faded fast
    if t < 0.004:
        n = random.uniform(-1, 1)
        prev = prev * 0.72 + n * 0.28
        v += 0.30 * prev * (1 - t / 0.004)
    # soft attack (2 ms) so the file never clicks on playback
    atk = min(1.0, t / 0.002)
    samples.append(v * atk)

# normalise to -3 dBFS, then a 250 ms cosine fade so the tail reaches true
# silence. 40 ms leaves the last partial audible (-28 dBFS) and sounds like a
# click at the end on laptop speakers.
peak = max(abs(s) for s in samples) or 1.0
gain = 0.708 / peak
fade = int(SR * 0.250)
n = len(samples)
frames = bytearray()
for i, s in enumerate(samples):
    v = s * gain
    if i > n - fade:
        v *= 0.5 * (1 + math.cos(math.pi * (i - (n - fade)) / fade))
    iv = max(-32768, min(32767, int(v * 32767)))
    frames += struct.pack("<h", iv)

os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
with aifc.open(out, "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(SR)
    f.writeframes(bytes(frames))
print(f"  {os.path.basename(out):24s} {len(frames)//2} frames  {DUR:.1f}s")
PY
}

# Partial sets modelled on a small struck brass bell: fundamental, a strong
# 2.76 partial (the "bell" fifth), a 5.4 shimmer, and a 9th partial for air.
BELL_SPEC_1="1.0:1.00:1.05,2.00:0.34:0.62,2.76:0.52:0.78,5.40:0.20:0.34,8.93:0.08:0.18"
BELL_SPEC_2="1.0:1.00:0.92,2.00:0.28:0.54,3.01:0.42:0.66,5.53:0.16:0.28,9.10:0.06:0.16"
BELL_SPEC_3="1.0:1.00:1.35,2.00:0.30:0.70,2.62:0.46:0.82,4.90:0.14:0.32,7.80:0.05:0.20"

render_bell "$OUT/Gilded Bell.aiff"  1046.50 "$BELL_SPEC_1" || die "bell 1 failed"
render_bell "$OUT/Gilded Chime.aiff" 1318.51 "$BELL_SPEC_2" || die "bell 2 failed"
render_bell "$OUT/Gilded Hour.aiff"   880.00 "$BELL_SPEC_3" || die "bell 3 failed"

if (( INSTALL )); then
  banner "Sounds · installing"
  file_install "$OUT/Gilded Bell.aiff"  "$GILDED_HOME/Library/Sounds/Gilded Bell.aiff"
  file_install "$OUT/Gilded Chime.aiff" "$GILDED_HOME/Library/Sounds/Gilded Chime.aiff"
  file_install "$OUT/Gilded Hour.aiff"  "$GILDED_HOME/Library/Sounds/Gilded Hour.aiff"
  # make sure the folder is watched by System Settings
  killall -HUP coreaudiod 2>/dev/null || true
  note "System Settings → Sound → Sound Effects: the three Gilded sounds are listed"
fi

if (( SELECT )); then
  banner "Sounds · selecting"
  defaults_set -g com.apple.sound.beep.sound -string "Gilded Bell.aiff"
  defaults_set -g com.apple.sound.beep.flash -int 0
  defaults_set -g com.apple.sound.uiaudio.enabled -int 1
  step "alert sound  Gilded Bell"
  # startup chime (macOS 11+)
  if defaults_set -g PlaySoundOnStartup -bool true 2>/dev/null; then
    step "startup chime enabled"
  else
    warn "could not set PlaySoundOnStartup — Sound → Play sound on startup"
  fi
  note "the startup sound is the system chord; macOS does not allow a custom"
  note "startup sound, so the bell announces session *alerts*, not boot"
fi

printf '\n  %s %s\n\n' "$(gild_gold '✔')" "bells rendered${INSTALL:+ and installed}"
