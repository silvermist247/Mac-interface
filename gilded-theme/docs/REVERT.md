# The Holiday Return Policy

*Written now, in December, not in January when you have forgotten everything.*

There are two layers to the undo:

1. **Everything a script touched** — one command, journaled, exact.
2. **Everything a click touched** — a checklist, because macOS will not let a
   script own these.

---

## Layer 1 — the scripted undo

```bash
./scripts/gilded-revert.sh --dry-run    # see it first; changes nothing
./scripts/gilded-revert.sh              # do it
./scripts/gilded-revert.sh --purge      # do it, then delete the journal
```

That restores:

| What | How |
|---|---|
| every `defaults` key the theme wrote | pre-theme value from `~/.gilded/manifest.tsv`; keys that did not exist are **deleted** |
| the desktop picture | re-applied from the captured `com.apple.desktop` value |
| `~/Library/Sounds/Gilded*.aiff` | deleted |
| `~/Library/LaunchAgents/com.gilded.*.plist` | unloaded and deleted |
| `~/Pictures/Gilded Lock Screen.jpg` | deleted |
| `~/Library/Sounds` backups | restored if a file of that name existed before |
| Dock / Finder / menu bar / WallpaperAgent | restarted |

The journal is plain TSV. Read it before you revert if you want to see the
exact list:

```bash
column -t -s $'\t' ~/.gilded/manifest.tsv | less
```

**It cannot restore a key you changed manually after the theme wrote it** —
the journal records what was there *before*, not a live mirror. If you have
re-tuned the Dock since, those tweaks will be undone along with the theme.

---

## Layer 2 — the clicks

### Focus mode *Festive Hours*

> System Settings → Focus → select **Festive Hours** → **−** (Remove Focus)

### Shortcut *Festive Mode*

> Shortcuts → right-click **Festive Mode** → Delete
> (if you added a Keyboard Shortcut: System Settings → Keyboard →
> Keyboard Shortcuts → Services → uncheck it)

### The music playlist

> Music → right-click **Gilded Evenings** → Delete Playlist
> (the audio files themselves stay; only the playlist goes)

### Folder icons (per folder)

> Right-click the folder → **Get Info** (⌘I)
> Click the small icon at the top-left of the Info window
> Press **⌫**

The system default icon returns immediately. Repeat per folder.

### The `.gold` naming trick

> Rename `2025.gold` → `2025`

Finder drops the custom icon the moment the extension is gone.

### Night Shift

> System Settings → Displays → Night Shift → **Off**
> (or set your previous schedule)

### Screensaver

> System Settings → Screen Saver → choose your previous saver
> Then delete the **Festive** album in Photos if you made it for the theme

### Hot corner

> System Settings → Desktop & Dock → Hot Corners → bottom-right → **—**

### The startup chime

```bash
defaults write -g PlaySoundOnStartup -bool false
```

or Sound → *Play sound on startup* → off.

### Terminal profile

```bash
./scripts/gilded-terminal.sh remove
```

That deletes the `.terminal` profile file and strips the source block from
`~/.zshrc`. The profile may still be listed inside Terminal's own store —
remove it there: Terminal → Settings → Profiles → **Gilded** → **−**.

### The countdown

Remove the plugin file from your xbar/SwiftBar plugin folder, or:

```bash
./scripts/gilded-countdown.sh --agent remove
```

### Widgets

> Right-click desktop → Edit Widgets → **−** on each → Done

### The Festive calendar

> Calendar → right-click **Festive** in the sidebar → Delete

---

## The nuclear option (rebuild-free)

If something is badly tangled and you want the theme gone without debugging it,
take a Time Machine snapshot first (⌘⇧. in Time Machine), then:

```bash
# 1. restore prefs
./scripts/gilded-revert.sh --purge

# 2. remove the icons you set by hand
#    (Get Info → ⌫, per folder)

# 3. remove the Focus, the Shortcut, the calendar, the widgets
#    (the clicks above)

# 4. reboot
sudo shutdown -r now
```

**What you should never need to do:** reinstall macOS, erase the disk, or
reset NVRAM. This theme touches user-level preferences, files under your own
home directory, and nothing else. There is no system file, no `/System`
modification, no NVRAM write, and no kernel extension anywhere in it.

---

## The receipt

Before you revert, save one:

```bash
{
  echo "# Gilded Edition — undo receipt — $(date)"
  echo
  echo "## Journal"
  column -t -s $'\t' ~/.gilded/manifest.tsv
  echo
  echo "## Dry run"
  ./scripts/gilded-revert.sh --dry-run
} > ~/Desktop/gilded-receipt.txt
```

Keep it. Next December, it is the shopping list for dressing the machine again
— or the proof that you left no residue at all.
