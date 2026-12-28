#if os(iOS)
import StrandAnalytics
import StrandDesign
import SwiftUI

/// The line of the day page: the wearer's pulse from top to bottom, narrow and dark while it was calm, wide and bright
/// where it was high, the colour of sleep in sleep, a thin cold line where nothing was measured or the hour has not come.
/// What it is made of is the theme's (`ThemeTrail`): glowing ember, strands of light, pencil strokes or a plain line.
///
/// Drawn once behind all rows, so it never breaks between them. Decoration beside the rows, which say the same in words.
struct ForgeDayTrailLine: View {
    /// A row's stretch of time and where it stands.
    struct Segment: Equatable {
        let from: Int, to: Int
        let top: CGFloat, bottom: CGFloat
    }

    let points: [DayTrail.Point]
    let segments: [Segment]
    var trail = ThemeTrail.active
    @Environment(\.colorScheme) private var scheme

    /// One place on the line.
    struct Spot: Equatable { let y: CGFloat, level: Double, state: DayTrail.State }

    var body: some View {
        Canvas { context, size in
            let palette = Palette(trail: trail)
            for run in Self.runs(points: points, segments: segments) {
                switch run.first?.state {
                case .silent, .ahead: cold(run, in: context, size: size)
                case .awake, .asleep:
                    switch trail.style {
                    case .ember: ember(run, palette, in: context, size: size)
                    case .thread: thread(run, palette, in: context, size: size)
                    case .strokes: strokes(run, palette, in: context, size: size)
                    case .line: line(run, palette, in: context, size: size)
                    }
                case nil: break
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: From time to place

    /// The line cut where it changes between measured and not, each piece reaching to the next so nothing gapes.
    static func runs(points: [DayTrail.Point], segments: [Segment]) -> [[Spot]] {
        guard let start = points.first?.ts else { return [] }
        func spot(_ ts: Int, _ y: CGFloat) -> Spot {
            let index = min(points.count - 1, max(0, (ts - start) / DayTrail.step))
            return Spot(y: y, level: DayTrail.level(at: ts, in: points) ?? 0, state: points[index].state)
        }
        var spots: [Spot] = []
        for s in segments where s.bottom > s.top {
            guard s.to > s.from else {
                // A row without length (now): what was, all the way through it.
                let before = spot(max(start, s.from - 1), s.top)
                spots += [before, Spot(y: s.bottom, level: before.level, state: before.state)]
                continue
            }
            let perSecond = (s.bottom - s.top) / CGFloat(s.to - s.from)
            spots.append(spot(s.from, s.top))
            // Points closer than three points of height are finer than the eye here and only cost time.
            for point in points where point.ts > s.from && point.ts < s.to {
                let y = s.top + CGFloat(point.ts - s.from) * perSecond
                if y - (spots.last?.y ?? 0) >= 3 { spots.append(spot(point.ts, y)) }
            }
            spots.append(spot(s.to - 1, s.bottom))
        }
        var runs: [[Spot]] = []
        func family(_ s: DayTrail.State) -> Int { s == .ahead ? 2 : s == .silent ? 1 : 0 }
        for spot in spots {
            if let last = runs.last?.last, family(last.state) == family(spot.state) { runs[runs.count - 1].append(spot) } else {
                if let last = runs.last?.last { runs[runs.count - 1].append(Spot(y: spot.y, level: last.level, state: last.state)) }
                runs.append([spot])
            }
        }
        return runs
    }

    /// Full width at a level: a calm pulse is a good third of the theme's width, zone 5 all of it.
    static func width(_ level: Double, _ trail: ThemeTrail) -> CGFloat {
        CGFloat(trail.width * (0.36 + 0.64 * pow(min(1, max(0, level / HeartRateColorScale.topLevel)), 0.75)))
    }

    /// The scale's colours looked up once for a drawing.
    private struct Palette {
        let steps: [Color]
        let asleep: Color
        init(trail: ThemeTrail) {
            steps = (0...25).map { StrandPalette.pulseColor(level: Double($0) / 5) }
            asleep = trail.asleep?.color ?? ForgeColor.rest
        }
        func color(_ spot: Spot) -> Color {
            spot.state == .asleep ? asleep : steps[min(25, max(0, Int((spot.level * 5).rounded())))]
        }
    }

    /// The same irregularity on every drawing: glowing coal has no straight edge, and it never crawls.
    private static func noise(_ index: Int, _ salt: Int = 0) -> Double {
        var x = UInt64(truncatingIfNeeded: index &* 73_856_093 ^ (salt &+ 1) &* 19_349_663)
        x ^= x >> 13; x = x &* 0x5bd1_e995; x ^= x >> 15
        return Double(x % 1_000) / 1_000
    }

    // MARK: The materials

    private func shading(_ run: [Spot], opacity: (Spot) -> Double = { _ in 1 }, _ color: (Spot) -> Color) -> GraphicsContext.Shading {
        guard let first = run.first, let last = run.last, last.y > first.y else { return .color(.clear) }
        let every = max(1, run.count / 48)
        let stops = run.enumerated().filter { $0.offset % every == 0 || $0.offset == run.count - 1 }.map {
            Gradient.Stop(color: color($0.element).opacity(opacity($0.element)), location: ($0.element.y - first.y) / (last.y - first.y))
        }
        return .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 0, y: first.y), endPoint: CGPoint(x: 0, y: last.y))
    }

    /// A closed band around the middle, `half` wide to each side.
    private func band(_ run: [Spot], x: CGFloat, half: (Int, Spot, CGFloat) -> CGFloat) -> Path {
        let left = run.enumerated().map { CGPoint(x: x - half($0.offset, $0.element, -1), y: $0.element.y) }
        let right = run.enumerated().map { CGPoint(x: x + half($0.offset, $0.element, 1), y: $0.element.y) }
        var path = Self.smooth(left)
        path.addLine(to: right[right.count - 1])
        Self.curve(Array(right.reversed()), into: &path)
        path.closeSubpath()
        return path
    }

    private static func smooth(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        curve(points, into: &path)
        return path
    }

    private static func curve(_ points: [CGPoint], into path: inout Path) {
        for (a, b) in zip(points, points.dropFirst()) {
            let middle = (a.y + b.y) / 2
            path.addCurve(to: b, control1: CGPoint(x: a.x, y: middle), control2: CGPoint(x: b.x, y: middle))
        }
    }

    private func ember(_ run: [Spot], _ palette: Palette, in context: GraphicsContext, size: CGSize) {
        guard run.count > 1 else { return }
        let x = size.width / 2, heat: (Spot) -> Double = { $0.state == .asleep ? 0 : min(1, 0.2 + $0.level / 3.5) }
        if trail.glow > 0 {
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 9))
                layer.fill(band(run, x: x) { _, s, _ in Self.width(s.level, trail) * (0.7 + 0.5 * heat(s)) },
                           with: shading(run, opacity: { trail.glow * (scheme == .dark ? 0.75 : 0.5) * heat($0) }, palette.color))
            }
        }
        let edge: (Int, Spot, CGFloat) -> CGFloat = { index, s, side in
            Self.width(s.level, trail) / 2 * (0.86 + 0.28 * Self.noise(index, side > 0 ? 1 : 2))
        }
        context.fill(band(run, x: x, half: edge), with: shading(run, palette.color))
        // The heart of the ember, hotter than its rim.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 1.2))
            layer.fill(band(run, x: x) { index, s, _ in Self.width(s.level, trail) * 0.17 * (0.7 + 0.6 * Self.noise(index, 3)) },
                       with: shading(run, opacity: { heat($0) * (scheme == .dark ? 0.75 : 0.6) }) { _ in .white })
        }
        // Sparks beside the hot stretches.
        for (index, s) in run.enumerated() where s.state == .awake && s.level > 2 && Self.noise(index, 4) < 0.16 + s.level * 0.06 {
            let side: CGFloat = Self.noise(index, 5) < 0.5 ? -1 : 1
            let away = Self.width(s.level, trail) * (0.65 + 0.75 * Self.noise(index, 6)), radius = 0.6 + 1.1 * Self.noise(index, 7)
            context.fill(Path(ellipseIn: CGRect(x: x + side * away - radius, y: s.y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(palette.color(s).opacity(0.85)))
        }
    }

    private func thread(_ run: [Spot], _ palette: Palette, in context: GraphicsContext, size: CGSize) {
        guard run.count > 1 else { return }
        let x = size.width / 2, strands = 7
        let shade = shading(run, palette.color)
        func strand(_ n: Int) -> Path {
            let across = Double(n) / Double(strands - 1) * 2 - 1
            return Self.smooth(run.map { s in
                let open = Double(Self.width(s.level, trail)) / 2
                // Strands cross where the pulse is calm and fan out where it is high.
                return CGPoint(x: x + CGFloat(open * (across * 0.8 + 0.28 * sin(Double(s.y) / 21 + Double(n) * 1.7))), y: s.y)
            })
        }
        if trail.glow > 0 {
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 5))
                layer.opacity = trail.glow * (scheme == .dark ? 0.9 : 0.6)
                for n in stride(from: 1, to: strands, by: 2) { layer.stroke(strand(n), with: shade, lineWidth: 3) }
            }
        }
        for n in 0..<strands {
            context.stroke(strand(n), with: shade, style: StrokeStyle(lineWidth: n == strands / 2 ? 1.6 : 0.8, lineCap: .round))
        }
    }

    private func strokes(_ run: [Spot], _ palette: Palette, in context: GraphicsContext, size: CGSize) {
        guard let first = run.first, let last = run.last else { return }
        let x = size.width / 2
        var place = 0, y = first.y + 2, index = 0
        while y < last.y {
            while place + 1 < run.count, run[place + 1].y <= y { place += 1 }
            let s = run[place], half = Self.width(s.level, trail) / 2 * (0.88 + 0.24 * Self.noise(index, 8))
            var stroke = Path()
            stroke.move(to: CGPoint(x: x - half, y: y))
            stroke.addLine(to: CGPoint(x: x + half, y: y))
            context.stroke(stroke, with: .color(palette.color(s)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            y += 5; index += 1
        }
    }

    private func line(_ run: [Spot], _ palette: Palette, in context: GraphicsContext, size: CGSize) {
        guard run.count > 1 else { return }
        context.fill(band(run, x: size.width / 2) { _, s, _ in Self.width(s.level, trail) / 2 }, with: shading(run, palette.color))
    }

    /// Nothing measured, or still to come.
    private func cold(_ run: [Spot], in context: GraphicsContext, size: CGSize) {
        guard let first = run.first, let last = run.last else { return }
        var path = Path()
        path.move(to: CGPoint(x: size.width / 2, y: first.y))
        path.addLine(to: CGPoint(x: size.width / 2, y: last.y))
        context.stroke(path, with: .color(ForgeColor.tertiary.opacity(first.state == .ahead ? 0.7 : 0.5)),
                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: first.state == .ahead ? [0.5, 6] : []))
    }
}

/// The brightest point of the line: now.
struct ForgeDayNowPoint: View {
    let level: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var breathes = false

    var body: some View {
        let trail = ThemeTrail.active, color = StrandPalette.pulseColor(level: max(level, 2.5))
        ZStack {
            Circle().fill(color).frame(width: 26, height: 26).blur(radius: 8)
                .opacity((breathes ? 0.95 : 0.55) * max(0.35, trail.glow))
            Circle().fill(color).frame(width: 14, height: 14)
            Circle().fill(.white).frame(width: 6, height: 6)
        }
        .onAppear {
            guard !motion.poseStill(reduceMotion) else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathes = true }
        }
        .accessibilityHidden(true)
    }
}
#endif
