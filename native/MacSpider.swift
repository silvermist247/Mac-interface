//
// MacSpider.swift — Phase 3 native starter (SwiftUI + AppKit)
//
// This is a starting point for the native macOS version. Create a new
// Xcode macOS App project and drop this in, or use it as a reference.
//
// Target: macOS 14+ (Sonoma) on Apple Silicon.
//
// What this gives you over the Python prototype:
// - Menu bar presence (click the 🕷️ in the bar to open the panel)
// - Native, always-on-top floating window with real vibrancy
// - Notifications, Shortcuts, global hotkeys
// - No Python runtime — fully native on M4
//

import SwiftUI
import AppKit

// MARK: - App entry

@main
struct MacSpiderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Menu bar icon — primary entry point
        MenuBarExtra("🕷️", systemImage: "ant") {
            SpiderPanelView()
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - App delegate (floating spider window)

final class AppDelegate: NSObject, NSApplicationDelegate {
    var spiderWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        showSpiderWindow()
    }

    private func showSpiderWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 24, y: .zero, width: 180, height: 180),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .floating                    // always on top
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.contentView = NSHostingView(rootView: SpiderCanvasView())
        window.setFrameOrigin(NSPoint(x: 24, y: NSScreen.main!.frame.height - 204))
        window.makeKeyAndOrderFront(nil)
        spiderWindow = window
    }
}

// MARK: - Spider canvas (drawing + animation)

struct SpiderCanvasView: View {
    @State private var t: Double = 0
    @State private var isDragging = false

    private let timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                drawSpider(in: &context, size: size)
            }
        }
        .frame(width: 180, height: 180)
        .background(Color.clear)
        .onAppear { /* animation driven by TimelineView */ }
    }

    private func drawSpider(in context: inout GraphicsContext, size: CGSize) {
        let t = Date().timeIntervalSinceReferenceDate
        let cx = size.width / 2
        let cy = size.height / 2 + 18
        let bob = sin(t * 2) * 3

        // 8 legs with animated wiggle
        for side in [-1.0, 1.0] {
            for i in 0..<4 {
                let phase = t * 3 + Double(i) * 0.7 + (side > 0 ? 0 : .pi)
                let wiggle = sin(phase) * 6
                let hip   = CGPoint(x: cx + side * 18,  y: cy - 18 + CGFloat(i) * 10)
                let knee  = CGPoint(x: cx + side * (48 + wiggle), y: cy - 34 + CGFloat(i) * 14)
                let foot  = CGPoint(x: cx + side * (72 + wiggle * 1.4), y: cy - 6 + CGFloat(i) * 16)

                var path = Path()
                path.move(to: hip)
                path.addLine(to: knee)
                path.addLine(to: foot)
                context.stroke(path,
                               with: .color(Color(red: 0.60, green: 0.65, blue: 0.81)),
                               style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            }
        }

        // Abdomen + head (Tokyo Night palette)
        let abdomen = CGRect(x: cx - 34, y: cy - 6 + bob, width: 68, height: 58)
        context.fill(Path(ellipseIn: abdomen),
                     with: .color(Color(red: 0.23, green: 0.26, blue: 0.38)))
        let head = CGRect(x: cx - 22, y: cy - 30 + bob, width: 44, height: 42)
        context.fill(Path(ellipseIn: head),
                     with: .color(Color(red: 0.25, green: 0.28, blue: 0.41)))

        // Eyes
        for ex in [-9.0, 9.0] {
            let eye = CGRect(x: cx + CGFloat(ex) - 7, y: cy - 19 + bob, width: 14, height: 14)
            context.fill(Path(ellipseIn: eye), with: .color(.white))
            let pupil = CGRect(x: cx + CGFloat(ex) - 3, y: cy - 15.5 + bob, width: 7, height: 7)
            context.fill(Path(ellipseIn: pupil), with: .color(Color(red: 0.1, green: 0.1, blue: 0.15)))
        }

        // Blush
        for bx in [-14.0, 14.0] {
            let blush = CGRect(x: cx + CGFloat(bx) - 4, y: cy - 4 + bob, width: 8, height: 6)
            context.fill(Path(ellipseIn: blush), with: .color(Color(red: 0.97, green: 0.46, blue: 0.56)))
        }
    }
}

// MARK: - Command panel (opens from menu bar or by clicking the spider)

struct SpiderPanelView: View {
    @State private var input = ""
    @State private var log: [String] = ["Spider: hi! Type 'help'."]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("🕷️ Spider").font(.headline)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(log, id: \.self) { line in
                        Text(line).font(.system(.body, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(width: 340, height: 240)

            HStack {
                TextField("Command…", text: $input, onCommit: run)
                    .textFieldStyle(.roundedBorder)
                Button("➤", action: run)
            }
        }
        .padding(12)
        .frame(width: 364)
    }

    private func run() {
        let cmd = input.trimmingCharacters(in: .whitespaces)
        guard !cmd.isEmpty else { return }
        input = ""
        log.append("You: \(cmd)")
        Task.detached {
            let reply = await CommandRunner.run(cmd)
            await MainActor.run { log.append("Spider: \(reply)") }
        }
    }
}

// MARK: - Command runner (native equivalents of the Python helpers)

enum CommandRunner {
    static func run(_ raw: String) async -> String {
        let parts = raw.split(separator: " ", maxSplits: 1).map(String.init)
        let cmd = (parts.first ?? "").lowercased()
        let rest = parts.count > 1 ? parts[1] : ""

        switch cmd {
        case "help":
            return "open <app> · search <q> · time · joke · remember <note> · recall · screenshot · volume up/down · lock"
        case "time":
            return Date().formatted(date: .omitted, time: .shortened)
        case "open":
            shell("/usr/bin/open", ["-a", rest])
            return "Opening \(rest)…"
        case "search":
            let q = rest.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? rest
            shell("/usr/bin/open", ["https://www.google.com/search?q=\(q)"])
            return "Searching for '\(rest)'…"
        case "joke":
            return [
                "Why did the spider go to the gym? To get web-strong!",
                "Eight legs, zero complaints.",
                "I don't do bugs. I AM the bug. 🕷️",
            ].randomElement()!
        case "screenshot":
            let path = NSString(string: "~/Desktop/spider-shot.png").expandingTildeInPath
            shell("/usr/sbin/screencapture", [path])
            return "Screenshot saved to Desktop."
        case "lock":
            shell("/usr/bin/pmset", ["displaysleepnow"])
            return "Locking screen…"
        default:
            return "I don't know that yet. Type 'help'."
        }
    }

    private static func shell(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }
}
