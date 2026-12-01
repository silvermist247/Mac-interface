#!/usr/bin/env python3
"""
🕷️ Mac Spider — a tiny always-on-top assistant for macOS (Apple Silicon / M4)

Run on your Mac:
    python3 spider.py

No dependencies — uses only Python's built-in tkinter + macOS tools
(`open`, `osascript`). Works on macOS 13+ / Apple Silicon.

Features:
- Floating spider, top-left by default, always on top, draggable
- Click spider to open/close command panel
- Animated legs, blinking eyes that follow your cursor
- Commands: open apps, web search, time, jokes, reminders, clipboard,
  volume, screenshot, lock, etc. (type `help` in the panel)
"""

import tkinter as tk
import math
import random
import subprocess
import json
import os
import time
import threading
from datetime import datetime
from pathlib import Path

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
SPIDER_SIZE = 180          # canvas size in px
PANEL_W, PANEL_H = 340, 420
BG = "#1a1b26"
PANEL_BG = "#24283b"
ACCENT = "#7aa2f7"
TEXT_FG = "#c0caf5"
MUTED = "#565f89"

DATA_FILE = Path.home() / ".mac_spider_data.json"

JOKES = [
    "Why did the spider go to the gym? To get web-strong!",
    "I'm not lazy, I'm just in energy-saving mode. Like a spider.",
    "I told my web a secret once. It never told anyone. Good listener.",
    "Eight legs, zero complaints. That's the dream.",
    "I don't do bugs. I AM the bug. 🕷️",
]

# ---------------------------------------------------------------------------
# Data helpers (reminders / memory)
# ---------------------------------------------------------------------------
def load_data():
    if DATA_FILE.exists():
        try:
            return json.loads(DATA_FILE.read_text())
        except Exception:
            return {"memories": []}
    return {"memories": []}

def save_data(data):
    try:
        DATA_FILE.write_text(json.dumps(data, indent=2))
    except Exception:
        pass

DATA = load_data()

# ---------------------------------------------------------------------------
# Command execution — macOS helpers
# ---------------------------------------------------------------------------
def run(cmd, shell=False):
    """Run a shell command, return stdout or error string."""
    try:
        r = subprocess.run(cmd, shell=shell, capture_output=True, text=True, timeout=8)
        return (r.stdout or r.stderr or "").strip()
    except Exception as e:
        return f"Error: {e}"

def open_app(name):
    # `open -a` works for any app in /Applications
    return run(["open", "-a", name])

def open_url(url):
    return run(["open", url])

def osascript(script):
    return run(["osascript", "-e", script])

def get_clipboard():
    return run(["pbpaste"])

def set_clipboard(text):
    try:
        subprocess.run(["pbcopy"], input=text, text=True, timeout=5)
        return "Copied to clipboard!"
    except Exception as e:
        return f"Error: {e}"

# ---------------------------------------------------------------------------
# Command parser
# ---------------------------------------------------------------------------
def handle_command(raw: str) -> str:
    text = raw.strip()
    if not text:
        return ""
    low = text.lower()

    if low in ("help", "?", "commands"):
        return (
            "Commands:\n"
            "  open <app>        e.g. open safari / open spotify\n"
            "  search <query>    Google search\n"
            "  time / date\n"
            "  joke\n"
            "  remember <text>   save a note\n"
            "  recall            show saved notes\n"
            "  forget            clear saved notes\n"
            "  copy <text>       copy to clipboard\n"
            "  paste             show clipboard\n"
            "  volume up/down/mute\n"
            "  screenshot        save to ~/Desktop\n"
            "  lock              lock screen\n"
            "  whoami / sysinfo  Mac info\n"
            "  clear             clear panel\n"
            "  hide / quit"
        )

    if low.startswith("open "):
        app = text[5:].strip()
        # Normalise common names
        mapping = {
            "safari": "Safari", "chrome": "Google Chrome", "firefox": "Firefox",
            "spotify": "Spotify", "vscode": "Visual Studio Code", "code": "Visual Studio Code",
            "terminal": "Terminal", "finder": "Finder", "notes": "Notes",
            "music": "Music", "messages": "Messages", "slack": "Slack",
            "discord": "Discord", "figma": "Figma", "notion": "Notion",
        }
        app_name = mapping.get(app.lower(), app)
        open_app(app_name)
        return f"Opening {app_name}…"

    if low.startswith("search "):
        q = text[7:].strip()
        open_url(f"https://www.google.com/search?q={q.replace(' ', '+')}")
        return f"Searching for '{q}'…"

    if low == "time":
        return f"It's {datetime.now().strftime('%I:%M %p')} on {datetime.now().strftime('%A, %B %d')}."
    if low == "date":
        return datetime.now().strftime("%A, %B %d, %Y")

    if low == "joke":
        return random.choice(JOKES)

    if low.startswith("remember "):
        note = text[9:].strip()
        DATA.setdefault("memories", []).append({"text": note, "at": datetime.now().isoformat()})
        save_data(DATA)
        return f"Got it! I'll remember: {note}"

    if low == "recall":
        mems = DATA.get("memories", [])
        if not mems:
            return "Nothing saved yet. Try: remember buy milk"
        return "Saved notes:\n" + "\n".join(f"• {m['text']}" for m in mems[-10:])

    if low == "forget":
        DATA["memories"] = []
        save_data(DATA)
        return "Cleared all saved notes."

    if low.startswith("copy "):
        return set_clipboard(text[5:].strip())

    if low == "paste":
        return f"Clipboard: {get_clipboard() or '(empty)'}"

    if low.startswith("volume"):
        if "up" in low:
            osascript("set volume output volume (output volume of (get volume settings) + 10)")
            return "Volume up 🔊"
        if "down" in low:
            osascript("set volume output volume (output volume of (get volume settings) - 10)")
            return "Volume down 🔉"
        if "mute" in low:
            osascript("set volume output muted true")
            return "Muted 🔇"
        return "Try: volume up / down / mute"

    if low == "screenshot":
        path = Path.home() / "Desktop" / f"spider-shot-{datetime.now().strftime('%H%M%S')}.png"
        run(["screencapture", str(path)])
        return f"Screenshot saved to Desktop: {path.name}"

    if low == "lock":
        run(["pmset", "displaysleepnow"])
        return "Locking screen…"

    if low in ("whoami", "sysinfo"):
        info = run(["system_profiler", "SPHardwareDataType"])
        # Short version
        model = run(["sysctl", "-n", "machdep.cpu.brand_string"])
        os_ver = run(["sw_vers", "-productVersion"])
        return f"Mac ({model or 'Apple Silicon'})\nmacOS {os_ver}\nUser: {os.environ.get('USER', '?')}"

    if low == "clear":
        return "__CLEAR__"

    if low in ("hide", "minimise", "minimize"):
        return "__HIDE__"

    if low in ("quit", "exit", "bye"):
        return "__QUIT__"

    if low in ("hi", "hello", "hey"):
        return random.choice(["Hey! 👋 What can I do for you?", "Hi there! Type 'help' to see what I can do.", "Hello! 🕷️ Ready when you are."])

    return f"I don't know '{text}' yet. Type 'help' for commands."

# ---------------------------------------------------------------------------
# Spider window
# ---------------------------------------------------------------------------
class SpiderApp:
    def __init__(self, root):
        self.root = root
        self.root.title("🕷️ Spider")
        self.root.overrideredirect(True)          # borderless
        self.root.configure(bg=BG)
        self.root.attributes("-topmost", True)    # always on top
        try:
            self.root.attributes("-transparentcolor", BG)  # best-effort transparency
        except Exception:
            pass

        # Position: top-left with a small margin
        self.root.geometry(f"{SPIDER_SIZE}x{SPIDER_SIZE}+24+24")

        self.canvas = tk.Canvas(root, width=SPIDER_SIZE, height=SPIDER_SIZE,
                                bg=BG, highlightthickness=0, cursor="hand2")
        self.canvas.pack()

        # Drag state
        self._drag_x = self._drag_y = 0
        self._dragging = False
        self._moved = False

        self.canvas.bind("<ButtonPress-1>", self._on_press)
        self.canvas.bind("<B1-Motion>", self._on_drag)
        self.canvas.bind("<ButtonRelease-1>", self._on_release)

        # Animation state
        self.t = 0
        self.blink = 0
        self.mood = "idle"   # idle | happy | thinking
        self.mood_until = 0
        self.mouse_x, self.mouse_y = SPIDER_SIZE//2, SPIDER_SIZE//2
        self.root.bind("<Motion>", self._track_mouse)

        # Speech label (inside spider window, top)
        self.speech = tk.Label(root, text="hi! click me 🕷️", bg=BG, fg=TEXT_FG,
                               font=("Helvetica", 10), wraplength=160)
        self.speech.place(x=SPIDER_SIZE//2, y=8, anchor="n")

        self.panel = None
        self._animate()

    # -- mouse / drag -------------------------------------------------------
    def _track_mouse(self, e):
        self.mouse_x, self.mouse_y = e.x_root, e.y_root

    def _on_press(self, e):
        self._drag_x, self._drag_y = e.x, e.y
        self._dragging = True
        self._moved = False

    def _on_drag(self, e):
        if not self._dragging:
            return
        dx, dy = e.x - self._drag_x, e.y - self._drag_y
        if abs(dx) + abs(dy) > 4:
            self._moved = True
        x = self.root.winfo_x() + dx
        y = self.root.winfo_y() + dy
        self.root.geometry(f"+{x}+{y}")
        if self.panel:
            self._place_panel()

    def _on_release(self, e):
        self._dragging = False
        if not self._moved:
            self.toggle_panel()

    # -- panel --------------------------------------------------------------
    def toggle_panel(self):
        if self.panel and self.panel.winfo_exists():
            self.panel.destroy()
            self.panel = None
            self._say("hi! click me 🕷️")
        else:
            self._open_panel()

    def _place_panel(self):
        if not self.panel:
            return
        x = self.root.winfo_x()
        y = self.root.winfo_y() + SPIDER_SIZE + 4
        # Keep on screen
        sw = self.root.winfo_screenwidth()
        if x + PANEL_W > sw:
            x = sw - PANEL_W - 10
        self.panel.geometry(f"{PANEL_W}x{PANEL_H}+{x}+{y}")

    def _open_panel(self):
        self.panel = tk.Toplevel(self.root)
        self.panel.overrideredirect(True)
        self.panel.configure(bg=PANEL_BG)
        self.panel.attributes("-topmost", True)
        self.panel.geometry(f"{PANEL_W}x{PANEL_H}")
        self._place_panel()

        # Header
        header = tk.Frame(self.panel, bg=PANEL_BG)
        header.pack(fill="x", padx=10, pady=(10, 4))
        tk.Label(header, text="🕷️ Spider", bg=PANEL_BG, fg=TEXT_FG,
                 font=("Helvetica", 13, "bold")).pack(side="left")
        tk.Button(header, text="✕", bg=PANEL_BG, fg=MUTED, bd=0,
                  command=self.toggle_panel).pack(side="right")

        # Log
        self.log = tk.Text(self.panel, bg="#1a1b26", fg=TEXT_FG, bd=0,
                           font=("Menlo", 11), wrap="word", height=14)
        self.log.pack(fill="both", expand=True, padx=10, pady=6)
        self.log.insert("end", "Spider: hi! Type a command below.\nTry 'help'.\n")
        self.log.config(state="disabled")

        # Quick buttons
        btns = tk.Frame(self.panel, bg=PANEL_BG)
        btns.pack(fill="x", padx=10, pady=4)
        for label, cmd in [("Help", "help"), ("Time", "time"), ("Joke", "joke"),
                           ("Screenshot", "screenshot"), ("Hide", "hide")]:
            tk.Button(btns, text=label, bg=ACCENT, fg="#1a1b26", bd=0,
                      font=("Helvetica", 10, "bold"),
                      command=lambda c=cmd: self._submit(c)).pack(side="left", padx=2)

        # Entry
        entry_frame = tk.Frame(self.panel, bg=PANEL_BG)
        entry_frame.pack(fill="x", padx=10, pady=(4, 10))
        self.entry = tk.Entry(entry_frame, bg="#1a1b26", fg=TEXT_FG, bd=0,
                              font=("Helvetica", 12), insertbackground=TEXT_FG)
        self.entry.pack(side="left", fill="x", expand=True, ipady=6, padx=(0, 6))
        tk.Button(entry_frame, text="➤", bg=ACCENT, fg="#1a1b26", bd=0,
                  font=("Helvetica", 12, "bold"),
                  command=lambda: self._submit(self.entry.get())).pack(side="right", ipadx=8, ipady=4)
        self.entry.bind("<Return>", lambda e: self._submit(self.entry.get()))
        self.entry.focus_set()

    def _submit(self, cmd):
        cmd = (cmd or "").strip()
        if not cmd:
            return
        if hasattr(self, "entry"):
            try:
                self.entry.delete(0, "end")
            except Exception:
                pass
        self._log(f"You: {cmd}")
        self._say("thinking…", mood="thinking")

        def work():
            reply = handle_command(cmd)
            # Back to UI thread
            self.root.after(0, lambda: self._handle_reply(reply))

        threading.Thread(target=work, daemon=True).start()

    def _handle_reply(self, reply):
        if reply == "__CLEAR__":
            self.log.config(state="normal")
            self.log.delete("1.0", "end")
            self.log.config(state="disabled")
            self._say("cleared!")
            return
        if reply == "__HIDE__":
            self._say("hiding… click the menu bar to bring me back!")
            self.root.withdraw()
            # Re-show after 5s as a demo (real version: use menu bar icon)
            self.root.after(5000, self.root.deiconify)
            return
        if reply == "__QUIT__":
            self._say("bye! 🕷️")
            self.root.after(600, self.root.destroy)
            return
        self._log(f"Spider: {reply}")
        self._say(reply.split("\n")[0][:60], mood="happy")

    def _log(self, msg):
        if not self.panel or not self.panel.winfo_exists():
            return
        self.log.config(state="normal")
        self.log.insert("end", msg + "\n")
        self.log.see("end")
        self.log.config(state="disabled")

    def _say(self, text, mood=None):
        self.speech.config(text=text)
        if mood:
            self.mood = mood
            self.mood_until = time.time() + 2.5

    # -- drawing ------------------------------------------------------------
    def _animate(self):
        self.t += 0.08
        if time.time() > self.mood_until:
            self.mood = "idle"
        # Blink every ~3s
        if int(self.t * 10) % 30 == 0:
            self.blink = 3
        if self.blink > 0:
            self.blink -= 1

        c = self.canvas
        c.delete("all")
        cx, cy = SPIDER_SIZE // 2, SPIDER_SIZE // 2 + 18
        bob = math.sin(self.t * 2) * 3

        # Legs (8) — animated wiggle
        leg_color = "#9aa5ce"
        for side in (-1, 1):
            for i in range(4):
                phase = self.t * 3 + i * 0.7 + (0 if side > 0 else math.pi)
                wiggle = math.sin(phase) * 6
                # Joint positions
                hip_x = cx + side * 18
                hip_y = cy - 18 + i * 10
                knee_x = cx + side * (48 + wiggle)
                knee_y = cy - 34 + i * 14
                foot_x = cx + side * (72 + wiggle * 1.4)
                foot_y = cy - 6 + i * 16
                c.create_line(hip_x, hip_y, knee_x, knee_y, fill=leg_color, width=4, capstyle="round")
                c.create_line(knee_x, knee_y, foot_x, foot_y, fill=leg_color, width=3, capstyle="round")

        # Abdomen + head
        c.create_oval(cx-34, cy-6+bob, cx+34, cy+52+bob, fill="#3b4261", outline="#565f89", width=2)
        c.create_oval(cx-22, cy-30+bob, cx+22, cy+12+bob, fill="#414868", outline="#565f89", width=2)

        # Eyes — follow cursor
        wx, wy = self.root.winfo_x(), self.root.winfo_y()
        dx = max(-4, min(4, (self.mouse_x - (wx + cx)) / 40))
        dy = max(-3, min(3, (self.mouse_y - (wy + cy)) / 40))
        for ex in (-9, 9):
            if self.blink > 0:
                c.create_line(cx+ex-5, cy-12+bob, cx+ex+5, cy-12+bob, fill="white", width=2)
            else:
                c.create_oval(cx+ex-7, cy-19+bob, cx+ex+7, cy-5+bob, fill="white")
                c.create_oval(cx+ex-3+dx, cy-16+bob+dy, cx+ex+3+dx, cy-10+bob+dy, fill="#1a1b26")

        # Fangs / smile
        if self.mood == "happy":
            c.create_arc(cx-10, cy-2+bob, cx+10, cy+10+bob, start=200, extent=140, fill="white", width=2)
        elif self.mood == "thinking":
            c.create_text(cx, cy+2+bob, text="…", fill="white", font=("Helvetica", 12))
        else:
            c.create_line(cx-6, cy+2+bob, cx+6, cy+2+bob, fill="white", width=2)

        # Blush
        c.create_oval(cx-18, cy-4+bob, cx-10, cy+2+bob, fill="#f7768e")
        c.create_oval(cx+10, cy-4+bob, cx+18, cy+2+bob, fill="#f7768e")

        self.root.after(50, self._animate)

# ---------------------------------------------------------------------------
def main():
    root = tk.Tk()
    app = SpiderApp(root)
    print("🕷️ Spider is running! Drag me around, click me to talk.")
    print("Type 'help' in the panel for commands. Ctrl+C to quit.")
    root.mainloop()

if __name__ == "__main__":
    main()
