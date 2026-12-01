import CoreGraphics

/// Interactive, wipeable front snowdrift.
///
/// The silhouette starts from the same deterministic baseline as before, plus a
/// per-column `delta` that brushing pushes downward (wiping snow away) and time
/// eases back toward zero (snow slowly grows back). Wiped mass is pushed into
/// piles just beyond the stroke edges, like shoving snow with your hand.
final class DriftField {

    static let minHeight: Float = 4
    private static let maxDelta: Float = 46       // max pile height above baseline (px)
    private static let columnWidth: CGFloat = 4   // one simulation column every 4 pt

    private var baseline: [Float]
    private var delta: [Float]

    init(width: CGFloat) {
        let n = max(1, Int(width / Self.columnWidth) + 1)
        baseline = (0..<n).map { i in
            Float(frontDriftHeight(x: (CGFloat(i) + 0.5) * Self.columnWidth, width: width))
        }
        delta = [Float](repeating: 0, count: n)
    }

    var columnCount: Int { baseline.count }

    /// Interpolated current snow height (px above bottom edge) at x.
    func heightAt(x: CGFloat) -> CGFloat {
        let pos = min(max(x / Self.columnWidth - 0.5, 0), CGFloat(baseline.count - 1))
        let i = Int(pos)
        let frac = Float(pos - CGFloat(i))
        let j = min(i + 1, baseline.count - 1)
        let h0 = max(DriftField.minHeight, baseline[i] + delta[i])
        let h1 = max(DriftField.minHeight, baseline[j] + delta[j])
        return CGFloat(h0 + (h1 - h0) * frac)
    }

    /// Wipe a stroke of snow along x. `cursorY` is the pointer height in
    /// y-down view coordinates; `viewHeight` is the view height. Snow only
    /// cuts within `radius` of the stroke horizontally, and only where it is
    /// at or below the cursor level (you can't wipe snow from a mile above).
    func brush(x: CGFloat, cursorY: CGFloat, viewHeight: CGFloat, radius: CGFloat = 48) {
        let n = baseline.count
        let span = Int(radius / Self.columnWidth)
        let center = Int(x / Self.columnWidth)
        let lo = max(0, center - span)
        let hi = min(n - 1, center + span)
        guard hi >= lo else { return }

        var removed: Float = 0
        for i in lo...hi {
            let cx = (CGFloat(i) + 0.5) * Self.columnWidth
            let dx = abs(cx - x)
            if dx >= radius { continue }

            // Vertical falloff so hovering high above the drift doesn't wipe it
            let surface = viewHeight - heightAt(x: cx)
            let dy = cursorY - surface
            let verticalFalloff: CGFloat = dy >= 0 ? 1 : max(0, 1 + dy / radius)
            let horizontalFalloff = 1 - CGFloat(dx / radius)

            let strength: Float = 5.4
            let current = max(DriftField.minHeight, baseline[i] + delta[i])
            let cut = min(current - DriftField.minHeight,
                          strength * Float(horizontalFalloff) * Float(verticalFalloff))
            if cut > 0 {
                delta[i] -= cut
                removed += cut
            }
        }

        // Shove the wiped mass into piles just beyond the stroke edges
        if removed > 1 {
            deposit(removed * 0.4, near: x - radius - 12, width: 30)
            deposit(removed * 0.4, near: x + radius + 12, width: 30)
        }
    }

    private func deposit(_ mass: Float, near center: CGFloat, width: CGFloat) {
        let n = baseline.count
        let ci = Int(center / Self.columnWidth)
        let span = max(1, Int(width / Self.columnWidth))
        let lo = max(0, ci - span)
        let hi = min(n - 1, ci + span)
        guard hi >= lo else { return }

        var weights = [Float](repeating: 0, count: hi - lo + 1)
        var total: Float = 0
        for i in lo...hi {
            let cx = (CGFloat(i) + 0.5) * Self.columnWidth
            let fall = max(0, Float(1 - abs(cx - center) / width))
            let w = fall * fall
            weights[i - lo] = w
            total += w
        }
        guard total > 0 else { return }
        for i in lo...hi {
            let add = mass * weights[i - lo] / total
            delta[i] = min(DriftField.maxDelta, delta[i] + add)
        }
    }

    /// Snow slowly grows back toward its natural silhouette.
    func regrow(dt: CGFloat) {
        let rate = Float(dt) * 2.1
        for i in delta.indices {
            if delta[i] > 0 {
                delta[i] = max(0, delta[i] - rate * 1.5)   // pushed piles settle a bit faster
            } else if delta[i] < 0 {
                delta[i] = min(0, delta[i] + rate)
            }
        }
    }

    /// Instantly restore the natural silhouette.
    func reset() {
        for i in delta.indices { delta[i] = 0 }
    }
}
