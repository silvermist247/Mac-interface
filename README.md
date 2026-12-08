# Mac-interface

**The Gilded Edition** — a software-only couture skin for macOS.
Forest green, burgundy and antique gold. Nothing glued, nothing permanent,
everything reversible in January.

```
Evergreen  #0B3B2E      Burgundy  #6B1F2A
Gold       #C9A227      Ivory     #F4EFE4
```

## → [gilded-theme/](gilded-theme/)

```bash
git clone --branch arena/020af178-mac-interface https://github.com/silvermist247/Mac-interface.git
cd Mac-interface/gilded-theme
./bin/gilded install
```

The art ships with the repo — nothing to render, nothing to install.
ImageMagick is only needed to *regenerate* it (`./bin/gilded install --force`).

| | |
|---|---|
| [README](gilded-theme/README.md) | what it is, the phase table, install |
| [RUNBOOK](gilded-theme/docs/RUNBOOK.md) | every phase, every click, every flag |
| [QA](gilded-theme/docs/QA.md) | the 15-minute reveal walk-through |
| [NOTES](gilded-theme/docs/NOTES.md) | what macOS will and won't let a script do |
| [REVERT](gilded-theme/docs/REVERT.md) | the per-idea teardown |
| [Preview](gilded-theme/docs/preview/) | the six stills |

## The pieces

- **Three 4K wallpapers** (plus lock-screen variants), generated from code
- **Nine icons** and six folder arts, 1024²
- **Three bell alerts**, synthesised — no samples, no licence
- **A journaled installer** that can undo every change it made
- **63 tests**, including a full apply→revert round-trip on a fake macOS

The single highest-leverage change is the gold selection highlight:

```bash
defaults write -g AppleHighlightColor "0.7882 0.6353 0.1529 Gold"
```

Every selected file and highlighted menu row, in actual gold. The rest of the
theme is built around that one fact.

---

*Seventeen days to Christmas. Go.*
