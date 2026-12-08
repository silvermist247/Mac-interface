# The Gilded Edition — Runbook

One evening, nine phases, three hours. This document is the *complete* manual
version of every phase: exact clicks, exact commands, and the reason each step
exists. If you would rather not read it, `./bin/gilded install` walks the same
path.

> **The promise:** nothing is glued to the machine, nothing needs sudo, and
> `./bin/gilded revert` puts every single change back.

---

## Where am I? What is running?

Before anything else, ask the machine:

```bash
./bin/gilded            # or: ./bin/gilded status
```

It reads `~/.gilded/manifest.tsv` and the live `defaults` and prints five rows
of chrome state, the asset inventory, the ritual, and the journal size. If the
gold highlight is set, it says **the skin is on**; if you reverted but kept the
art, it says so and tells you how to dress again.

| What you want | Type |
|---|---|
| the full picture | `./bin/gilded` |
| to finish a half-done install | `./bin/gilded install` (already-done phases are no-ops) |
| to see the plan without running it | `./bin/gilded dry` |
| to check this Mac can do it | `./bin/gilded doctor` |
| to undo everything | `./bin/gilded revert` |
| the days, right now | `./bin/gilded countdown` |

`install.sh` is still there and still works — `bin/gilded install` is the same
program with a shorter name. Nothing about the phases changed.

---

## Phase 0 — Lock the palette (10 min)

Four colours. Non-negotiable. Everything downstream derives from them, so this
phase is really a decision, not a task.

| Role | Name | Hex | Where it appears |
|---|---|---|---|
| Field | Evergreen | `#0B3B2E` | wallpaper field, Terminal ANSI green, accent fallback |
| Accent | Burgundy | `#6B1F2A` | silk wallpaper, Terminal magenta, git branch in prompt |
| Jewel | Antique Gold | `#C9A227` | selection highlight, foil, cursor, countdown |
| Text | Ivory | `#F4EFE4` | Terminal foreground, wallpaper text, prompt |

They live in `config/palette.sh`. Change them there, then re-render:

```bash
./scripts/gilded-assets.sh --only wallpapers
```

**Dark mode is the canvas.** Gold only reads as foil against black lacquer.
Light mode is not part of this theme — Auto is set so the theme is correct from
sunset, which in December is most of the working day anyway.

---

## Phase 1 — Build the asset library (45 min, mostly unattended)

Everything is generated from code. There are no downloads, no licence questions
and no mystery binaries.

```bash
brew install imagemagick          # one-time, the only dependency
./scripts/gilded-assets.sh        # wallpapers + icons + folders + sounds
```

That produces:

```
wallpapers/gilded-evergreen-4k.jpg        3840×2160, emerald velvet + gold filigree
wallpapers/gilded-burgundy-4k.jpg         burgundy silk + engraved snow
wallpapers/gilded-ivory-4k.jpg            frost paper + gilded botanicals
wallpapers/lockscreen/gilded-*-lock-4k.jpg  re-composed for the lock screen clock
icons/gilded-projects.png                 1024×1024, evergreen field, gold monogram
icons/gilded-photos.png                   gold field, evergreen monogram
icons/gilded-music.png …                  nine icons in all
folders/*.png                             folderify-ready folder art
sounds/Gilded Bell.aiff                   synthesised two-partial brass bell
sounds/Gilded Chime.aiff                  brighter, for mail
sounds/Gilded Hour.aiff                   lower, for calendar
```

Useful flags:

```bash
./scripts/gilded-assets.sh --size 5k                 # 5120×2880 for a 5K display
./scripts/gilded-assets.sh --size 2560x1080          # ultrawide
./scripts/gilded-assets.sh --only icons              # skip the slow wallpapers
./scripts/gilded-assets.sh --seed 1225               # the default; change for new art
```

Rendering the three 4K stills takes **~7 minutes** on an M-series Mac. Run it
while you do Phase 2.

---

## Phase 2 — System chrome pass (20 min)

This is the highest-leverage phase: the operating system itself starts wearing
the palette. Every selected file, every highlighted menu row, will be gold.

```bash
./scripts/gilded-chrome.sh apply
```

What that does, in order:

| Setting | Value | Why |
|---|---|---|
| `AppleAccentColor` | `3` (green) | buttons, focus rings, menu selection — nearest system emerald |
| `AppleHighlightColor` | `0.7882 0.6353 0.1529 Gold` | **the gold selection** — the single most visible change |
| `AppleInterfaceStyle` | `Dark` | the canvas |
| `reduceTransparency` | `true` | menus go solid — lacquer, not frosted glass |
| `com.apple.dock autohide` | `true` | the clean stage |
| `com.apple.finder CreateDesktop` | `false` | no icons on the artwork |
| `AppleEnableMenuBarTransparency` | `false` | solid menu bar |
| `menuextra.clock DateFormat` | `EEE d MMM  HH:mm` | a serif-friendly date |

**Log out and back in once** after this phase. The accent colour is read at
login by every running app; without the logout, half your windows keep the old
accent.

```bash
./scripts/gilded-chrome.sh status     # see what is set right now
./scripts/gilded-chrome.sh accent     # only the accent + highlight
```

> **On the accent being green, not emerald:** macOS exposes eight accent
> choices and emerald is not one of them. `3` is system green; the *highlight*
> — which is what you actually see on selected items — is our exact gold
> `#C9A227`, because `AppleHighlightColor` accepts arbitrary RGB. If you want
> a closer field colour in the accent, use the iMac accent codes (`4`, `5`
> etc.) documented in `docs/NOTES.md`; they are muted hardware colours.

---

## Phase 3 — Wallpaper pass (15 min)

```bash
./scripts/gilded-wallpaper.sh set evergreen     # desktop
./scripts/gilded-wallpaper.sh lock burgundy     # lock screen
./scripts/gilded-wallpaper.sh daypart on        # 07:30 frost, 15:00 green, 19:30 wine
./scripts/gilded-wallpaper.sh status
```

The desktop picture is set over three routes in one command, because macOS
14+ keeps per-Space, per-display wallpaper state in a database that no script
can write directly:

1. `com.apple.desktop Background` — the legacy global key, honours reboot
2. the per-display `com.apple.wallpaper` store, best-effort
3. a `WallpaperAgent` restart so the change appears without logging out

**If the desktop has not changed**, the honest answer is: click it once.

> System Settings → Wallpaper → Add Photo… → ⌘⇧G → paste the path printed by
> `gilded-wallpaper.sh status`

The lock screen picture is a separate store on macOS 14+; the script stages
the image in `~/Pictures/Gilded Lock Screen.jpg` and opens the folder for you.

**Day-part rotation** installs three LaunchAgents
(`com.gilded.daypart.{morning,afternoon,evening}`). Edit the three `DAYPART_*`
times at the top of the script and re-run `daypart on`. Remove them all with
`daypart off`.

---

## Phase 4 — Iconography pass (20 min)

```bash
brew install fileicon            # or: brew install folderify
fileicon set ~/Projects  icons/gilded-projects.png
fileicon set ~/Pictures  icons/gilded-photos.png
fileicon set ~/Music     icons/gilded-music.png
```

To revert one folder: **Get Info (⌘I) → click the small icon top-left →
press ⌫ (delete)**. The icon returns to the system default.

**The `.gold` trick:** Finder will use `Festive.gold.png` as the icon for any
folder whose name *ends in* `.gold`. Copy the art into
`~/Library/Application Support/…` no — simpler: name a folder `2025.gold` and
drop `folders/Festive.gold.png` in the same directory. Finder picks it up with
no icon-setting tool at all. That is reversible by renaming the folder back.

**Dock "Festive" stack:** drag a folder named `Festive` to the right end of the
Dock. Settings → *Display as → Folder*, *Sort by → Name*. Put aliases inside:
the playlist, the screensaver album, `bin/gilded-festive`.

---

## Phase 5 — Sound pass (10 min)

```bash
./scripts/gilded-sounds.sh --install --select
```

The three bells are **synthesised**, not downloaded: a fundamental plus four
inharmonic partials, a 12 ms pitch bend and an exponential decay. That is why
they sound like a struck brass instrument rather than a MIDI sleigh bell.

They land in `~/Library/Sounds/` and appear immediately in
System Settings → Sound → Sound Effects.

**Startup chime:** `PlaySoundOnStartup` is set by `--select`. macOS does not
allow a *custom* startup sound — the chime is the system chord, played through
the startup hardware path. Being honest about that is part of the product.

---

## Phase 6 — Ambience pass (10 min)

All GUI, all reversible, none of it scriptable in a supported way.

**Candlelight Night Shift**
>  System Settings → Displays → Night Shift
>  Schedule: **Sunset to Sunrise**   ·   Colour temperature: **~75%** (warm)

**The Yule Log screensaver**
>  Photos → new album **Festive** → add the three gilded stills
>  (+ any flame clip you own)
>  System Settings → Screen Saver → **Photos** → Source: *Festive*
>  Options → “Shuffle album”, crossfade 3 s

**The hot corner**
>  System Settings → Desktop & Dock → Hot Corners
>  Bottom-right → **Start Screen Saver**
>  (⌃⇧ modifiers optional; without them it fires on any stray swipe)

---

## Phase 7 — Ritual pass (20 min)

```bash
./scripts/gilded-ritual.sh shorty       # writes bin/gilded-festive
./scripts/gilded-ritual.sh schedule on  # 18:00 daily
./scripts/gilded-ritual.sh festive      # try it now
./scripts/gilded-ritual.sh retire       # put the evening away
./scripts/gilded-ritual.sh status
```

`festive` does four things: burgundy silk wallpaper, the `Festive Hours` Focus,
the *Gilded Evenings* playlist, and a notification that reads like a room being
lit.

**Create the Focus mode once** (macOS keeps Focus in a protected database; the
script cannot create it):

>  System Settings → Focus → **+** → Custom
>  Name: **Festive Hours**   ·   Icon: green
>  Allow notifications from: People → nobody, Apps → Calendar + Music only
>  Customise → *Set a wallpaper* → the burgundy still
>  Schedule → 18:00–23:00, **Mon–Fri off**

**Create the Shortcut once:**

>  Shortcuts → **+** → New Shortcut
>  Action: *Run Shell Script* → paste `~/…/gilded-theme/bin/gilded-festive on`
>  Name it **Festive Mode**
>  Then: ⌥⌘ drag it to the Dock, or Keyboard Shortcut → Services

**The playlist:** Music → New Playlist *Gilded Evenings* → instrumental jazz,
strings, slow holiday arrangements. Bill Evans, Vince Guaraldi, Ólafur Arnalds,
the Vitamin String Quartet. **No vocals, no novelty tracks.** The theme is
assigned the score it deserves.

---

## Phase 8 — Detail pass (15 min)

**Widgets**
>  Right-click desktop → Edit Widgets
>  Smart Stack: Clock (analog, ivory face) · Calendar · Reminders
>  Drag it just under the medallion in the wallpaper, so the monogram reads
>  as the stack's shadow.

**Festive calendar**

```bash
# creates a calendar called "Festive" in Calendar.app, then add the three events
osascript -e 'tell application "Calendar" to make new calendar with properties {name:"Festive"}'
```

>  Calendar → the Festive calendar → colour **green**
>  24 Dec  *Christmas Eve · the hearth goes on*
>  25 Dec  *Christmas Day*
>  31 Dec  *New Year's Eve · the last of the gold*

**Account portrait**
>  Users & Groups → click your picture → *Emoji* or *Monogram*
>  Initials in the gold-and-evergreen monogram style; or drop
>  `icons/gilded-gift.png` in.

**Terminal**
```bash
./scripts/gilded-terminal.sh install     # profile + ~/.zshrc greeting
./scripts/gilded-terminal.sh preview     # see the palette
./scripts/gilded-terminal.sh remove      # undo
```

The greeting shows the countdown, so the anticipation lives in the chrome:

```
◆ good evening   · 17 days to Christmas
```

---

## Phase 9 — QA + reveal (10 min)

Walk every surface. The checklist is `docs/QA.md`. Then:

```bash
# save your own copy of the teardown before you need it
./scripts/gilded-revert.sh --dry-run > ~/Desktop/gilded-undo-preview.txt

# reboot once — the true test
sudo shutdown -r now
```

After the reboot, every surface should hold. If the accent colour reverted,
your Mac has a managed profile enforcing it — check with
`profiles show -type configuration`.

---

## The Holiday Return Policy

```bash
./scripts/gilded-revert.sh --dry-run   # print exactly what would change
./scripts/gilded-revert.sh             # restore everything
./scripts/gilded-revert.sh --purge     # restore, then delete the journal
```

What it does:

1. **Preferences** — every key the theme wrote gets its captured pre-theme
   value back. Keys that did not exist before are *deleted*, not guessed.
2. **Files** — anything installed is restored from its backup in
   `~/.gilded/backups/`; anything created is removed.
3. **Agents** — the day-part and festive LaunchAgents are unloaded and deleted.
4. **Sounds** — the three bells are removed from `~/Library/Sounds`.
5. **Shell** — Dock, Finder, SystemUIServer and WallpaperAgent are restarted.

It is safe to run twice, and safe on a Mac that was never dressed. The journal
is at `~/.gilded/manifest.tsv` — plain TSV, human-readable, yours.

Things it deliberately does **not** touch:

- your Focus modes (delete *Festive Hours* by hand)
- your Shortcuts (*Festive Mode*)
- your Music playlist
- Finder icons set with `fileicon` (Get Info → ⌫ per folder)
- Photos albums and widget layouts

Each of those is listed with its own undo in `docs/REVERT.md`.

---

## "I don't see much of a change"

Honest answer first: **most of this theme is the wallpaper.** If the desktop
did not change, the install looks like it did almost nothing — the accent is
subtle, the highlight only shows when you select something, and the Dock
autohides.

So check the wallpaper before judging anything else:

```bash
./bin/gilded wallpaper diagnose
```

It reports four things: whether System Events is reachable, whether the
Sonoma store exists, what the legacy key says, and **what is actually on
screen right now**. If the last line says `NOT the theme`, the other three
are context, not comfort.

### On macOS 26 Tahoe, the command line may simply not work

Tahoe (26.x) has a real bug: `System Events` accepts `set picture`, exits
**0**, and the desktop does not change. `NSWorkspace` does the same. There is
no error to catch — only a picture that never moves.

This is why `wallpaper set` now reads the desktop back after setting it and
will say `not applied` rather than printing a tick. If you see:

```
! not applied — nothing was changed or recorded
```

then the theme did the right thing by refusing to lie, and the remaining
options are:

1. **Grant Automation** (below) — this fixes it for most people.
2. **Set it once by hand**, then the theme will verify it and stop bothering
   you: System Settings → Wallpaper → Add Photo… → pick the still from
   `wallpapers/`.
3. **Wait for an Apple fix.** Search "Tahoe wallpaper AppleScript" if you want
   company; it is widely reported, including on 26.1 and 26.5.

### The most likely cause: a permission dialog you never saw

Setting the wallpaper uses AppleScript to drive System Events, which needs
Automation permission the first time. If you were not watching the screen —
or you clicked *Don't Allow* — the command exits cleanly and changes nothing.
macOS fails silently here. Turn it on:

**System Settings → Privacy & Security → Automation → your terminal → enable
System Events**, then:

```bash
./bin/gilded wallpaper set evergreen
```

### Everything else is genuinely subtle

| Change | How to actually see it |
|---|---|
| Gold highlight | select a file name in Finder, or drag across text in TextEdit |
| System green accent | open a dialog with a default button — it is the button fill |
| Hidden Dock | move the mouse to the bottom edge; it slides up |
| Solid chrome | look at the menu bar against the wallpaper — no blur |
| Bells | System Settings → Sound → Alert sound → *Gilded Bell* |
| Terminal profile | open a **new** Terminal window (existing ones keep theirs) |
| Countdown | install xbar, then `./bin/gilded countdown` to check it is linked |

You will not see: a redrawn desktop widget, a restyled Safari window, or a
new menu bar. macOS does not expose those and the theme does not pretend to.

---

## If the clone goes wrong

Two failure modes account for almost every stuck install. Both are `git`
complaining, not the theme.

### "destination path 'Mac-interface' already exists and is not an empty directory"

An earlier attempt left a folder behind — usually from cloning the wrong
branch, which gives you a README and nothing else. Rather than deleting it,
fetch the branch into it:

```bash
cd ~/Mac-interface
git fetch origin arena/020af178-mac-interface
git checkout FETCH_HEAD
```

> `git checkout arena/020af178-mac-interface` fails on a shallow clone with
> `pathspec did not match any file(s) known to git` — shallow clones only
> fetch `main`, so the remote branch ref was never created. `FETCH_HEAD` is
> the branch you just fetched, and always exists after a fetch.

Then confirm you got the goods:

```bash
ls gilded-theme
```

You should see `README.md  bin  config  docs  folders  icons  scripts  sounds
tests  wallpapers`. If you see only `README.md`, the checkout did not take.

### "no such file or directory: ./bin/gilded"

You are in the wrong folder. `./` means *right here*, so the shell is looking
for `bin/gilded` inside wherever you currently are. Check:

```bash
pwd
```

You want this to end in `Mac-interface/gilded-theme`. If it does not:

```bash
cd ~/Mac-interface/gilded-theme
```

If `cd` itself fails with `no such file or directory`, the folder is not
there — go back to the clone section above.

### Starting over cleanly

If the folder is beyond repair, deleting it costs nothing but the download:

```bash
cd ~
rm -rf Mac-interface
git clone --branch arena/020af178-mac-interface \
  https://github.com/silvermist247/Mac-interface.git
cd Mac-interface/gilded-theme
./bin/gilded install
```

`rm -rf` is permanent — make sure the path is exactly `Mac-interface` before
you press Return. Nothing inside the repo matters: it is all in git.

### Useful things to type when lost

| | |
|---|---|
| `pwd` | where am I |
| `ls` | what is here |
| `ls gilded-theme` | did the download work |
| `cd ~` | go home |
| `cd -` | go back to the last folder |
| `↑` | the previous command, to edit and re-run |
