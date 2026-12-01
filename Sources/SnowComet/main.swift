import AppKit
import CoreGraphics
import ServiceManagement

extension Notification.Name {
    static let snowSettingsChanged = Notification.Name("snowSettingsChanged")
    static let snowResetDrifts    = Notification.Name("snowResetDrifts")
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private var windows: [NSWindow] = []
    private var statusItem: NSStatusItem!
    private var fullscreenTimer: Timer?
    private var hiddenWindowIndices = Set<Int>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildOverlayWindows()
        buildStatusBar()
        startFullscreenMonitor()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.buildOverlayWindows()
        }
    }

    // MARK: - Fullscreen detection
    //
    // Polls the public window list every 0.9 s. If any normal-level window
    // from another process covers ≥85% of a screen (fullscreen video,
    // fullscreen app, presentation…), that screen's overlay is hidden; when
    // it no longer is, the overlay returns. No special permissions required.

    private func startFullscreenMonitor() {
        fullscreenTimer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: true) { [weak self] _ in
            self?.updateFullscreenVisibility()
        }
    }

    private func updateFullscreenVisibility() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else {
            return // can't inspect the window list — leave overlay state alone
        }

        let myPID = Int(ProcessInfo.processInfo.processIdentifier)
        // Screen Coordinates for CGWindowList use y-down from the top of the primary screen.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0

        for (index, screen) in NSScreen.screens.enumerated() {
            guard index < windows.count else { continue }

            let f = screen.frame
            let cgScreen = CGRect(x: f.origin.x,
                                  y: primaryHeight - f.origin.y - f.height,
                                  width: f.width,
                                  height: f.height)
            let screenArea = cgScreen.width * cgScreen.height
            guard screenArea > 0 else { continue }

            var covered = false
            for entry in list {
                guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0,
                      let ownerPID = entry[kCGWindowOwnerPID as String] as? Int, ownerPID != myPID,
                      let bounds = entry[kCGWindowBounds as String] as? [String: Any],
                      let bx = bounds["X"] as? Double,
                      let by = bounds["Y"] as? Double,
                      let bw = bounds["Width"] as? Double,
                      let bh = bounds["Height"] as? Double
                else { continue }

                let rect = CGRect(x: bx, y: by, width: bw, height: bh)
                let intersection = rect.intersection(cgScreen)
                guard !intersection.isNull else { continue }
                let coverage = (intersection.width * intersection.height) / screenArea
                if coverage >= 0.85 {
                    covered = true
                    break
                }
            }

            let window = windows[index]
            if covered {
                if !hiddenWindowIndices.contains(index) {
                    window.orderOut(nil)
                    hiddenWindowIndices.insert(index)
                }
            } else if hiddenWindowIndices.contains(index) {
                window.orderFrontRegardless()
                hiddenWindowIndices.remove(index)
            }
        }
    }

    // MARK: - Overlay windows (one per screen, float above everything, click-through)

    private func buildOverlayWindows() {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame,
                                  styleMask: .borderless,
                                  backing: .buffered,
                                  defer: false)
            window.setFrame(screen.frame, display: true)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .screenSaver          // above normal windows and the menu bar
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            window.ignoresMouseEvents = true     // clicks fall straight through to what's below
            window.isReleasedWhenClosed = false

            let view = SnowView(frame: NSRect(origin: .zero, size: screen.frame.size))
            window.contentView = view
            window.orderFrontRegardless()
            return window
        }
        hiddenWindowIndices.removeAll()
    }

    // MARK: - Menu bar

    private func buildStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            if let image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "SnowComet") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "❄️"
            }
            button.toolTip = "SnowComet"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false

        // Snow amount submenu (radio-style)
        let amountMenu = NSMenu()
        let amounts = [SnowAmount.light, .medium, .heavy]
        for (index, amount) in amounts.enumerated() {
            let item = NSMenuItem(title: amount.label,
                                  action: #selector(setAmount(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = Settings.shared.amount == amount ? .on : .off
            amountMenu.addItem(item)
        }
        let amountItem = NSMenuItem(title: "Snow Amount", action: nil, keyEquivalent: "")
        amountItem.submenu = amountMenu
        menu.addItem(amountItem)

        menu.addItem(toggleItem("Comets", action: #selector(toggleComets), on: Settings.shared.comets))
        menu.addItem(toggleItem("Light Strands", action: #selector(toggleLights), on: Settings.shared.lights))
        menu.addItem(toggleItem("Drifts, Trees & Snowmen", action: #selector(toggleDecor), on: Settings.shared.decor))
        let reset = NSMenuItem(title: "Reset Snowdrifts", action: #selector(resetDrifts), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)
        menu.addItem(.separator())

        let pauseTitle = Settings.shared.paused ? "Resume Snow" : "Pause Snow"
        let pause = NSMenuItem(title: pauseTitle, action: #selector(togglePause), keyEquivalent: "")
        pause.target = self
        menu.addItem(pause)

        if #available(macOS 13.0, *) {
            let loginOn = SMAppService.mainApp.status == .enabled
            menu.addItem(toggleItem("Launch at Login", action: #selector(toggleLogin), on: loginOn))
        }

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit SnowComet", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func toggleItem(_ title: String, action: Selector, on: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    // MARK: - Actions

    @objc private func setAmount(_ sender: NSMenuItem) {
        let amounts = [SnowAmount.light, .medium, .heavy]
        guard sender.tag >= 0, sender.tag < amounts.count else { return }
        Settings.shared.amount = amounts[sender.tag]
        NotificationCenter.default.post(name: .snowSettingsChanged, object: nil)
    }

    @objc private func toggleComets() { Settings.shared.comets = !Settings.shared.comets }
    @objc private func toggleLights() { Settings.shared.lights = !Settings.shared.lights }
    @objc private func toggleDecor()  { Settings.shared.decor  = !Settings.shared.decor }
    @objc private func togglePause()  { Settings.shared.paused = !Settings.shared.paused }

    @objc private func resetDrifts() {
        NotificationCenter.default.post(name: .snowResetDrifts, object: nil)
    }

    @objc private func toggleLogin() {
        if #available(macOS 13.0, *) {
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else {
                    try SMAppService.mainApp.register()
                }
            } catch {
                NSLog("SnowComet: could not toggle Launch at Login — \(error.localizedDescription)")
            }
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
