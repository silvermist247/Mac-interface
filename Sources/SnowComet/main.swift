import AppKit
import ServiceManagement

extension Notification.Name {
    static let snowSettingsChanged = Notification.Name("snowSettingsChanged")
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private var windows: [NSWindow] = []
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildOverlayWindows()
        buildStatusBar()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.buildOverlayWindows()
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
