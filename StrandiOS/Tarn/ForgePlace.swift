import SwiftUI
import StrandCore
import StrandDesign

// Analysis migration required: no. How a page stands on a theme's place; every value shown is a stored one.

/// What a page tells the place behind it, and how far the page has scrolled over it. Only the place's own views read
/// it, so scrolling redraws them and not the page.
@MainActor @Observable
final class ForgePlaceState {
    /// How dark the place lies under the words, 0 at rest to 1 once they stand over the mountains.
    var dim = 0.0
    /// The moment the sky shows; nil for now. Sleep shows the night it speaks about.
    var date: Date?
    /// The share of the week's planned sessions that are done; nil without a plan.
    var way: Double?
}

@MainActor
enum ForgePlace {
    /// Whether the active theme stands on a place; the wearer's own photo wins.
    static var isActive: Bool { ThemeBackdropKind.active.scene != nil && !BackgroundImageStore.shared.isActive }

    /// How far a tab raises the picture, so its shore lies under the page's first words.
    static func lift(_ tab: ForgeTab) -> CGFloat {
        switch tab {
        case .sleep: return 30
        case .nutrition: return 60
        case .health: return 100
        default: return 0
        }
    }

    /// How dark the place gets under the words.
    static let darkest = 0.74

    /// How dark it lies while the foot of the page's free room stands at `foot` and the shore at `shore`.
    nonisolated static func dim(foot: CGFloat, shore: CGFloat) -> Double {
        let share = Double(min(1, max(0, (shore - 24 - foot) / 130)))
        return (share * 25).rounded() / 25
    }
}

/// The free room a page leaves the place under its first words. Nothing under a theme without one.
struct ForgePlaceRoom: View {
    let state: ForgePlaceState
    let tab: ForgeTab
    let height: CGFloat

    var body: some View {
        if ForgePlace.isActive {
            let shore = TarnScene.shore - ForgePlace.lift(tab)
            Color.clear
                .frame(height: height)
                .onGeometryChange(for: Double.self) { ForgePlace.dim(foot: $0.frame(in: .global).maxY, shore: shore) } action: {
                    state.dim = $0
                }
                .accessibilityHidden(true)
        }
    }
}

/// The place behind one of the five tabs: raised for the page, darker as the words come over it.
struct ForgePlaceView: View {
    let tab: ForgeTab
    let state: ForgePlaceState
    @State private var covered = false

    var body: some View {
        let lift = ForgePlace.lift(tab)
        ZStack(alignment: .top) {
            ThemeBackdrop()
                .environment(\.themeScenePage, ThemeScenePage(date: state.date, quietWater: tab != .today))
                // Under the words it lies too dark for its water to be seen running.
                .environment(\.themeSceneScrolling, state.dim >= 1 || covered)
            if let way = state.way, let scene = ThemeBackdropKind.active.scene {
                TarnWay(place: scene.id, share: way).opacity(1 - state.dim)
            }
        }
        .padding(.bottom, -lift)
        .offset(y: -lift)
        .overlay { ForgeColor.canvas.opacity(state.dim * ForgePlace.darkest) }
        .forgeCovered($covered)
    }
}

/// The way up the mountain: its foot is the first planned session of the week, the summit the last one, and the light
/// stands at the share that is done. The page says the same in words, so this is a picture only.
struct TarnWay: View {
    let place: String
    let share: Double
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.drawsStill) private var drawsStill

    var body: some View {
        GeometryReader { geo in
            let scale = max(1, geo.size.width / TarnScene.width)
            Trail(points: TarnScene.way(place), here: shown)
                .frame(width: TarnScene.width, height: 580)
                .scaleEffect(scale, anchor: .top)
                .frame(width: geo.size.width, alignment: .top)
        }
        .onAppear { move() }
        .onChange(of: share) { _, _ in move() }
    }

    private func move() {
        if reduceMotion || drawsStill { shown = share } else { withAnimation(.smooth(duration: 1.6).delay(0.4)) { shown = share } }
    }

    private struct Trail: View, Animatable {
        let points: [CGPoint]
        var here: Double
        var animatableData: Double { get { here } set { here = newValue } }

        var body: some View {
            Canvas { context, _ in
                let last = points.count - 1
                guard last > 2 else { return }
                let done = min(1, max(0, here)) * Double(last)
                func at(_ f: Double) -> CGPoint {
                    let i = min(last - 1, Int(f)), t = f - Double(i)
                    return CGPoint(x: points[i].x + (points[i + 1].x - points[i].x) * t,
                                   y: points[i].y + (points[i + 1].y - points[i].y) * t)
                }
                func dot(_ p: CGPoint, _ radius: CGFloat, _ color: Color) {
                    context.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: 2 * radius, height: 2 * radius)),
                                 with: .color(color))
                }
                let shade = ForgeColor.canvas.opacity(0.5), light = ForgeColor.text
                // Its shade first, then the trail, thinner with its distance.
                for lit in [false, true] {
                    for i in 0..<last {
                        let from = Double(i), width = 2.6 - 1.2 * from / Double(last)
                        if from < done {
                            var line = Path()
                            line.move(to: points[i])
                            line.addLine(to: at(min(from + 1, done)))
                            context.stroke(line, with: .color(lit ? light : shade),
                                           style: StrokeStyle(lineWidth: lit ? width : width + 1.8, lineCap: .round))
                        } else if i % 2 == 0 {
                            dot(points[i], width / 2 + (lit ? 0 : 0.8), lit ? light.opacity(0.9) : shade)
                        }
                    }
                }
                let p = at(min(done, Double(last) - 0.001))
                dot(p, 5.4, shade)
                dot(p, 4.3, light)
            }
        }
    }
}

/// The night hangs in the lake: awake is the surface, deep sleep the bottom. Dragging along it names the hour and the
/// stage there. The same smoothed runs as the page's lanes and its band.
struct ForgeNightLake: View {
    let night: Night
    @FollowsSettings("clockFormatPreference") private var followed
    @State private var shown = 0.0
    @State private var at: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.drawsStill) private var drawsStill

    private static let order: [SleepStage] = [.awake, .rem, .light, .deep]
    private static let depth: [SleepStage: CGFloat] = [.awake: 34, .rem: 80, .light: 128, .deep: 180]
    private static let height: CGFloat = 190
    /// The room right of the curve for the stages' names and lengths.
    private static let names: CGFloat = 66

    private func minutes(_ stage: SleepStage) -> Double {
        switch stage {
        case .awake: return night.stages.awake
        case .rem: return night.stages.rem
        case .light: return night.stages.light
        case .deep: return night.stages.deep
        }
    }

    private func words(_ stage: SleepStage) -> String {
        ForgeNightNeed.durationWords(Int(minutes(stage).rounded()))
    }

    var body: some View {
        let runs = ForgeStageLanes.smoothed(night)
        let origin = Night.chartOrigin
        let span = max(1, (runs.map(\.end).max() ?? 1) - origin)
        if !runs.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    let width = max(1, geo.size.width - Self.names)
                    ZStack(alignment: .topLeading) {
                        ForEach(Self.order, id: \.self) { stage in level(stage, width: width) }
                        curve(runs, origin: origin, span: span, width: width)
                        if let at { mark(at, runs: runs, origin: origin, span: span, width: width) }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 8)
                        .onChanged { drag in
                            guard at != nil || abs(drag.translation.width) > abs(drag.translation.height) else { return }
                            at = Double(min(1, max(0, drag.location.x / width)))
                        }
                        .onEnded { _ in at = nil })
                }
                .frame(height: Self.height)
                HStack {
                    Text(night.onsetText)
                    Spacer(minLength: 8)
                    Text(night.wakeText)
                }
                .font(ForgeFont.caption.monospacedDigit()).foregroundStyle(ForgeColor.secondary)
                .padding(.trailing, Self.names)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .onAppear {
                if reduceMotion || drawsStill { shown = 1 } else { withAnimation(.smooth(duration: 1.5).delay(0.3)) { shown = 1 } }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(night.onsetText) to \(night.wakeText)"))
            .accessibilityValue(Text(verbatim: Self.order.map { "\($0.label) \(words($0))" }.joined(separator: ", ")))
        }
    }

    private func level(_ stage: SleepStage, width: CGFloat) -> some View {
        let y = Self.depth[stage] ?? 0
        return ZStack(alignment: .topLeading) {
            Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: width, y: y)) }
                .stroke(ForgeColor.text.opacity(0.16), style: StrokeStyle(lineWidth: 0.75, dash: [2, 4]))
            VStack(alignment: .leading, spacing: 0) {
                Text(stage.label).foregroundStyle(ForgeColor.text)
                Text(words(stage)).foregroundStyle(ForgeColor.secondary)
            }
            .font(ForgeFont.axis).lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: Self.names - 8, alignment: .leading)
            .offset(x: width + 8, y: y - 16)
        }
    }

    private func curve(_ runs: [SleepInterval], origin: TimeInterval, span: TimeInterval, width: CGFloat) -> some View {
        let steps = runs.map { (run: SleepInterval) -> Dive.Step in
            let from = CGFloat((run.start - origin) / span) * width, to = CGFloat((run.end - origin) / span) * width
            return Dive.Step(from: from, to: to, y: Self.depth[run.stage] ?? 0)
        }
        let hue = LinearGradient(stops: Self.order.map {
            .init(color: StrandPalette.sleepStageColor($0), location: (Self.depth[$0] ?? 0) / Self.height)
        }, startPoint: .top, endPoint: .bottom)
        return ZStack {
            Dive(steps: steps, shown: shown, closed: true).fill(hue.opacity(0.42))
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: .black, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            Dive(steps: steps, shown: shown).stroke(hue, style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
        }
        .frame(width: width, height: Self.height)
    }

    private func mark(_ at: Double, runs: [SleepInterval], origin: TimeInterval, span: TimeInterval, width: CGFloat) -> some View {
        let time = origin + at * span
        let stage = runs.last { $0.start <= time }?.stage ?? .awake
        let x = CGFloat(at) * width
        return ZStack(alignment: .topLeading) {
            Path { p in p.move(to: CGPoint(x: x, y: 18)); p.addLine(to: CGPoint(x: x, y: Self.height)) }
                .stroke(ForgeColor.text.opacity(0.7), lineWidth: 1)
            Circle().fill(ForgeColor.text).frame(width: 9, height: 9).position(x: x, y: Self.depth[stage] ?? 0)
            Text(verbatim: [ForgeStageLanes.clock.string(from: night.onsetDate.addingTimeInterval(at * span)), stage.label].joined(separator: "  "))
                .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).fixedSize()
                .position(x: min(max(x, 56), max(56, width - 20)), y: 6)
        }
    }

    /// The way down and up through the night: level while a stage lasts, a short slope where it changes.
    private struct Dive: Shape {
        struct Step { let from, to, y: CGFloat }
        let steps: [Step]
        var shown: Double
        var closed = false
        var animatableData: Double { get { shown } set { shown = newValue } }

        func path(in rect: CGRect) -> Path {
            var p = Path()
            guard let first = steps.first, let last = steps.last else { return p }
            let top: CGFloat = 20
            func y(_ v: CGFloat) -> CGFloat { top + (v - top) * CGFloat(shown) }
            p.move(to: CGPoint(x: first.from, y: y(first.y)))
            for (a, b) in zip(steps, steps.dropFirst()) {
                let k = min(1.8, (a.to - a.from) / 2, (b.to - b.from) / 2), x = b.from
                p.addLine(to: CGPoint(x: x - k, y: y(a.y)))
                p.addCurve(to: CGPoint(x: x + k, y: y(b.y)), control1: CGPoint(x: x + k * 0.2, y: y(a.y)),
                           control2: CGPoint(x: x - k * 0.2, y: y(b.y)))
            }
            p.addLine(to: CGPoint(x: last.to, y: y(last.y)))
            if closed {
                p.addLine(to: CGPoint(x: last.to, y: top))
                p.addLine(to: CGPoint(x: first.from, y: top))
                p.closeSubpath()
            }
            return p
        }
    }
}
