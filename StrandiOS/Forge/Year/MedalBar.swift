#if os(iOS)
import SwiftUI
import StrandDesign

/// The way to the next medal as a tube of cut glass in the colours of the medal's own frame (`MedalSeries.colours`). Large it fills when
/// it appears, and a light runs through it now and then; small it stands still. Android draws the same (`MedalBar` in Kotlin); change
/// both together.
///
/// Analysis migration required: no.
struct MedalBar: View {
    let share: Double
    let colours: [String]
    var height: CGFloat = 8
    /// Whether it fills on appearing and the light runs.
    var runs = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    /// 0 empty to 1 filled as far as it goes, and where the running light is (0 to 1, then again).
    @State private var filled = 0.0
    @State private var light = 0.0

    var body: some View {
        let still = !runs || motion.poseStill(reduceMotion)
        MedalGlass(colours: colours, height: height, margin: runs ? 12 : 0, now: min(max(share, 0), 1) * (still ? 1 : filled), light: still ? 0 : light)
            // Room for the glow around the tube.
            .frame(height: height + (runs ? 24 : 0)).padding(.horizontal, runs ? -12 : 0).padding(.vertical, runs ? -12 : 0)
            .onChange(of: still, initial: true) { _, still in
                guard !still else { return }
                withAnimation(.easeOut(duration: 1.3).delay(0.35)) { filled = 1 }
                withAnimation(.linear(duration: 4.2).repeatForever(autoreverses: false).delay(1.7)) { light = 1 }
            }
    }
}

/// The glass itself at one moment.
private struct MedalGlass: View, Animatable {
    let colours: [String]
    let height: CGFloat
    let margin: CGFloat
    var now: Double
    var light: Double

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(now, light) }
        set { now = newValue.first; light = newValue.second }
    }

    var body: some View {
        Canvas { context, size in paint(context, size) }
    }

    // theme-ok: every colour below is light and shadow on the medal's glass, not a colour of the page
    private func paint(_ context: GraphicsContext, _ size: CGSize) {
        let h = height, room = CGRect(x: margin, y: margin, width: size.width - 2 * margin, height: h)
        let tube = Path(roundedRect: room, cornerRadius: h / 2)
        context.fill(tube, with: .color(.primary.opacity(0.1)))
        context.stroke(Path(roundedRect: room.insetBy(dx: 0.5, dy: 0.5), cornerRadius: h / 2), with: .color(.primary.opacity(0.12)), lineWidth: 1)
        guard now > 0 else { return }
        let bar = CGRect(x: room.minX, y: room.minY, width: max(h, room.width * now), height: h)
        let glass = Path(roundedRect: bar, cornerRadius: h / 2)
        let tones = colours.map { Color(hex: $0) } // theme-ok: the medal's own glass
        let glassLight = GraphicsContext.Shading.linearGradient(Gradient(colors: tones), startPoint: CGPoint(x: bar.minX, y: 0), endPoint: CGPoint(x: bar.maxX, y: 0))
        if margin > 0 {
            var glow = context
            glow.addFilter(.blur(radius: 8)); glow.opacity = 0.65
            glow.fill(glass, with: glassLight)
        }
        var inner = context
        inner.clip(to: glass)
        inner.fill(glass, with: glassLight)
        // The cuts: every facet takes the light at its own angle.
        let step = h * 1.15
        for i in 0...Int(bar.width / step) + 1 {
            let x = bar.minX + CGFloat(i) * step - step / 2
            let middle: CGFloat = x + step / 2, right: CGFloat = x + step, far: CGFloat = x + step * 1.5
            let up = facet([CGPoint(x: x, y: bar.minY), CGPoint(x: right, y: bar.minY), CGPoint(x: middle, y: bar.maxY)])
            let down = facet([CGPoint(x: middle, y: bar.maxY), CGPoint(x: far, y: bar.maxY), CGPoint(x: right, y: bar.minY)])
            let bright: Double = [0.26, 0.10, 0.18][i % 3], dark: Double = [0.10, 0.22, 0.14][i % 3]
            inner.fill(up, with: .color(Color.white.opacity(bright))) // theme-ok: light and shadow on the glass
            inner.fill(down, with: .color(Color.black.opacity(dark))) // theme-ok: light and shadow on the glass
        }
        let shine = CGRect(x: bar.minX + h * 0.35, y: bar.minY + h * 0.12, width: max(0, bar.width - h * 0.7), height: h * 0.16)
        inner.fill(Path(roundedRect: shine, cornerRadius: h * 0.08), with: .color(.white.opacity(0.45)))
        // A light runs along the glass, then the tube rests for a while.
        let at = light * 4.2 / 1.3
        if at > 0, at < 1 {
            let x: CGFloat = bar.minX - h + (bar.width + 2 * h) * at
            let band = facet([CGPoint(x: x, y: bar.minY), CGPoint(x: x + h * 1.3, y: bar.minY),
                              CGPoint(x: x + h * 0.6, y: bar.maxY), CGPoint(x: x - h * 0.7, y: bar.maxY)])
            let shown: Double = 0.55 * sin(Double.pi * Double(at))
            inner.fill(band, with: .color(Color.white.opacity(shown))) // theme-ok: light and shadow on the glass
        }
        // The tip burns brightest.
        let tip = CGPoint(x: bar.maxX - h * 0.5, y: bar.midY), reach: CGFloat = h * 1.6
        let around = CGRect(x: tip.x - reach, y: tip.y - reach, width: reach * 2, height: reach * 2)
        let burn = Gradient(colors: [Color.white.opacity(0.85), Color.white.opacity(0)]) // theme-ok: light and shadow on the glass
        inner.fill(Path(ellipseIn: around), with: .radialGradient(burn, center: tip, startRadius: 0, endRadius: reach))
    }

    private func facet(_ corners: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(corners)
        path.closeSubpath()
        return path
    }
}
#endif
