# Engineering notes — what the theme can and cannot reach

This file exists because a premium product tells you where the seams are.
Every claim below was verified against macOS 12–15 behaviour; anything that is
GUI-only is marked as such rather than quietly faked.

---

## 1. The accent colour: emerald is not available

`AppleAccentColor` accepts exactly eight values:

| Value | Colour | | Value | Colour |
|---|---|---|---|---|
| `-1` | Graphite | | `3` | **Green** |
| `0` | Red | | `4` | Blue |
| `1` | Orange | | `5` | Purple |
| `2` | Yellow | | `6` | Pink |

There is no emerald. The theme sets `3` (green) and puts the *real* palette
colour somewhere better: `AppleHighlightColor`, which takes arbitrary RGB floats:

```bash
# our exact gold, 0-1 floats, with the display name macOS shows in the GUI
defaults write -g AppleHighlightColor "0.7882 0.6353 0.1529 Gold"
```

That single key is what makes every selected file and every highlighted menu
row gold — it is the most visible thing in the whole theme, and it is fully
scriptable. The accent is a secondary surface, so a system green is an honest
compromise where the accent is concerned.

**Hardware accent codes.** macOS 14+ also honours muted hardware-tinted accents
that only ship on coloured iMacs/MacBook Neo. They are *not* emerald either
(they are desaturated teal/blue/rust), so the theme does not use them. If you
want to experiment:

```bash
defaults write -g NSColorSimulateHardwareAccent -bool true
defaults write -g NSColorSimulatedHardwareEnclosureNumber -int 4   # green iMac
```

---

## 2. Wallpaper state is a per-Space database on macOS 14+

Before Sonoma, `defaults write com.apple.desktop Background` worked. Since
Sonoma, the authoritative store is a per-Space, per-display database managed by
`WallpaperAgent`, and it is not a plist you can write reliably.

`gilded-wallpaper.sh` therefore does three things in one call:

1. writes the legacy global key (survives reboot, works on 12–13)
2. writes the per-display `com.apple.wallpaper` keys best-effort
3. restarts `WallpaperAgent` and `Dock`

**On some machines step 1 and 2 are both silently ignored.** The theme does not
pretend otherwise: `gilded-wallpaper.sh status` prints the exact path, and the
runbook gives the four-click manual path. This is the one place in the theme
where a GUI action is genuinely unavoidable.

The lock screen picture has the same problem, one layer deeper.

---

## 3. Focus modes are in a protected database

Focus configuration lives in `~/Library/DoNotDisturb/DB/`. Reading it is fine;
writing it while the daemon runs is not supported and is overwritten on next
launch.

The theme checks whether the mode exists (`gilded-ritual.sh status`) and, if it
does not, prints the four clicks needed to create it. Enabling an *existing*
mode can be scripted through Shortcuts (`shortcuts run "Turn On Focus" -i "Festive Hours"`),
which is what `gilded-ritual.sh festive` tries first.

---

## 4. Night Shift has no supported CLI

There are undocumented keys (`CBBlueLightClient`) that some tools patch through
a private framework. The theme does not: patching private frameworks is exactly
the class of thing that breaks on the next OS update and leaves a user with no
idea why.

Phase 6 documents the three GUI values instead (Sunset→Sunrise, ~75% warmth).

---

## 5. The startup chime cannot be customised

`PlaySoundOnStartup` (macOS 11+) toggles the system chime on and off. A custom
startup sound is not supported — the chime is played by the boot firmware path,
before your user account's preferences are available. The theme enables the
chime and puts the bespoke bells on *session* alerts, which is where a custom
sound actually works.

---

## 6. Why the sounds are synthesised

`gilded-sounds.sh` embeds a ~60-line Python synthesiser: a fundamental plus four
inharmonic partials (ratios 1, 2, 2.76, 5.4, 8.93), a 12 ms upward pitch bend,
a 3 ms low-passed noise transient for the strike, and an exponential decay per
partial. Output is 44.1 kHz 16-bit mono AIFF — the format macOS reads from
`~/Library/Sounds` with no conversion.

That is why there is no licence file next to the audio: **there is no sampled
audio.** The files are mathematics, regenerable from the script, and free to
use however you like.

---

## 7. ImageMagick 6 vs 7

The wallpaper forge supports both. Two IM6 quirks are worked around, both
documented in the code because they cost hours to find:

**a. `push/pop graphic-context` does not restore draw state reliably.**
A `pop` after `translate/rotate` can leave `stroke none` in force for every
subsequent shape, so later elements silently vanish. *Fix:* the motif library
computes rotated coordinates in AWK and never pushes a context.

**b. A `rectangle` drawn after `fill none` can reverse-fill the canvas.**
The frame reverses from hairline to a filled plate. *Fix:* `render_mask()`
renders the artwork and the frame as two separate passes and screens them.

Both are IM6 behaviours, not theme bugs; the code is written so it produces
identical output on IM7.

---

## 8. Why the wallpaper art is vector + texture, not a generated image

The stills are composed from an AWK motif library (frames, art-deco fans,
engraved snowflakes, botanical vines) rendered as an ImageMagick mask, then
"foiled": the mask becomes the alpha channel of a gold gradient plate with a
brushed-metal luminance field. The velvet/silk/paper base is a separate stack of
gradients, soft light and grain.

Three properties fall out of that approach:

- **Deterministic** — same seed, same art, bit for bit, on any machine
- **Palette-locked** — the foil LUT is generated *from* the four palette colours
- **Scalable** — re-render at 5K, ultrawide or 1080p with one flag

---

## 9. Things the theme deliberately does not do

| Not done | Why |
|---|---|
| Disable SIP | no theme needs this; it is a red flag |
| Install kernel extensions | same |
| Use `nvram` writes | survives erase-install; a theme should not |
| Modify `/System` | locked by the sealed system volume anyway |
| Patch Dock/Mission Control binaries | See `dockutil`/`defaults` for the supported path |
| Collect telemetry | there is no server; nothing leaves the machine |
| Ask for sudo | no phase requires it — if a script ever does, that is a bug |

---

## 10. File map

```
install.sh                  walks phases 0–9, interactive by default
scripts/
  lib/common.sh             palette, journal, helpers — the spine
  lib/motif.awk             the drawing library (frames, fans, flakes, vines)
  gilded-assets.sh          Phase 1: wallpapers, icons, folders
  gilded-chrome.sh          Phase 2: accent, highlight, lacquer, stage
  gilded-wallpaper.sh       Phase 3: desktop, lock, day-part rotation
  gilded-sounds.sh          Phase 5: synthesise + install bells
  gilded-ritual.sh          Phase 7: festive mode, schedule, one-click switch
  gilded-terminal.sh        Phase 8: Terminal profile + shell greeting
  gilded-countdown.sh       Phase 8: menu-bar countdown (xbar/SwiftBar)
  gilded-revert.sh          Phase 9 / Idea 20: the return policy
config/
  palette.sh                the four colours and their derived tones
  Gilded.terminal           generated Terminal profile
zsh/
  gilded.zsh                greeting + optional prompt
```

The journal lives at `~/.gilded/manifest.tsv` — one line per mutation, plain
TSV. It is the only state the theme keeps, and deleting it is what `--purge`
does last.
