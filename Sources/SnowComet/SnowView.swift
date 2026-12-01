import AppKit

/// The transparent, click-through overlay view drawn on every screen.
/// Coordinates are y-down (isFlipped = true) to match web-style drawing.
final class SnowView: NSView {

    override var isFlipped: Bool { true }

    private struct Flake {
        var x: CGFloat
        var y: CGFloat
        var r: CGFloat
        var speed: CGFloat
        var phase: CGFloat
        var amp: CGFloat
        var freq: CGFloat
        var alpha: CGFloat
    }

    private var flakes: [Flake] = []
    private var comets: [Comet] = []
    private var driftField: DriftField
    private var lastMouse: NSPoint?
    private var nextCometIn: CGFloat = 5
    private var gustIn: CGFloat = 4
    private var gustTarget: CGFloat = 0
    private var wind: CGFloat = 0
    private var t: CGFloat = 0
    private var lastTime: CFTimeInterval = 0
    private var timer: Timer?
    private var observer: NSObjectProtocol?
    private var resetObserver: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        driftField = DriftField(width: max(frameRect.width, 1))
        super.init(frame: frameRect)
        buildFlakes()

        observer = NotificationCenter.default.addObserver(
            forName: .snowSettingsChanged,
            object: nil,
            queue: .main) { [weak self] _ in
                self?.buildFlakes()
            }

        resetObserver = NotificationCenter.default.addObserver(
            forName: .snowResetDrifts,
            object: nil,
            queue: .main) { [weak self] _ in
                self?.driftField.reset()
                if let bounds = self?.bounds { self?.setNeedsDisplay(bounds) }
            }

        lastTime = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 30.0,
                          target: self,
                          selector: #selector(tick(_:)),
                          userInfo: nil,
                          repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    required init?(coder: NSCoder) { fatalError("SnowView is created programmatically") }

    deinit {
        timer?.invalidate()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let resetObserver { NotificationCenter.default.removeObserver(resetObserver) }
    }

    /// Global mouse location → view-local y-down coordinates for this screen.
    private func toViewCoordinates(_ p: NSPoint) -> NSPoint? {
        guard let win = self.window else { return nil }
        let frame = win.frame
        let x = p.x - frame.origin.x
        let y = frame.size.height - (p.y - frame.origin.y)   // y-up → y-down
        return NSPoint(x: x, y: y)
    }

    private func fr(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        lo + CGFloat.random(in: 0...1) * (hi - lo)
    }

    private func buildFlakes() {
        let W = max(bounds.width, 1)
        let H = max(bounds.height, 1)
        flakes = (0..<Settings.shared.amount.flakeCount).map { _ in
            Flake(x: fr(0, W),
                  y: fr(-H, H),
                  r: fr(1.4, 4.6),
                  speed: fr(30, 72),
                  phase: fr(0, .pi * 2),
                  amp: fr(6, 24),
                  freq: fr(0.5, 1.5),
                  alpha: fr(0.55, 1.0))
        }
    }

    // MARK: Simulation tick

    @objc private func tick(_ timer: Timer) {
        // Overlay hidden (fullscreen video) → skip all work
        if let win = self.window, !win.isVisible {
            lastTime = CACurrentMediaTime()
            return
        }
        if Settings.shared.paused {
            lastTime = CACurrentMediaTime()
            return
        }

        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - lastTime, 1.0 / 15.0))
        lastTime = now
        t += dt

        // Wind: gentle sway + occasional stronger, slowly-easing gusts
        gustIn -= dt
        if gustIn <= 0 {
            gustTarget = fr(-1, 1) * 1.15
            gustIn = fr(5, 10)
        }
        wind += (gustTarget - wind) * min(1, dt * 0.7)
        let effectiveWind = wind + sin(t * 0.45) * 0.35

        let W = bounds.width
        let H = bounds.height
        let decor = Settings.shared.decor

        // Brush snow when the pointer moves through the drifts
        let mouse = NSEvent.mouseLocation
        if let local = toViewCoordinates(mouse) {
            let moved = lastMouse.map { hypot($0.x - mouse.x, $0.y - mouse.y) > 2.5 } ?? true
            if moved, local.x > -70, local.x < W + 70 {
                driftField.brush(x: local.x, cursorY: local.y, viewHeight: H)
            }
            lastMouse = mouse
        }
        driftField.regrow(dt: dt)

        for i in flakes.indices {
            var f = flakes[i]
            f.y += f.speed * dt
            f.x += sin(t * f.freq + f.phase) * f.amp * dt + effectiveWind * 46 * dt

            // Snow lands on the (possibly wiped) front drift and disappears into it
            let floorY = (decor ? H - driftField.heightAt(x: f.x) : H) - f.r
            if f.y >= floorY {
                f.y = -f.r - fr(0, 90)
                f.x = fr(0, W)
            }
            if f.x < -20  { f.x += W + 40 }
            if f.x > W + 20 { f.x -= W + 40 }
            flakes[i] = f
        }

        // Come-and-go comets
        if Settings.shared.comets {
            nextCometIn -= dt
            if nextCometIn <= 0 {
                let direction: CGFloat = Bool.random() ? 1 : -1
                comets.append(Comet(pos: CGPoint(x: fr(0.15, 0.85) * W, y: fr(-10, H * 0.18)),
                                    velocity: CGVector(dx: direction * fr(240, 340),
                                                       dy: fr(90, 150)),
                                    trail: [],
                                    life: 3.4))
                nextCometIn = fr(6, 13)
            }
        } else {
            comets.removeAll()
        }

        for i in comets.indices {
            comets[i].velocity.dy += 55 * dt
            comets[i].pos.x += comets[i].velocity.dx * dt
            comets[i].pos.y += comets[i].velocity.dy * dt
            comets[i].trail.insert(comets[i].pos, at: 0)
            if comets[i].trail.count > 26 { comets[i].trail.removeLast() }
            comets[i].life -= dt
        }
        comets.removeAll { $0.life <= 0 || $0.pos.y > H + 90 || $0.pos.x < -220 || $0.pos.x > W + 220 }

        setNeedsDisplay(bounds)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let W = bounds.width
        let H = bounds.height

        ctx.clear(bounds)

        drawLightStrands(ctx: ctx, width: W)

        if Settings.shared.comets {
            for comet in comets { drawComet(ctx: ctx, comet: comet) }
        }

        // Snowflakes
        for f in flakes {
            ctx.setFillColor(CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: f.alpha))
            ctx.fillEllipse(in: CGRect(x: f.x - f.r, y: f.y - f.r, width: f.r * 2, height: f.r * 2))
        }

        guard Settings.shared.decor else { return }

        // Drifts (back layer first so the front "covers" landing flakes).
        // Back layer is the fixed far silhouette; the front layer is live & wipeable.
        drawDriftLayer(ctx: ctx, bounds: bounds,
                       topColor: NSColor(red: 0.93, green: 0.96, blue: 1.0, alpha: 0.92),
                       bottomColor: NSColor(red: 0.78, green: 0.84, blue: 0.93, alpha: 0.95),
                       heightFn: { x in backDriftHeight(x: x, width: W) })
        drawDriftLayer(ctx: ctx, bounds: bounds,
                       topColor: NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98),
                       bottomColor: NSColor(red: 0.88, green: 0.91, blue: 0.97, alpha: 0.98),
                       heightFn: { [driftField] x in driftField.heightAt(x: x) })

        // Trees planted along the front drift
        let trees: [(u: CGFloat, ht: CGFloat)] = [(0.16, 96), (0.52, 128), (0.84, 88)]
        for tree in trees {
            let x = tree.u * W
            let baseY = H - driftField.heightAt(x: x) + 8
            drawTree(ctx: ctx, x: x, baseY: baseY, height: tree.ht, time: t)
        }

        // Snowmen
        let snowmen: [(u: CGFloat, s: CGFloat)] = [(0.33, 56), (0.68, 46)]
        for m in snowmen {
            let x = m.u * W
            let baseY = H - driftField.heightAt(x: x) + 8
            drawSnowman(ctx: ctx, x: x, baseY: baseY, size: m.s)
        }
    }

    private func drawLightStrands(ctx: CGContext, width W: CGFloat) {
        guard Settings.shared.lights else { return }

        let palette: [CGColor] = [
            CGColor(red: 1.00, green: 0.84, blue: 0.59, alpha: 1),  // warm white
            CGColor(red: 1.00, green: 0.38, blue: 0.34, alpha: 1),  // red
            CGColor(red: 0.38, green: 1.00, blue: 0.55, alpha: 1),  // green
            CGColor(red: 0.43, green: 0.67, blue: 1.00, alpha: 1),  // blue
            CGColor(red: 1.00, green: 0.87, blue: 0.35, alpha: 1),  // gold
            CGColor(red: 1.00, green: 0.55, blue: 0.82, alpha: 1),  // pink
        ]

        let strands: [(x0: CGFloat, x1: CGFloat, sag: CGFloat)] = [
            (0.00 * W, 1.00 * W, 66),
            (0.10 * W, 0.58 * W, 38),
            (0.42 * W, 0.90 * W, 44),
        ]

        for (si, s) in strands.enumerated() {
            let p0 = CGPoint(x: s.x0, y: -2)
            let p2 = CGPoint(x: s.x1, y: -2)
            let control = CGPoint(x: (s.x0 + s.x1) / 2, y: s.sag * 2)  // quad bezier → curve sags ~sag at midpoint

            // Wire
            let wire = CGMutablePath()
            wire.move(to: p0)
            wire.addQuadCurve(to: p2, control: control)
            ctx.setStrokeColor(CGColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 0.75))
            ctx.setLineWidth(1.6)
            ctx.addPath(wire)
            ctx.strokePath()

            // Bulbs spaced along the curve
            let span = hypot(s.x1 - s.x0, s.sag) + s.sag
            let bulbCount = max(6, Int(span / 62))
            for i in 0..<bulbCount {
                let u = (CGFloat(i) + 0.5) / CGFloat(bulbCount)
                let iu = 1 - u
                let bx = iu * iu * p0.x + 2 * iu * u * control.x + u * u * p2.x
                let by = iu * iu * p0.y + 2 * iu * u * control.y + u * u * p2.y

                let tw = 0.58 + 0.42 * sin(t * 2.3 + CGFloat(i) * 1.8 + CGFloat(si) * 2.6)
                let color = palette[(i + si * 3) % palette.count]

                // Socket drop
                ctx.setStrokeColor(CGColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 0.9))
                ctx.setLineWidth(1.4)
                ctx.move(to: CGPoint(x: bx, y: by))
                ctx.addLine(to: CGPoint(x: bx, y: by + 5))
                ctx.strokePath()

                // Glow halo
                if let glow = color.copy(alpha: 0.28 * tw) {
                    ctx.setFillColor(glow)
                    ctx.fillEllipse(in: CGRect(x: bx - 8, y: by + 2, width: 16, height: 16))
                }
                // Bulb
                if let core = color.copy(alpha: tw) {
                    ctx.setFillColor(core)
                    ctx.fillEllipse(in: CGRect(x: bx - 3.6, y: by + 5.4, width: 7.2, height: 8.6))
                }
            }
        }
    }
}
