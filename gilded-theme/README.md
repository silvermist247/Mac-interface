# 🎄 The Gilded Edition

A software-only couture skin for macOS. Nothing is glued to the machine,
nothing needs sudo, and everything is reversible in January.

```
Evergreen  #0B3B2E      Burgundy  #6B1F2A
Gold       #C9A227      Ivory     #F4EFE4
```

![The three stills](../gilded-theme/wallpapers/) — emerald velvet with gold
filigree, burgundy silk with engraved snow, ivory frost with gilded botanicals.

---

## What this actually is

Twenty ideas from the brief, implemented as **nine scripts, one journal, and
three generated wallpapers**. Every phase that macOS allows you to script is
scripted; every phase it *doesn't* is documented with the exact clicks rather
than faked. `docs/NOTES.md` is the honest list of which is which.

| Phase | Command | What it changes |
|---|---|---|
| 0 · Palette | `config/palette.sh` | the four colours, everywhere |
| 1 · Assets | `./scripts/gilded-assets.sh` | 3 wallpapers ×2, 9 icons, 6 folder arts, 3 bells |
| 2 · Chrome | `./scripts/gilded-chrome.sh apply` | accent, **gold highlight**, dark, lacquer, Dock, menu bar |
| 3 · Wallpaper | `./scripts/gilded-wallpaper.sh set evergreen` | desktop, lock, day-part rotation |
| 4 · Icons | `fileicon set ~/Projects icons/gilded-projects.png` | folder art |
| 5 · Sound | `./scripts/gilded-sounds.sh --install --select` | bells + startup chime |
| 6 · Ambience | *GUI* → `docs/RUNBOOK.md` | Night Shift, hearth screensaver, hot corner |
| 7 · Ritual | `./scripts/gilded-ritual.sh festive` | one command that transforms the machine |
| 8 · Details | `./scripts/gilded-terminal.sh install` | Terminal, prompt, countdown, calendar |
| 9 · Return | `./scripts/gilded-revert.sh` | **everything back** |

---

## Install

The repo ships its finished art — three 4K wallpapers, lock-screen variants,
ten icons, eight folder arts and three bells. You do **not** need to render
anything to use the theme.

```bash
git clone --branch arena/020af178-mac-interface https://github.com/silvermist247/Mac-interface.git
cd Mac-interface/gilded-theme
./bin/gilded install              # nine phases, asks before each
```

That takes about ten seconds. Nothing else is required.

Or non-interactive:

```bash
./bin/gilded install -y
```

**ImageMagick is optional.** It is only needed if you want to *regenerate* the
art — a different seed, a 5K display, a custom palette:

```bash
brew install imagemagick
./bin/gilded install --force      # re-render everything (~7 min at 4K)
```

Without it, the installer uses the art already in the repo and says so.

**Nothing looks different after installing?** Run `./bin/gilded wallpaper diagnose`.
The theme is mostly the wallpaper; if that did not land, everything else is
easy to miss. See [RUNBOOK → I don't see much of a change](docs/RUNBOOK.md#i-dont-see-much-of-a-change).

Stuck on a `git` error, or `./bin/gilded: no such file or directory`?
See [docs/RUNBOOK.md → If the clone goes wrong](docs/RUNBOOK.md#if-the-clone-goes-wrong).

---

## Coming back to it

Three weeks later, when you have forgotten every path:

```bash
./bin/gilded
```

```
   ◆   THE GILDED EDITION
   a software-only couture skin for macOS

   chrome
   ● accent                 system green
   ● highlight              antique gold — this is the one that reads
   ● appearance             Dark
   ● dock hidden            autohide=true
   ● solid chrome           reduceTransparency=true

   the skin is on.
   ...
   journal 48 records in ~/.gilded/manifest.tsv
```

It reads the journal and the live defaults and tells you the truth about the
current state. If the skin is off but the art survived a revert, it says so.

| | |
|---|---|
| `./bin/gilded` | what is on this Mac right now |
| `./bin/gilded doctor` | can this Mac run all of it |
| `./bin/gilded daypart` | 07:30 frost · 15:00 green · 19:30 wine |
| `./bin/gilded festive` | dress for the evening |
| `./bin/gilded revert` | the Holiday Return Policy |
| `./bin/gilded help` | every verb |

Put it on your `PATH` to make it a real command:

```bash
ln -sf "$PWD/bin/gilded" /usr/local/bin/gilded
```

---

## The one command

```bash
./bin/gilded-festive on      # burgundy silk, Festive Hours, the playlist
./bin/gilded-festive off     # evergreen velvet, focus released, music paused
```

Wire it to the Dock, a Stream Deck key, or ⌥⌘F. Schedule it for 18:00 with:

```bash
./scripts/gilded-ritual.sh schedule on
```

---

## The living scene

The three stills are finished images. macOS draws a desktop picture as a flat
bitmap and never sends it a mouse event, so **a static wallpaper can never
react to hover** — no language or trick changes that.

So the same composition also exists as a live canvas:

```bash
./bin/gilded scene preview   # try the hover in a browser, right now
./bin/gilded scene run       # pin it to the desktop
./bin/gilded scene stop
```

It is a dark room with a **hextech lantern** hanging in it. Cold blue light
spills from a faceted crystal caged in gold, with a slowly turning arcane
script drifting through the gloom. Snow falls; the flakes that pass near the
lantern catch its light and glow.

**Drag the lantern** and the room comes up around it: two nutcrackers and two
gingerbread figures in gilt line-work, and a band of Fair Isle knitting along
the bottom of the desk — chevrons, diamonds and a ribbed hem, cast in wool so
deep a green it is nearly black. Everything the light does not reach stays in
shadow, so the room is a thing you uncover rather than a picture you look at.

The lantern, the motifs and the knit are all the 2017 winter-event *language*
— nutcracker, gingerbread, Fair Isle, snow — drawn from public-domain holiday
iconography. No game characters are reproduced anywhere in this theme.

The four colours still rule the structure. Only the emitted light and the
arcane script are allowed a fifth: `#6FB3C9` glow, `#C8ECF5` core.

The trade-off, stated plainly: **a window that receives hover cannot sit
behind Finder's desktop icons.** The window level that allows one forbids the
other, and that is a property of the window server, not of this code.

| mode | behind icons | hover |
|---|---|---|
| `scene run` | no | yes |
| `scene run --passive` | yes | no |
| static wallpaper | yes | never |

Needs Xcode Command Line Tools (`xcode-select --install`) to compile the host;
the canvas itself needs nothing.

## The wallpaper forge

The three stills are **generated**, not downloaded. An AWK motif library draws
frames, art-deco fans, engraved snowflakes and botanical vines; the mask becomes
the alpha channel of a gold-foil plate with a brushed-metal luminance field,
composited over a velvet/silk/paper base built from gradients and grain.

```bash
./scripts/gilded-assets.sh --size 5k              # 5120×2880
./scripts/gilded-assets.sh --size 2560x1080       # ultrawide
./scripts/gilded-assets.sh --only wallpapers      # ~7 min at 4K
./scripts/gilded-assets.sh --seed 2026            # different art, same palette
```

Deterministic, palette-locked and scalable: the foil's colour ramp is generated
from `#C9A227` at render time, so nothing in the art can drift off-palette.

---

## The bells

Also generated. Three AIFFs synthesised from a fundamental plus four inharmonic
partials — the physics of a small struck brass bell rather than a sleigh sample.

```bash
./scripts/gilded-sounds.sh --install --select
```

No sample library, no licence, nothing to attribute.

---

## The return policy

The theme keeps a journal: `~/.gilded/manifest.tsv`, one line per mutation,
written *before* the mutation happens.

```bash
./scripts/gilded-revert.sh --dry-run    # print exactly what would be restored
./scripts/gilded-revert.sh              # restore it
./scripts/gilded-revert.sh --purge      # restore, then delete the journal
```

It remembers the value each key held **before** the theme touched it, and
deletes keys that did not exist rather than guessing a default. Safe to run
twice; safe on a Mac that was never dressed.

---

## Docs

- **`docs/RUNBOOK.md`** — every phase, every click, every flag
- **`docs/QA.md`** — the 15-minute reveal walk-through
- **`docs/NOTES.md`** — what macOS will and won't let a script do, and why
- **`docs/REVERT.md`** — the per-idea teardown, including the GUI steps

---

## Requirements

- macOS 12 Monterey or later
- ImageMagick (`brew install imagemagick`) — only for the wallpaper forge
- `fileicon` or `folderify` — only for folder icons
- Xcode Command Line Tools — for `python3` (bell synthesis, countdown)

No sudo. No kernel extensions. No telemetry. No network calls at runtime.

---

*Seventeen days to Christmas. Go.*
