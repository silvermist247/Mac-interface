# QA — the reveal walk-through

Fifteen minutes, once. Tick each line by clicking it. Anything that fails has
its fix in the right-hand column.

## A. Chrome

- [ ] A **selected file** in Finder is highlighted **gold**, not blue
- [ ] A **highlighted menu row** is gold
- [ ] Buttons and focus rings are **green**
- [ ] Menus and panels are **solid** (no frosted-glass blur behind them)
- [ ] The **Dock is hidden** and slides up on approach
- [ ] The **desktop is empty** — no drives, no volumes, no `.DS_Store` clutter
- [ ] The **menu bar is opaque**, clock reads `Tue 8 Dec  14:22`

| Symptom | Fix |
|---|---|
| Highlight still blue | log out / log in — the highlight is read at login |
| Menus still frosted | `defaults write com.apple.universalaccess reduceTransparency -bool true` then log out |
| Dock reappears on its own | `defaults write com.apple.dock autohide -bool true && killall Dock` |

## B. Imagery

- [ ] **Desktop** is evergreen velvet with gold filigree
- [ ] **Lock screen** is burgundy silk with engraved snow (⌃⌘Q to check)
- [ ] The **stills look sharp** on your display — no soft upscaling
- [ ] **Safari new tab** has the gilded still as its background
      *(Safari → Settings → General → New tabs open with: Start Page;
      Start Page → ⚙ → Background Image)*
- [ ] At least one **folder** wears a gold monogram icon

| Symptom | Fix |
|---|---|
| Desktop is black | the wallpaper database is per-Space; set it once via System Settings → Wallpaper → Add Photo… |
| Stills look soft | re-render at native size: `./scripts/gilded-assets.sh --size 3840x2160` (or your exact resolution) |
| Lock screen unchanged | it is a separate store on macOS 14+; System Settings → Wallpaper → Lock Screen |

## C. Sound

- [ ] **Sound Effects** lists `Gilded Bell`, `Gilded Chime`, `Gilded Hour`
- [ ] Selecting **Gilded Bell** previews a soft struck-brass tone
- [ ] The **alert sound** is set to it
- [ ] **Play sound on startup** is on (Sound → bottom)

## D. Light

- [ ] **Night Shift** is on Sunset→Sunrise at ~75% warmth
- [ ] The **Screensaver** is the *Festive* album and shows the stills
- [ ] The **hot corner** triggers it (bottom-right)
- [ ] Nothing on screen is a hard pure-white — the ivory holds

## E. Ritual

- [ ] `bin/gilded-festive on` swaps the desktop to burgundy silk
- [ ] The **Festive Hours** Focus engages (Control Centre shows it green)
- [ ] *Gilded Evenings* starts playing, quietly
- [ ] `bin/gilded-festive off` restores evergreen and pauses the music
- [ ] The **18:00 LaunchAgent** is loaded:
      `launchctl print gui/$(id -u)/com.gilded.festive | head -5`

## F. The details

- [ ] The **menu bar countdown** reads `17 days to Christmas` in gold
      (or the desktop widget does)
- [ ] The **Terminal** opens with a lacquer background and gold cursor
- [ ] The **shell greeting** prints the countdown once per session
- [ ] The **account portrait** is the gold monogram
- [ ] The **Festive calendar** is green and holds the three dates

## G. The return policy

- [ ] `./scripts/gilded-revert.sh --dry-run` lists what it would restore
- [ ] You have read the list and it contains **no surprises**
- [ ] `~/Desktop/gilded-undo-preview.txt` exists

## H. After the reboot

- [ ] Accent and highlight survived
- [ ] Wallpaper survived
- [ ] Dock, desktop icons and menu bar settings survived
- [ ] The bells are still in the Sound list
- [ ] `./scripts/gilded-chrome.sh status` reads back the gilded values

**If everything above holds, the machine is dressed.** Open the wallpaper
folder in Finder, set one as the lock screen by hand if you haven't, and pour
something dark into a glass. The theme is finished; the holiday is not.
