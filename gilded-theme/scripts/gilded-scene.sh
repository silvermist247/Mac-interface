#!/usr/bin/env bash
#
#  gilded-scene.sh — the living wallpaper
#
#  The still wallpapers are finished images; macOS draws them as flat bitmaps
#  and never sends them a mouse event, so they can never react to anything.
#  This script builds and runs the alternative: the same composition drawn
#  live on a canvas, hosted in a borderless window pinned to the desktop, with
#  snowflakes that scatter from your pointer and spring back.
#
#  Usage:
#    ./scripts/gilded-scene.sh build            compile the host app
#    ./scripts/gilded-scene.sh run              start the scene
#    ./scripts/gilded-scene.sh run --passive    behind the icons (no hover)
#    ./scripts/gilded-scene.sh stop             stop it
#    ./scripts/gilded-scene.sh preview          open the scene in a browser
#    ./scripts/gilded-scene.sh install-agent    start it at login
#    ./scripts/gilded-scene.sh uninstall-agent
#    ./scripts/gilded-scene.sh status
#
#  Requirements: Xcode Command Line Tools (swiftc). Everything else ships.
#
#  The trade-off, stated plainly: a window that receives hover cannot sit
#  behind Finder's desktop icons — the level that allows one forbids the
#  other. Interactive mode therefore covers the icons; --passive sits behind
#  them and gives up hover. There is no third option in the window server.
#
set -uo pipefail

# shellcheck source=lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

SCENE_DIR="$GILDED_ROOT/scene"
SRC="$SCENE_DIR/main.swift"
HTML="$SCENE_DIR/gilded-scene.html"
BIN="$GILDED_ROOT/bin/GildedScene"
APP="$GILDED_ROOT/bin/GildedScene.app"
AGENT="$GILDED_HOME/Library/LaunchAgents/com.gilded.scene.plist"
LOG="$GILDED_STATE_DIR/scene.log"

# ─────────────────────────────────────────────────────────────────────────────
cmd_build() {
  banner "Scene · build"
  [[ -f $SRC ]]  || die "missing $SRC"
  [[ -f $HTML ]] || die "missing $HTML"
  command -v swiftc >/dev/null 2>&1 || {
    die "swiftc not found — install the Command Line Tools:
       xcode-select --install"
  }

  mkdir -p "$GILDED_ROOT/bin" || die "cannot create bin/"
  note "compiling $(basename "$SRC")"
  # -O keeps the JavaScriptCore host at full speed; the app is tiny either way.
  if ! swiftc -O -o "$BIN" "$SRC" 2>"$GILDED_STATE_DIR/build.log"; then
    warn "compile failed:"
    sed 's/^/    /' "$GILDED_STATE_DIR/build.log" | head -20
    die "see $GILDED_STATE_DIR/build.log"
  fi
  step "built $(basename "$BIN")"

  # A .app bundle makes it behave like a real app to the window server and to
  # Login Items: without a bundle, an accessory window can be treated as a
  # background-only process and never appear at all on some releases.
  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp -f "$BIN" "$APP/Contents/MacOS/GildedScene" || die "cannot populate bundle"
  cp -f "$HTML" "$APP/Contents/Resources/gilded-scene.html" || die "cannot copy scene"
  cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>GildedScene</string>
  <key>CFBundleDisplayName</key><string>The Gilded Scene</string>
  <key>CFBundleIdentifier</key><string>com.gilded.scene</string>
  <key>CFBundleExecutable</key><string>GildedScene</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST
  step "bundled GildedScene.app"
  note "run it with:  ./bin/gilded scene run"
}

# ─────────────────────────────────────────────────────────────────────────────
cmd_stop() {
  if pgrep -f "GildedScene" >/dev/null 2>&1; then
    pkill -f "GildedScene" 2>/dev/null || true
    sleep 0.2
    step "scene stopped"
  else
    note "scene is not running"
  fi
}

cmd_run() {
  local passive=0
  while (( $# )); do
    case "$1" in
      --passive) passive=1; shift ;;
      --opacity) shift; shift ;;
      *) shift ;;
    esac
  done
  [[ -x $APP/Contents/MacOS/GildedScene ]] || cmd_build
  cmd_stop

  local args=(--html "$APP/Contents/Resources/gilded-scene.html")
  (( passive )) && args+=(--passive)

  banner "Scene · running"
  open -n "$APP" --args "${args[@]}" || die "could not launch GildedScene"
  sleep 0.6
  if pgrep -f "GildedScene" >/dev/null 2>&1; then
    step "the scene is live"
    if (( passive )); then
      note "passive: behind the desktop icons, no hover"
    else
      note "interactive: hover the snowflakes — they scatter and light up"
      note "this covers your desktop icons; 'gilded scene run --passive' restores them"
    fi
    note "stop with:  ./bin/gilded scene stop"
  else
    warn "GildedScene exited immediately — check $LOG"
    note "a common cause: the desktop level is refused on this display setup"
  fi
}

cmd_preview() {
  banner "Scene · preview"
  [[ -f $HTML ]] || die "missing $HTML"

  # Serve rather than open the file directly. Two reasons, both learned the
  # hard way: file:// runs the page in an opaque origin that some Safari
  # versions treat oddly for canvas and pointer capture, and — more often —
  # browsers cache a local HTML file hard enough that editing it changes
  # nothing on screen. A served copy with no-store headers always reflects
  # what is on disk.
  local port="${GILDED_PREVIEW_PORT:-8791}"
  local dir="$GILDED_ROOT/scene"

  # Cache-buster in the query string as well, for browsers that ignore
  # no-store on file-backed responses.
  local stamp; stamp=$(date +%s)

  if command -v python3 >/dev/null 2>&1; then
    ( cd "$dir" && exec python3 -c "
import http.server, socketserver
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control','no-store, no-cache, must-revalidate, max-age=0')
        self.send_header('Pragma','no-cache')
        super().end_headers()
    def log_message(self,*a): pass
socketserver.TCPServer.allow_reuse_address=True
with socketserver.TCPServer(('127.0.0.1', $port), H) as h: h.serve_forever()
" >/dev/null 2>&1 & ) 
    sleep 0.7
    open "http://127.0.0.1:${port}/gilded-scene.html?v=${stamp}"
    step "preview at http://127.0.0.1:${port}/gilded-scene.html"
    note "served with no-store, so an edit shows up on reload"
    note "stop the server with:  pkill -f 'http.server|SimpleHTTPRequestHandler'"
  else
    open "$HTML?${stamp}"
    note "python3 not found — opened the file directly, which may be cached"
  fi
}

cmd_agent() {
  local action="${1:-install}"
  case "$action" in
    install)
      mkdir -p "$(dirname "$AGENT")" || die "cannot create LaunchAgents"
      cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.gilded.scene</string>
  <key>ProgramArguments</key>
  <array>
    <string>${APP}/Contents/MacOS/GildedScene</string>
    <string>--html</string>
    <string>${APP}/Contents/Resources/gilded-scene.html</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><false/>
  <key>StandardOutPath</key><string>${LOG}</string>
  <key>StandardErrorPath</key><string>${LOG}</string>
</dict>
</plist>
PLIST
      manifest_put file "$AGENT" "__ABSENT__"
      launchctl bootout "gui/$(id -u)/com.gilded.scene" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$AGENT" 2>/dev/null \
        || launchctl load -w "$AGENT" 2>/dev/null \
        || warn "could not load the agent"
      step "scene will start at login"
      ;;
    uninstall)
      launchctl bootout "gui/$(id -u)/com.gilded.scene" 2>/dev/null || true
      launchctl unload -w "$AGENT" 2>/dev/null || true
      rm -f "$AGENT"
      step "scene will no longer start at login"
      ;;
    *) die "install-agent: use install or uninstall" ;;
  esac
}

cmd_status() {
  banner "Scene · status"
  [[ -f $SRC ]] && step "source      scene/main.swift" || warn "source      missing"
  [[ -f $HTML ]] && step "canvas      scene/gilded-scene.html" || warn "canvas      missing"
  [[ -x $APP/Contents/MacOS/GildedScene ]] && step "binary      built" || note "binary      not built (run: build)"
  if pgrep -f "GildedScene" >/dev/null 2>&1; then
    step "running     yes (pid $(pgrep -f GildedScene | head -1))"
  else
    note "running     no"
  fi
  [[ -f $AGENT ]] && note "login item  installed" || note "login item  not installed"
  echo
  note "the still wallpapers cannot hover — that is a property of the"
  note "window server, not a missing feature. This scene is the answer."
}

case "${1:-}" in
  build)           cmd_build ;;
  run)             shift; cmd_run "$@" ;;
  stop)            cmd_stop ;;
  preview)         cmd_preview ;;
  install-agent)   cmd_agent install ;;
  uninstall-agent) cmd_agent uninstall ;;
  status)          cmd_status ;;
  -h|--help|"")    awk 'NR>2 && /^#/ { sub(/^# ?/, ""); print; next } NR>2 { exit }' "$0" ;;
  *)               die "unknown command: $1 (build|run|stop|preview|install-agent|uninstall-agent|status)" ;;
esac
