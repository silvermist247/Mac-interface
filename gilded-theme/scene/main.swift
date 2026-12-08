//
//  main.swift — GildedScene
//
//  Hosts scene/gilded-scene.html in a borderless window pinned to the desktop,
//  so the scene behaves like a wallpaper but can still receive pointer events.
//
//  Why this exists: a desktop *picture* is a flat bitmap. macOS hands it to
//  the window server and never routes mouse events to it, so a static
//  wallpaper can never react to hover, no matter what language it is written
//  in. The only way to get a living background is a window — and the only
//  level that sits behind Finder's icons while still receiving events is
//  kCGDesktopWindowLevel… with one catch, documented at `windowLevel` below.
//
//  Built by scripts/gilded-scene.sh. Not sandboxed: it reads one local file.
//

import Cocoa
import WebKit

// ─────────────────────────────────────────────────────────────────────────────
//  Command line
// ─────────────────────────────────────────────────────────────────────────────

struct Options {
    var html: URL?
    var style: String = "evergreen"
    var opacity: CGFloat = 1.0
    var interactive: Bool = true

    static func parse(_ args: [String]) -> Options {
        var o = Options()
        var i = 1
        while i < args.count {
            switch args[i] {
            case "--html" where i + 1 < args.count:
                o.html = URL(fileURLWithPath: args[i + 1]); i += 1
            case "--style" where i + 1 < args.count:
                o.style = args[i + 1]; i += 1
            case "--opacity" where i + 1 < args.count:
                o.opacity = CGFloat(Double(args[i + 1]) ?? 1.0); i += 1
            case "--passive":
                o.interactive = false
            case "--help", "-h":
                print("""
                GildedScene — the living wallpaper

                  GildedScene --html <path> [--style evergreen|burgundy|ivory]
                              [--opacity 0..1] [--passive]

                  --passive   do not take pointer events; sit behind the icons
                              like a normal wallpaper (no hover)

                Without --passive the window sits just above the desktop but
                below normal windows, so it receives hover and still stays
                behind everything you are working in.
                """)
                exit(0)
            default:
                break
            }
            i += 1
        }
        return o
    }
}

let opts = Options.parse(CommandLine.arguments)

// ─────────────────────────────────────────────────────────────────────────────
//  Desktop geometry
//
//  A window at desktop level is *behind* the menu bar and behind every other
//  window, including Finder's desktop icons. So it must not cover the whole
//  screen or it will hide the icons; and it must be re-fitted whenever the
//  screen configuration changes, because "the desktop" is not one rectangle
//  on a multi-display Mac.
// ─────────────────────────────────────────────────────────────────────────────

func desktopFrame(for screen: NSScreen) -> NSRect {
    // -visibleFrame excludes the menu bar and Dock. The desktop picture fills
    // the whole screen, but the part a person actually sees unobstructed is
    // this. We use visibleFrame so the scene is never hidden under the Dock.
    screen.visibleFrame
}

// ─────────────────────────────────────────────────────────────────────────────
//  The app
// ─────────────────────────────────────────────────────────────────────────────

final class SceneWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildWindows()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    @objc func screensChanged() {
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        buildWindows()
    }

    /// The window level.
    ///
    /// `kCGDesktopWindowLevelBackGroundWindow` (raw -2147483623) sits behind
    /// the desktop icons — a true wallpaper, but events never reach it, so
    /// there is no hover.
    ///
    /// `kCGDesktopWindowLevel` + 1 sits just above the icons and just below
    /// ordinary windows. It receives pointer events, stays out of the way of
    /// your work, and hides the icons beneath it. That is the trade the
    /// interactive mode makes, and it is why `--passive` exists.
    func windowLevel(interactive: Bool) -> NSWindow.Level {
        if interactive {
            return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        }
        return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
    }

    func buildWindows() {
        guard let html = opts.html else {
            FileHandle.standardError.write(Data("GildedScene: --html is required\n".utf8))
            NSApp.terminate(nil)
            return
        }

        for screen in NSScreen.screens {
            let frame = desktopFrame(for: screen)
            let win = SceneWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )

            win.level = windowLevel(interactive: opts.interactive)
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.ignoresMouseEvents = !opts.interactive
            win.collectionBehavior = [
                .canJoinAllSpaces,      // one scene across every Space
                .stationary,            // do not drift when switching Spaces
                .ignoresCycle,          // never appears in ⌘`
                .fullScreenAuxiliary,
            ]
            win.alphaValue = opts.opacity
            win.isMovable = false
            win.title = "GildedScene"

            let config = WKWebViewConfiguration()
            config.suppressesIncrementalRendering = false
            // Local file only: nothing in this scene fetches from the network.
            config.websiteDataStore = .nonPersistent()

            let web = WKWebView(frame: win.contentLayoutRect, configuration: config)
            web.setValue(false, forKey: "drawsBackground")
            web.autoresizingMask = [.width, .height]
            web.navigationDelegate = self

            let url = html
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
            win.contentView = web

            win.orderFrontRegardless()
            windows.append(win)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool {
        false
    }
}

extension AppDelegate: WKNavigationDelegate {
    // A scene that fails to load would otherwise leave a black rectangle over
    // the desktop, which looks like a bug in the OS rather than in us.
    func webView(_ webView: WKWebView, didFailProvisionalNavigation: WKNavigation!,
                 withError error: Error) {
        FileHandle.standardError.write(Data("GildedScene: scene failed to load — \(error)\n".utf8))
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
