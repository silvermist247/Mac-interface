# Preview sheet

Thumbnails of the six stills the forge produces. Full resolution lives in
`../../wallpapers/` and `../../wallpapers/lockscreen/`.

## Desktop stills (3840 × 2160)

| | |
|---|---|
| **Evergreen** — emerald velvet, gold deco fan, engraved snowflakes, MMXXV medallion | ![evergreen](gilded-evergreen-4k-thumb.jpg) |
| **Burgundy** — wine silk with diagonal folds, drifting engraved snow, gold sprigs | ![burgundy](gilded-burgundy-4k-thumb.jpg) |
| **Ivory** — frost paper, gilded botanical spray rising from the lower left | ![ivory](gilded-ivory-4k-thumb.jpg) |

## Lock-screen variants (composed for the clock)

The clock sits at the top-centre and the avatar/notification stack at the
bottom. The lock compositions keep both zones quiet.

| | |
|---|---|
| **Evergreen lock** — medallion removed, star centred low | ![evergreen lock](gilded-evergreen-lock-4k-thumb.jpg) |
| **Burgundy lock** — snow field thinned through the clock zone | ![burgundy lock](gilded-burgundy-lock-4k-thumb.jpg) |
| **Ivory lock** — single flake, botanicals kept low | ![ivory lock](gilded-ivory-lock-4k-thumb.jpg) |

---

## Regenerating

```bash
./scripts/gilded-assets.sh --size 4k --only wallpapers
./scripts/gilded-assets.sh --size 5k --only wallpapers     # for a 5K display
./scripts/gilded-assets.sh --size 2560x1080 --only wallpapers  # ultrawide
```

Each run is deterministic: `--seed 1225` (the default) always produces these
exact images. Change the seed for a different arrangement of the same motif
vocabulary — the palette, the foil and the composition rules stay fixed.
