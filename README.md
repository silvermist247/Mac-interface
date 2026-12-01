# ❄️☄️ SnowComet — snow, comets & holiday lights for your Mac

A Snowy Desktop–style toy for **macOS (Apple Silicon / M4)**: an always-on-top,
fully **click-through** overlay that puts gently falling snow, twinkling light
strands, snowdrifts, glowing trees and snowmen — plus the occasional blazing
comet — right on your screen, layered **on top of every app, browser tab and
page you're viewing**. Clicks pass straight through it, so nothing ever gets
in the way.

Built as a native AppKit app (Swift Package Manager, no dependencies).

> The repo previously held a Python "screen spider" experiment. It was removed —
> SnowComet is the project now.

## What you get

- 🌨️ **Snow everywhere** — over Safari, over your tabs, over whatever you're reading. Never blocks clicks.
- 🧹 **Wipeable drifts** — sweep your cursor through the bottom snowdrifts to shove snow aside (mass is pushed into piles at the stroke edges); it slowly regrows on its own. **Reset Snowdrifts** in the menu restores them instantly.
- 🎬 **Hides in fullscreen** — the overlay on any screen covered by a fullscreen window (fullscreen video, presentation, app) hides itself automatically and comes back when you exit.
- ☄️ **Comets** — every ~6–13 seconds a glowing comet arcs across the screen with a fading ice-blue trail.
- 💡 **Light strands** — three swagged strands of multicolor bulbs (warm white, red, green, blue, gold, pink) that twinkle.
- ⛄ **Decor** — layered snowdrifts along the bottom edge, evergreen trees with blinking fairy lights and pulsing stars, and two top-hatted snowmen. Snowflakes "land" into the drifts and disappear.
- 🌬️ **Wind** — gusts slowly build and ease, snow sways and drifts sideways.
- ❄️ **Menu bar controls** — snowflake icon in the menu bar: amount (Light/Medium/Heavy), toggle Comets, Light Strands, Decor, Pause/Resume, Launch at Login, Quit.
- 🖥️ **Multi-monitor** — one overlay per screen, follows display changes.

## Requirements

- macOS 13 (Ventura) or later, Apple Silicon (Mac mini M4 is perfect)
- Xcode Command Line Tools: `xcode-select --install` (works without full Xcode)

## Build & run

```bash
git clone https://github.com/silvermist247/Mac-interface.git
cd Mac-interface
git checkout arena/8aeb01d0-mac-interface   # or main, once merged
./scripts/make_app.sh                        # builds release arm64 + assembles build/SnowComet.app
open build/SnowComet.app
```

Or just run it directly without bundling:

```bash
swift run -c release
```

Install it properly:

```bash
cp -R build/SnowComet.app /Applications/
```

Then click the **❄️** icon in the menu bar → **Launch at Login** to have it greet you every time.

## Controls

| Menu item | What it does |
|---|---|
| Snow Amount ▸ Light / Medium / Heavy | ~90 / ~170 / ~280 flakes per screen |
| Comets | toggle comet streaks |
| Light Strands | toggle the twinkling bulbs |
| Drifts, Trees & Snowmen | toggle bottom decor (snow keeps falling either way) |
| Reset Snowdrifts | instantly restore the natural drift silhouette |
| Pause Snow / Resume Snow | freeze or resume the simulation |
| Launch at Login | register as a login item (SMAppService) |
| Quit SnowComet (⌘Q) | exit |

No Dock icon — it lives in the menu bar. Nothing is drawn when you're in
fullscreen games? Actually it **is** drawn there too (configurable in code via
`collectionBehavior`), since you asked for "everywhere". If you'd rather it
stay out of fullscreen spaces, remove `.fullScreenAuxiliary` in `main.swift`.

## How it works

```
SnowComet.app
├── One borderless, transparent NSWindow per screen
│     • level = .screenSaver (above normal windows)
│     • collectionBehavior = join all Spaces, stationary, fullScreenAuxiliary
│     • ignoresMouseEvents = true  ← clicks pass through
│     • isOpaque = false, background .clear, hasShadow = false
├── SnowView (custom NSView, 30 fps timer)
│     • y-down coordinates, clearRect + Core Graphics redraw
│     • snow physics: sway + gusting wind, landing floor = live drift height
│     • drift field: per-column height map, cursor-brushed, regrows over time
│     • auto-hide: polls CGWindowList; layer-0 window covering ≥85% of a screen
│       hides that screen's overlay (fullscreen video/apps), no permissions
│     • comets: gravity arc + fading trail beads
│     • trees/snowmen/stars/lights: procedural drawing, twinkle via sin()
└── Menu bar item (accessory app) with UserDefaults-backed settings
```

## 🧪 Status

Built and confirmed running on an M4 Mac mini (Dec 2026). Written on Linux —
first version compiled after the user ran `./scripts/make_app.sh`.

## Troubleshooting

- **`swift: command not found`** → `xcode-select --install`, or install full Xcode.
- **Overlay appears but looks wrong on a rotated/scaled display** → `didChangeScreenParametersNotification` rebuilds windows automatically; if not, quit and relaunch.
- **Menu bar icon missing** → quit and relaunch; look behind other menu bar icons (⌘-drag to rearrange).
- **Overlay didn't hide during fullscreen** → the check runs every 0.9 s and only counts layer-0 windows covering ≥85% of a screen; nearly-fullscreen-but-not-quite windows won't trigger it. Quit/relaunch if a display was hot-unplugged mid-check.
- **Uninstall** → Quit SnowComet from the menu (uncheck Launch at Login first), then `rm -rf /Applications/SnowComet.app ~/Library/Application\ Support/SnowComet` and delete the repo folder.

## Project layout

```
Package.swift
scripts/make_app.sh          # release build + .app assembly
Sources/SnowComet/
  main.swift                 # app delegate, overlay windows, menu bar, fullscreen auto-hide
  Settings.swift             # UserDefaults-backed config
  SnowView.swift             # simulation + rendering loop, cursor brushing
  DriftField.swift           # wipeable height map for the front drift
  Decor.swift                # drift rendering, trees, snowmen, comets
```
