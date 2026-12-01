# 🕷️ Mac Spider — a tiny assistant that lives top-left of your screen

A floating, draggable spider that you can click to talk to. It opens apps, searches the web, takes screenshots, remembers notes, controls volume, and more — all from a little panel under the spider.

Built for **Mac mini M4 (Apple Silicon)**. The prototype in this repo runs today with **zero installs** (Python + macOS built-ins only). Below is the full plan: how it works, how to run it, what permissions it needs, and how to turn it into a polished native app.

---

## Quick start (on your Mac)

```bash
# 1. Clone / download this repo
git clone https://github.com/silvermist247/Mac-interface.git
cd Mac-interface

# 2. Run it (Python 3.9+ ships with macOS — no pip installs needed)
python3 spider.py
```

You'll see the spider appear **top-left**, always on top. **Drag it** anywhere, **click it** to open the command panel, type a command, hit Enter.

Try these in the panel:

| Command | What it does |
|---|---|
| `help` | List all commands |
| `open safari` / `open spotify` / `open vscode` | Launch any app by name |
| `search best coffee cape town` | Google search in your browser |
| `time` / `date` | Current time / date |
| `joke` | A spider joke |
| `remember buy milk` → `recall` | Save & recall notes (stored in `~/.mac_spider_data.json`) |
| `copy hello` / `paste` | Clipboard |
| `volume up` / `down` / `mute` | System volume via AppleScript |
| `screenshot` | Saves PNG to `~/Desktop` |
| `lock` | Lock screen |
| `sysinfo` | Mac model / macOS version |
| `hide` / `quit` | Hide (auto-returns in 5s in prototype) / quit |

> **Tip:** Python on macOS may ask for nothing on first run. If `python3` isn't found, install it with `brew install python` (Homebrew) or from python.org. On M4, make sure you get the **Apple Silicon (arm64)** build — `python3 -c "import platform; print(platform.machine())"` should print `arm64`.

---

## How it works (architecture)

```
┌─────────────────────────────────────────────┐
│  Spider window (tkinter, borderless, topmost)│
│  - Canvas drawing: body, 8 animated legs,   │
│    eyes that follow cursor, blink, moods    │
│  - Drag to move · Click to toggle panel     │
└──────────────────┬──────────────────────────┘
                   │ click
┌──────────────────▼──────────────────────────┐
│  Command panel (Toplevel under spider)      │
│  - Text log + entry + quick buttons         │
│  - Runs commands in a background thread     │
└──────────────────┬──────────────────────────┘
                   │
        ┌──────────┴──────────┐
        ▼                     ▼
  ┌───────────┐       ┌──────────────────┐
  │ Parser    │       │ macOS helpers    │
  │ handle_   │──────▶│ open -a <app>    │
  │ command() │       │ osascript (vol)  │
  └───────────┘       │ pbcopy/pbpaste   │
                      │ screencapture    │
                      │ pmset (lock)     │
                      └──────────────────┘
```

- **No dependencies:** `tkinter` is in the standard library. Everything else shells out to tools macOS already has (`open`, `osascript`, `screencapture`…).
- **Always on top:** `attributes("-topmost", True)` + borderless window.
- **Non-blocking:** commands run in a thread so the spider keeps animating.
- **Memory:** notes persist in `~/.mac_spider_data.json` (survives restarts).

### Why Python first?

| Option | Pros | Cons |
|---|---|---|
| **Python + tkinter (this prototype)** ✅ | Runs today, no Xcode, easy to hack | Not a "real" Mac app, no menu bar icon, window styling is limited |
| **SwiftUI / AppKit (native)** | Fastest on M4, menu bar, notifications, Shortcuts, proper `.app` | Needs Xcode, more code, slower iteration |
| **Electron / Tauri** | Web tech, pretty UI | Heavy (Electron ~150 MB), overkill for a widget |

Prototype first → prove the interaction → then port to Swift for the final polish. That's the plan below.

---

## Permissions you'll need (as features grow)

The prototype needs **none** of these — it only uses `open`/`osascript` for basic actions. As you add power features, macOS will prompt you:

| Permission | Where to grant | Needed for |
|---|---|---|
| **Automation** | System Settings → Privacy & Security → Automation | Spider controlling other apps via AppleScript (e.g. "tell Safari to…") |
| **Accessibility** | … → Accessibility | Simulating keystrokes/clicks, reading other windows |
| **Screen Recording** | … → Screen Recording | Spider "seeing" your screen (e.g. "what's on my screen?") |
| **Notifications** | … → Notifications | Reminders / alerts from the spider |
| **Microphone** | … → Microphone | Voice input (Phase 4) |

> On M4 these prompts appear the first time the spider tries the action. Approve them and restart the spider.

---

## Make it start automatically (LaunchAgent)

So the spider is always there after login:

```bash
# Create ~/Library/LaunchAgents/com.spider.mac.plist with:
# (replace /Users/YOURNAME with your home folder)
cat > ~/Library/LaunchAgents/com.spider.mac.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.spider.mac</string>
  <key>ProgramArguments</key>
  <array><string>/usr/bin/python3</string><string>/Users/YOURNAME/Mac-interface/spider.py</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict>
</plist>
EOF
launchctl load ~/Library/LaunchAgents/com.spider.mac.plist
```

---

## Roadmap — from prototype to real Mac app

### Phase 1 — Prototype ✅ (this repo)
- [x] Floating draggable spider, top-left, always on top
- [x] Click-to-open panel, command parser, animated reactions
- [x] Core commands: open apps, search, notes, clipboard, volume, screenshot

### Phase 2 — Polish the prototype (1–2 days)
- Global hotkey (`Cmd+Space` to summon) via `pynput` or Quartz
- Menu bar icon (so `hide` doesn't need the 5s auto-return hack)
- Speech bubble that shows the spider's reply above its head
- More commands: `remind me in 10 minutes …`, `play <song>`, `brightness up/down`, `wifi off/on`
- Custom spider art (replace canvas drawing with a PNG/GIF sprite)

### Phase 3 — Native SwiftUI app (the "real" version)
Port to Swift for speed, menu bar integration, and a proper `.app` bundle:

```swift
// Sketch — see native/ folder for the full starter
import SwiftUI

@main struct MacSpiderApp: App {
    var body: some Scene {
        MenuBarExtra("🕷️", systemImage: "ant") { SpiderPanel() }
            .menuBarExtraStyle(.window)
    }
}
```

Native wins on M4: menu bar presence, system Shortcuts integration (`INIntents`), notifications, and no Python runtime. The command logic ports 1:1 (`Process()` instead of `subprocess`, `NSAppleScript` instead of `osascript`).

### Phase 4 — Smarter spider
- **Voice:** `Speech` framework (on-device dictation) — "Hey spider, open Spotify"
- **AI:** local model (Ollama / Apple Intelligence) to interpret free-form requests
- **Vision:** ScreenCaptureKit + on-device OCR so the spider can answer "what's on my screen?"
- **Shortcuts:** trigger any macOS Shortcut ("Hey spider, run my Morning Routine")

---

## Project structure

```
Mac-interface/
├── spider.py      # The whole prototype (single file, ~480 lines)
├── README.md      # This guide
└── native/        # SwiftUI starter for Phase 3
    └── MacSpider.swift
```

## Troubleshooting

- **Spider doesn't appear:** check Terminal for errors; try `python3 spider.py` from the repo folder.
- **`open -a` fails for an app:** use the exact name from `/Applications` (e.g. `open -a "Visual Studio Code"`).
- **Window behind others:** the spider sets topmost on launch; if another app steals focus, click the spider to re-raise it.
- **Python is Intel (x86_64) on your M4:** reinstall the arm64 build — `arch -arm64 python3 spider.py` forces native.

---

Made for Mac mini M4 · Apple Silicon native · No dependencies
