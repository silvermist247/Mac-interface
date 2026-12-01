import AppKit

// MARK: - Drift shape (deterministic so every screen/frame agrees)

/// Height of the front snowdrift at horizontal position `x` (view coordinates, y = 0 at top).
func frontDriftHeight(x: CGFloat, width: CGFloat) -> CGFloat {
    let u = x / max(width, 1)
    return 46
        + 26 * sin(u * 6.1 + 1.3)
        + 12 * sin(u * 13.7 + 4.1)
        +  6 * sin(u * 27.3 + 0.7)
}

/// Height of the back (bluer, taller) drift layer.
func backDriftHeight(x: CGFloat, width: CGFloat) -> CGFloat {
    let u = x / max(width, 1)
    return 70
        + 30 * sin(u * 5.2 + 2.1)
        + 14 * sin(u * 11.3 + 0.4)
        +  8 * sin(u * 23.7 + 5.0)
}

// MARK: - Drift rendering

func drawDriftLayer(ctx: CGContext, bounds: NSRect, topColor: NSColor, bottomColor: NSColor, heightFn: (CGFloat, CGFloat) -> CGFloat) {
    let W = bounds.width, H = bounds.height
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: H))
    path.addLine(to: CGPoint(x: 0, y: H - heightFn(0, W)))
    var x: CGFloat = 0
    while x <= W {
        path.addLine(to: CGPoint(x: x, y: H - heightFn(x, W)))
        x += 5
    }
    path.addLine(to: CGPoint(x: W, y: H))
    path.closeSubpath()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colors = [topColor.cgColor, bottomColor.cgColor] as CFArray
    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: colors,
                                 locations: [0, 1]) {
        ctx.drawLinearGradient(gradient,
                               start: CGPoint(x: 0, y: H - 130),
                               end: CGPoint(x: 0, y: H),
                               options: [])
    }
    ctx.restoreGState()
}

// MARK: - Trees

private func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> CGPath {
    let path = CGMutablePath()
    for i in 0..<10 {
        let angle = -CGFloat.pi / 2 + CGFloat(i) * (.pi / 5)
        let r = (i % 2 == 0) ? outer : inner
        let p = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

private let starPalette: [CGColor] = [
    CGColor(red: 1.00, green: 0.84, blue: 0.40, alpha: 1),
    CGColor(red: 1.00, green: 0.38, blue: 0.34, alpha: 1),
    CGColor(red: 0.38, green: 1.00, blue: 0.55, alpha: 1),
    CGColor(red: 0.43, green: 0.67, blue: 1.00, alpha: 1),
]

private let treeLightOffsets: [(dx: CGFloat, dy: CGFloat)] = [
    (-0.18, 0.10), (0.16, 0.16), (-0.28, 0.24), (0.27, 0.30), (-0.10, 0.34),
    (0.08, 0.42), (-0.22, 0.46), (0.20, 0.52), (0.00, 0.60)
]

func drawTree(ctx: CGContext, x: CGFloat, baseY: CGFloat, height ht: CGFloat, time t: CGFloat) {
    let trunkH = ht * 0.10
    let trunkW = ht * 0.09

    // Trunk
    ctx.setFillColor(CGColor(red: 0.34, green: 0.22, blue: 0.13, alpha: 1))
    ctx.fill(CGRect(x: x - trunkW / 2, y: baseY - trunkH, width: trunkW, height: trunkH))

    // Three tiers of foliage (bottom -> top)
    let greenDark  = CGColor(red: 0.05, green: 0.24, blue: 0.17, alpha: 1)
    let greenLight = CGColor(red: 0.10, green: 0.36, blue: 0.25, alpha: 1)
    for i in 0..<3 {
        drawTreeTier(ctx: ctx, x: x, tierIndex: i, height: ht, baseY: baseY, trunkH: trunkH,
                     dark: greenDark, light: greenLight)
    }

    // Blinking fairy lights
    for (i, off) in treeLightOffsets.enumerated() {
        let lx = x + off.dx * ht
        let ly = baseY - off.dy * ht
        let tw = 0.55 + 0.45 * sin(t * 2.6 + CGFloat(i) * 1.9)
        ctx.setFillColor(starPalette[i % starPalette.count].copy(alpha: tw)!)
        ctx.fillEllipse(in: CGRect(x: lx - 2.1, y: ly - 2.1, width: 4.2, height: 4.2))
    }

    // Glowing star on top
    let apex = CGPoint(x: x, y: baseY - ht - 2)
    let pulse = 0.75 + 0.25 * sin(t * 3.1)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 14,
                  color: CGColor(red: 1, green: 0.85, blue: 0.35, alpha: 0.9 * pulse))
    ctx.addPath(starPath(center: apex, outer: 9, inner: 3.8))
    ctx.setFillColor(CGColor(red: 1, green: 0.87, blue: 0.38, alpha: pulse))
    ctx.fillPath()
    ctx.restoreGState()
}

private func drawTreeTier(ctx: CGContext, x: CGFloat, tierIndex i: Int, height ht: CGFloat, baseY: CGFloat, trunkH: CGFloat, dark: CGColor, light: CGColor) {
    let halfWidth = ht * (i == 0 ? 0.42 : i == 1 ? 0.32 : 0.21)
    let base = baseY - trunkH * 0.6 - CGFloat(i) * ht * 0.235
    let apex = base - ht * 0.36

    let path = CGMutablePath()
    path.move(to: CGPoint(x: x - halfWidth, y: base))
    path.addLine(to: CGPoint(x: x + halfWidth, y: base))
    path.addLine(to: CGPoint(x: x, y: apex))
    path.closeSubpath()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.setFillColor(i % 2 == 0 ? dark : light)
    ctx.fillPath()

    // Snow dusting along the slanted branches
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75))
    ctx.setLineWidth(3.2)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()
}

// MARK: - Snowmen

func drawSnowman(ctx: CGContext, x: CGFloat, baseY: CGFloat, size s: CGFloat) {
    // Soft shadow on the drift
    ctx.setFillColor(CGColor(red: 0.15, green: 0.20, blue: 0.32, alpha: 0.22))
    ctx.fillEllipse(in: CGRect(x: x - s * 0.42, y: baseY - 6, width: s * 0.84, height: 10))

    let bottomR = s * 0.34
    let midR    = s * 0.25
    let headR   = s * 0.185

    let bottomC = CGPoint(x: x, y: baseY - bottomR)
    let midC    = CGPoint(x: x, y: baseY - bottomR * 1.8 - midR * 0.9)
    let headC   = CGPoint(x: x, y: midC.y - midR - headR * 0.9)

    let bodyTop = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
    let bodyBot = CGColor(red: 0.82, green: 0.88, blue: 0.97, alpha: 1)

    func shadedCircle(_ c: CGPoint, _ r: CGFloat) {
        let colors = [bodyTop, bodyBot] as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.clip()
            ctx.drawRadialGradient(g,
                                   startCenter: CGPoint(x: c.x - r * 0.4, y: c.y - r * 0.4),
                                   startRadius: r * 0.1,
                                   endCenter: c,
                                   endRadius: r * 1.35,
                                   options: [])
            ctx.restoreGState()
        }
    }

    shadedCircle(bottomC, bottomR)
    shadedCircle(midC, midR)
    shadedCircle(headC, headR)

    // Stick arms
    ctx.setStrokeColor(CGColor(red: 0.36, green: 0.24, blue: 0.13, alpha: 1))
    ctx.setLineWidth(2.4)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: midC.x - midR * 0.8, y: midC.y))
    ctx.addLine(to: CGPoint(x: midC.x - midR * 1.55, y: midC.y - midR * 0.75))
    ctx.move(to: CGPoint(x: midC.x + midR * 0.8, y: midC.y))
    ctx.addLine(to: CGPoint(x: midC.x + midR * 1.55, y: midC.y - midR * 0.75))
    ctx.strokePath()

    // Eyes
    ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.12, alpha: 1))
    let eyeY = headC.y - headR * 0.18
    ctx.fillEllipse(in: CGRect(x: headC.x - headR * 0.42 - 1.5, y: eyeY - 1.5, width: 3, height: 3))
    ctx.fillEllipse(in: CGRect(x: headC.x + headR * 0.42 - 1.5, y: eyeY - 1.5, width: 3, height: 3))

    // Carrot nose
    let nose = CGMutablePath()
    nose.move(to: CGPoint(x: headC.x, y: headC.y + headR * 0.02))
    nose.addLine(to: CGPoint(x: headC.x + headR * 0.62, y: headC.y + headR * 0.20))
    nose.addLine(to: CGPoint(x: headC.x, y: headC.y + headR * 0.34))
    nose.closeSubpath()
    ctx.addPath(nose)
    ctx.setFillColor(CGColor(red: 0.98, green: 0.48, blue: 0.13, alpha: 1))
    ctx.fillPath()

    // Smile (dots)
    ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.12, alpha: 1))
    for k in -2...2 {
        let a = CGFloat(k) * 0.36
        let px = headC.x + sin(a) * headR * 0.55
        let py = headC.y + headR * 0.42 + (1 - cos(a)) * headR * 0.16
        ctx.fillEllipse(in: CGRect(x: px - 1.1, y: py - 1.1, width: 2.2, height: 2.2))
    }

    // Buttons
    for k in 0..<2 {
        let by = midC.y + CGFloat(k) * midR * 0.55 - midR * 0.3
        ctx.fillEllipse(in: CGRect(x: midC.x - 2, y: by - 2, width: 4, height: 4))
    }

    // Scarf (band + tail)
    ctx.setFillColor(CGColor(red: 0.82, green: 0.16, blue: 0.24, alpha: 1))
    let bandRect = CGRect(x: headC.x - headR * 0.95, y: headC.y + headR * 0.72, width: headR * 1.9, height: headR * 0.42)
    ctx.fill(bandRect)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: headC.x + headR * 0.45, y: headC.y + headR * 1.1))
    tail.addLine(to: CGPoint(x: headC.x + headR * 0.95, y: headC.y + headR * 1.1))
    tail.addLine(to: CGPoint(x: headC.x + headR * 0.80, y: headC.y + headR * 2.05))
    tail.closeSubpath()
    ctx.addPath(tail)
    ctx.fillPath()

    // Top hat
    let hatW = headR * 1.5
    let brimH = headR * 0.16
    let crownH = headR * 0.72
    let hatY = headC.y - headR * 0.78
    ctx.setFillColor(CGColor(red: 0.07, green: 0.07, blue: 0.10, alpha: 1))
    ctx.fill(CGRect(x: headC.x - hatW / 2, y: hatY, width: hatW, height: brimH))
    ctx.fill(CGRect(x: headC.x - hatW * 0.32, y: hatY - crownH, width: hatW * 0.64, height: crownH))
    // Hat band
    ctx.setFillColor(CGColor(red: 0.82, green: 0.16, blue: 0.24, alpha: 1))
    ctx.fill(CGRect(x: headC.x - hatW * 0.32, y: hatY - brimH * 0.1, width: hatW * 0.64, height: brimH * 0.9))
}

// MARK: - Comets

struct Comet {
    var pos: CGPoint
    var velocity: CGVector
    var trail: [CGPoint]
    var life: CGFloat
}

func drawComet(ctx: CGContext, comet: Comet) {
    // Trail — fading beads from oldest to newest
    for (i, p) in comet.trail.enumerated() {
        let frac = 1 - CGFloat(i) / CGFloat(max(comet.trail.count, 1))
        let radius = 1.5 + 6.5 * frac
        ctx.setFillColor(CGColor(red: 0.62 + 0.38 * frac,
                                 green: 0.78 + 0.22 * frac,
                                 blue: 1.00,
                                 alpha: 0.10 + 0.55 * frac * frac))
        ctx.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }

    // Head glow
    let colors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.95),
        CGColor(red: 0.72, green: 0.88, blue: 1, alpha: 0.45),
        CGColor(red: 0.45, green: 0.70, blue: 1, alpha: 0),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: colors,
                                 locations: [0, 0.42, 1]) {
        ctx.drawRadialGradient(gradient,
                               startCenter: comet.pos,
                               startRadius: 0,
                               endCenter: comet.pos,
                               endRadius: 24,
                               options: .drawsAfterEndLocation)
    }
}
