#if os(iOS)
import SwiftUI
import StrandDesign

// MARK: - The Lumen widget set
//
// Today's tiles and cards of the Lumen theme's own set, copied one to one from the app the theme is modelled on and
// bound to this app's data (ATTRIBUTION.md, "NOOP Forge: work adopted from other people"). The set is offered while
// the chosen theme declares it (`Theme.widgetSet`); under any other theme placed pieces stay stored and are not drawn.

/// The set as a theme names it.
enum LumenSet {
    static let id = "lumen"

    /// Whether the chosen theme offers the set. The tab shell rebuilds the page on a theme change, so a body that
    /// reads this follows the theme.
    static var isOffered: Bool { ThemeStore.current.theme.widgetSet == id }
}

extension ForgeTodayWidget.Kind {
    /// Whether every released build decodes this kind, as of v13.1.1. The shared layout list
    /// (`ForgeTodayWidgetStore.key`) holds only these, since an older build reads it as one array and would lose the
    /// whole layout over one kind it does not know. The list is frozen: a new kind is never added to it.
    var olderBuildsDecode: Bool {
        switch self {
        case .measure, .trainingLoad, .goals, .energy, .water, .liveHeart, .momentum, .lastNight, .weekPlan,
             .coachNote, .ageless, .lastWorkout, .cycle, .tonight, .breathe, .nextSession, .changes, .whatWorks,
             .strap, .dietGoal, .nutrition, .dayHeart:
            return true
        case .sleepWeek, .lumen:
            return false
        }
    }
}

/// One piece of the set, stored as the widget's `key`.
enum LumenPiece: String, CaseIterable, Identifiable {
    // The half-width tiles.
    case heart = "tile.heart", effort = "tile.effort", steps = "tile.steps", calories = "tile.calories"
    case stress = "tile.stress", bedtime = "tile.bedtime", debt = "tile.debt", workout = "tile.workout"
    case weight = "tile.weight", cycle = "tile.cycle", breathe = "tile.breathe", charge = "tile.charge"
    case sleep = "tile.sleep", food = "tile.food", rhythm = "tile.rhythm"
    // The cards across the row.
    case day = "card.day", energy = "card.energy", session = "card.session", lastNight = "card.lastNight"
    case coach = "card.coach", heartRow = "row.heart", vitalsRow = "row.vitals", stressRow = "row.stress"
    case restRow = "row.rest", bigHeart = "card.bigHeart", stressCard = "card.stress", orb = "card.orb"

    var id: String { rawValue }

    var isTile: Bool { rawValue.hasPrefix("tile.") }

    /// Whether a stored key names a piece this build draws, and the piece is for this wearer: the cycle tile only
    /// for those the cycle is for while tracking is on, as the cycle card.
    static func shows(_ key: String?, cycle: Bool) -> Bool {
        guard let piece = key.flatMap(LumenPiece.init(rawValue:)) else { return false }
        return piece != .cycle || cycle
    }

    /// The tiles, in the gallery's order.
    static var tiles: [LumenPiece] { allCases.filter(\.isTile) }
    static var cards: [LumenPiece] { allCases.filter { !$0.isTile } }

    /// The tile's symbol and gradient.
    var symbol: String {
        switch self {
        case .heart: return "heart.fill"
        case .effort: return "bolt.fill"
        case .steps: return "figure.walk"
        case .calories: return "flame.fill"
        case .stress: return "waveform.path"
        case .bedtime: return "moon.fill"
        case .debt: return "hourglass"
        case .workout: return "dumbbell.fill"
        case .weight: return "scalemass.fill"
        case .cycle: return "circle.circle.fill"
        case .breathe: return "wind"
        case .charge: return "bolt.heart.fill"
        case .sleep: return "moon.zzz.fill"
        case .food: return "fork.knife"
        case .rhythm: return "sun.and.horizon.fill"
        case .day: return "waveform.path.ecg"
        case .energy: return "flame"
        case .session: return "figure.run"
        case .lastNight: return "moon"
        case .coach: return "bubble.left"
        case .heartRow, .bigHeart: return "heart"
        case .vitalsRow: return "lungs"
        case .stressRow, .stressCard: return "gauge.with.dots.needle.50percent"
        case .restRow: return "bed.double"
        case .orb: return "circle.hexagongrid"
        }
    }

    var tint: LumenPalette.Tint {
        switch self {
        case .heart, .heartRow, .bigHeart, .day: return LumenPalette.heart
        case .effort, .session: return LumenPalette.effort
        case .steps: return LumenPalette.steps
        case .calories, .energy: return LumenPalette.calories
        case .stress, .stressRow, .stressCard: return LumenPalette.stress
        case .bedtime, .restRow, .lastNight: return LumenPalette.bedtime
        case .debt: return LumenPalette.debt
        case .workout: return LumenPalette.workout
        case .weight: return LumenPalette.weight
        case .cycle: return LumenPalette.cycle
        case .breathe, .orb, .coach, .vitalsRow: return LumenPalette.breathe
        case .charge: return LumenPalette.charge
        case .sleep: return LumenPalette.sleep
        case .food: return LumenPalette.food
        case .rhythm: return LumenPalette.rhythm
        }
    }

    /// The name in the add sheet.
    var galleryTitle: String {
        switch self {
        case .heart: return String(localized: "Heart rate now")
        case .effort: return String(localized: "Effort today")
        case .steps: return String(localized: "Steps")
        case .calories: return String(localized: "Calories")
        case .stress: return String(localized: "Stress now")
        case .bedtime: return String(localized: "Bedtime")
        case .debt: return String(localized: "Sleep debt")
        case .workout: return String(localized: "Next workout")
        case .weight: return String(localized: "Body weight")
        case .cycle: return String(localized: "Cycle")
        case .breathe: return String(localized: "Breathe")
        case .charge: return DomainTheme.charge.productName
        case .sleep: return String(localized: "Sleep")
        case .food: return String(localized: "Food")
        case .rhythm: return String(localized: "Daily rhythm")
        case .day: return String(localized: "The day so far")
        case .energy: return String(localized: "What today has cost")
        case .session: return String(localized: "Today's session")
        case .lastNight: return String(localized: "Last night")
        case .coach: return String(localized: "Ask the coach")
        case .heartRow: return String(localized: "Heart")
        case .vitalsRow: return String(localized: "Vitals")
        case .stressRow: return String(localized: "Stress")
        case .restRow: return DomainTheme.rest.productName
        case .bigHeart: return String(localized: "Heart rate")
        case .stressCard: return String(localized: "Stress today")
        case .orb: return String(localized: "Breathing orb")
        }
    }

    /// What the add sheet says it shows.
    var gallerySubtitle: String {
        switch self {
        case .heart: return String(localized: "Small · your pulse, live while the strap is on")
        case .effort: return String(localized: "Small · today's Effort against your target")
        case .steps: return String(localized: "Small · today's steps against your usual")
        case .calories: return String(localized: "Small · what the day has burned so far")
        case .stress: return String(localized: "Small · where the last scored stretch sat")
        case .bedtime: return String(localized: "Small · when to be asleep for tonight's need")
        case .debt: return String(localized: "Small · what you owe your sleep right now")
        case .workout: return String(localized: "Small · today's planned routine, or a rest day")
        case .weight: return String(localized: "Small · your latest weight and its month")
        case .cycle: return String(localized: "Small · your phase and cycle day")
        case .breathe: return String(localized: "Small · one tap to a breathing session")
        case .charge: return String(localized: "Small · this morning's Charge")
        case .sleep: return String(localized: "Small · last night against your Rest")
        case .food: return String(localized: "Small · calories left of today's goal")
        case .rhythm: return String(localized: "Small · the shape of your days")
        case .day: return String(localized: "Wide · your pulse since last night, with sleep and sessions")
        case .energy: return String(localized: "Wide · what the day has burned and its parts")
        case .session: return String(localized: "Wide · today's workout or plan")
        case .lastNight: return String(localized: "Wide · one line on last night against your need")
        case .coach: return String(localized: "Wide · one tap into the conversation")
        case .heartRow: return String(localized: "Wide · a row to your heart rate")
        case .vitalsRow: return String(localized: "Wide · a row to your vitals and how many to watch")
        case .stressRow: return String(localized: "Wide · a row to your stress")
        case .restRow: return String(localized: "Wide · a row to last night, tonight and sleep debt")
        case .bigHeart: return String(localized: "Wide · your pulse, large, with the last half hour")
        case .stressCard: return String(localized: "Wide · stress now and the day in bars")
        case .orb: return String(localized: "Wide · a breathing orb, one tap to breathe")
        }
    }
}

/// One placed piece, drawn by its own view.
struct LumenPieceView: View {
    let key: String?

    var body: some View {
        switch key.flatMap(LumenPiece.init(rawValue:)) {
        case .some(let piece) where piece.isTile: LumenTileView(piece: piece)
        case .day: LumenDayCard()
        case .energy: LumenEnergyCard()
        case .session: LumenSessionCard()
        case .lastNight: LumenLastNightLine()
        case .coach: LumenCoachCard()
        case .bigHeart: LumenBigHeartCard()
        case .stressCard: LumenStressCard()
        case .orb: LumenOrbCard()
        case .some(let piece): LumenRowWidget(piece: piece)
        case .none: EmptyView()
        }
    }
}

// MARK: - Measures and type

/// The set's corners and sizes, as the original draws them.
enum LumenMetrics {
    static let rowRadius: CGFloat = 20
    static let panelRadius: CGFloat = 22
    static let ribbonRadius: CGFloat = 24
    static let chipRadius: CGFloat = 10
    static let barRadius: CGFloat = 3
    static let swatchRadius: CGFloat = 2
    static let calloutRadius: CGFloat = 8
    static let cardPadding: CGFloat = 16
    /// The set's type steps: eyebrow, caption, footnote, subhead, body, title 3 and title 2.
    static let eyebrow: CGFloat = 12
    static let caption: CGFloat = 14
    static let footnote: CGFloat = 15
    static let subhead: CGFloat = 17
    static let title3: CGFloat = 24
    static let title2: CGFloat = 30
}

/// The set's two faces through the theme engine: running text in the theme's body role (Instrument Sans in Lumen,
/// a regular weight drawn medium as the original does) and figures in the figure role (Outfit). Both scale with
/// Dynamic Type relative to the text style nearest their size, as the original does.
enum LumenType {
    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        font(.body, size, weight == .regular ? .medium : weight)
    }

    static func outfit(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { font(.figure, size, weight) }

    private static func font(_ role: ThemeFonts.Role, _ size: CGFloat, _ weight: Font.Weight) -> Font {
        guard let style = style(for: size) else { return ThemeFonts.font(role, size: size, weight: weight) }
        return ThemeFonts.font(role, style: style, scale: size / base(style), defaultWeight: weight,
                               themedWeight: named(weight))
    }

    private static func style(for size: CGFloat) -> Font.TextStyle? {
        switch size {
        case ..<11.5: return .caption2
        case ..<12.5: return .caption
        case ..<14.5: return .footnote
        case ..<16: return .subheadline
        case ..<17: return .callout
        case ..<19: return .body
        case ..<21.5: return .title3
        case ..<26: return .title2
        case ..<34: return .title
        default: return nil
        }
    }

    private static func base(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .caption2: return 11
        case .caption: return 12
        case .footnote: return 13
        case .subheadline: return 15
        case .callout: return 16
        case .title3: return 20
        case .title2: return 22
        case .title: return 28
        case .largeTitle: return 34
        default: return 17
        }
    }

    private static func named(_ weight: Font.Weight) -> ThemeFontWeight? {
        ThemeFontWeight.allCases.first { $0.fontWeight == weight }
    }
}

// MARK: - Today's rings, handed to the set

/// The rings' own figures as Today drew them, so a tile shows exactly what the ring above it shows: the same read,
/// the same gates and the same clock (`ForgeTodayView.load`).
struct LumenTodayRings: Equatable {
    var ready = false
    /// Charge as the ring prints it, carried or today's own.
    var charge: Double?
    /// Today's own Charge only; nil when carried, calibrating or missing (sets no Effort target).
    var ownCharge: Double?
    var rest: Double?
    /// Effort on the stored 0 to 100 axis, live where Today refined it.
    var effortStored: Double?
}

private struct LumenTodayRingsKey: EnvironmentKey {
    static let defaultValue = LumenTodayRings()
}

extension EnvironmentValues {
    var lumenTodayRings: LumenTodayRings {
        get { self[LumenTodayRingsKey.self] }
        set { self[LumenTodayRingsKey.self] = newValue }
    }
}

// MARK: - Shared pieces

/// A capsule icon with a vertical gradient, a gloss and a soft coloured shadow. The shadow belongs to the plain capsule,
/// not to the finished icon: a page holds many of these, and a beating glyph inside a shadowed group redraws the shadow
/// on every frame.
struct LumenGlossTile: View {
    let symbol: String
    let tint: LumenPalette.Tint
    var side: CGFloat = 36
    var beat: Int? = nil
    var dimmed = false

    var body: some View {
        // A dimmed icon is grey: the filter is attached only then, as it draws the whole icon a second time.
        if dimmed { icon.saturation(0).opacity(0.5) } else { icon }
    }

    private var icon: some View {
        Capsule()
            .fill(LinearGradient(colors: [tint.top, tint.bottom], startPoint: .top, endPoint: .bottom))
            .shadow(color: tint.bottom.opacity(dimmed ? 0 : 0.45), radius: 7, y: 3)
            .overlay {
                Capsule().fill(LinearGradient(colors: [LumenPalette.white.opacity(0.28), LumenPalette.white.opacity(0)],
                                              startPoint: .top, endPoint: .center))
                    .padding(1.5)
                Capsule().strokeBorder(LumenPalette.white.opacity(0.3), lineWidth: 0.75)
            }
            .overlay {
                LumenBeat(bpm: dimmed ? nil : beat) {
                    Image(systemName: symbol).font(.system(size: side * 0.44, weight: .semibold))
                        .foregroundStyle(LumenPalette.white)
                        .shadow(color: LumenPalette.black.opacity(0.22), radius: 1, y: 1)
                }
            }
            .frame(width: side * 1.18, height: side)
    }
}

/// A view that swells twice per beat at `bpm`, as a heart does; still when `bpm` is nil or motion is reduced.
struct LumenBeat<Content: View>: View {
    let bpm: Int?
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var onScreen = true
    @Environment(\.dashboardIsActive) private var tabIsOpen

    var body: some View {
        beating.forgeTracksOnScreen($onScreen)
    }

    @ViewBuilder private var beating: some View {
        if let bpm, bpm > 0, onScreen, tabIsOpen, !motion.poseStill(reduceMotion) {
            let period = 60 / Double(min(200, max(30, bpm)))
            content().keyframeAnimator(initialValue: CGFloat(1), repeating: true) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(1.16, duration: period * 0.12)
                    CubicKeyframe(1, duration: period * 0.14)
                    CubicKeyframe(1.08, duration: period * 0.10)
                    CubicKeyframe(1, duration: period * 0.16)
                    LinearKeyframe(1, duration: period * 0.48)
                }
            }
        } else {
            content()
        }
    }
}

/// A dot with a halo that grows and fades, for a live reading. The halo is there only while it can be seen: a started
/// `repeatForever` stops when its view leaves, not when a flag turns.
struct LumenLiveDot: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var onScreen = true
    @Environment(\.dashboardIsActive) private var tabIsOpen

    var body: some View {
        ZStack {
            if onScreen, tabIsOpen, !motion.poseStill(reduceMotion) { Halo(color: color) }
            Circle().fill(color).frame(width: 7, height: 7)
        }
        .frame(width: 16, height: 16)
        .forgeTracksOnScreen($onScreen)
        .accessibilityHidden(true)
    }

    private struct Halo: View {
        let color: Color
        @State private var breathing = false

        var body: some View {
            Circle().fill(color.opacity(0.28)).frame(width: 14, height: 14)
                .scaleEffect(breathing ? 1 : 0.5)
                .opacity(breathing ? 0 : 1)
                .onAppear {
                    withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { breathing = true }
                }
        }
    }
}

/// The 60-point capsule every tile of the set is drawn as: the gradient icon, a title and a line, an accessory.
struct LumenSlotPill: View {
    enum Accessory: Equatable {
        case none, chevron
        /// A ring filled to the share (0 to 1).
        case progress(Double)
        /// A ring filled to the share with the target band beside it and a tick at its middle (0 to 1).
        case target(Double, ClosedRange<Double>)
        case live
    }

    static let height: CGFloat = 60

    let symbol: String
    let tint: LumenPalette.Tint
    let title: String
    let subtitle: String
    var accessory: Accessory = .chevron
    var beat: Int? = nil
    var dimmed = false
    var glow = false

    @State private var entered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Digits read 0 until the pill has entered, then roll to the figure.
    private var shownTitle: String { entered ? title : String(title.map { $0.isNumber ? "0" : $0 }) }
    private var fill: Double { entered ? 1 : 0 }

    var body: some View {
        HStack(spacing: 8) {
            LumenGlossTile(symbol: symbol, tint: tint, side: 36, beat: beat, dimmed: dimmed)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: shownTitle)
                    .font(LumenType.sans(LumenMetrics.subhead, weight: .semibold))
                    .foregroundStyle(dimmed ? LumenPalette.faint : ForgeColor.text)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.smooth(duration: 0.45), value: shownTitle)
                Text(verbatim: subtitle)
                    .font(LumenType.sans(LumenMetrics.caption))
                    .foregroundStyle(LumenPalette.copy)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .layoutPriority(1)
            Spacer(minLength: 0)
            accessoryView
        }
        .padding(.leading, 9).padding(.trailing, 13).padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: Self.height)
        .background {
            Capsule().fill(LinearGradient(colors: [LumenPalette.white.opacity(0.075), LumenPalette.white.opacity(0.045)],
                                          startPoint: .top, endPoint: .bottom))
        }
        .overlay(Capsule().strokeBorder(glow ? tint.top.opacity(0.55) : LumenPalette.white.opacity(0.09),
                                        lineWidth: glow ? 1 : 0.5))
        .background {
            if glow { Capsule().fill(tint.bottom.opacity(0.18)).blur(radius: 14) }
        }
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(subtitle), \(title)"))
        .accessibilityAddTraits(.isButton)
        .onAppear {
            guard !entered else { return }
            if reduceMotion { entered = true; return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.12)) { entered = true }
        }
    }

    @ViewBuilder private var accessoryView: some View {
        switch accessory {
        case .none:
            EmptyView()
        case .chevron:
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(LumenPalette.faint)
        case .progress(let value):
            ZStack {
                Circle().inset(by: 1.5).stroke(LumenPalette.white.opacity(0.1), lineWidth: 3)
                Circle().inset(by: 1.5).trim(from: 0, to: max(0.001, min(1, value * fill)))
                    .stroke(tint.top, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 20, height: 20)
            .animation(.smooth(duration: 0.6), value: value)
        case .target(let value, let band):
            ZStack {
                Circle().inset(by: 1.5).stroke(LumenPalette.white.opacity(0.1), lineWidth: 3)
                Circle().inset(by: 1.5).trim(from: band.lowerBound, to: band.upperBound)
                    .stroke(LumenPalette.white.opacity(0.22), lineWidth: 3)
                    .rotationEffect(.degrees(-90))
                Circle().inset(by: 1.5).trim(from: 0, to: max(0.001, min(1, value * fill)))
                    .stroke(tint.top, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Capsule().fill(LumenPalette.white).frame(width: 1.6, height: 3)
                    .offset(y: -8.5)
                    .rotationEffect(.degrees(360 * (band.lowerBound + band.upperBound) / 2))
            }
            .frame(width: 20, height: 20)
            .animation(.smooth(duration: 0.6), value: value)
        case .live:
            LumenLiveDot(color: tint.top)
        }
    }
}

/// A thin right chevron drawn as a stroke.
struct LumenChevron: View {
    var size: CGFloat = 8
    var color: Color = LumenPalette.chevronDim

    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: size * 0.3, y: 0))
            p.addLine(to: CGPoint(x: size * 0.8, y: size * 0.5))
            p.addLine(to: CGPoint(x: size * 0.3, y: size))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A small capitalised section label.
struct LumenSectionLabel: View {
    let text: String
    var color: Color = LumenPalette.faint

    var body: some View {
        Text(verbatim: text.uppercased(with: AppLanguage.activeLocale))
            .font(LumenType.sans(LumenMetrics.eyebrow, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// The set's line glyphs, drawn on a 24-point grid: moon, heart, lungs and a spark.
struct LumenGlyph: View {
    enum Kind { case moon, heart, lungs, spark }
    let kind: Kind
    var size: CGFloat = 21
    var color: Color

    var body: some View {
        Canvas { context, canvasSize in
            let s = canvasSize.width / 24
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            var path = Path()
            switch kind {
            case .moon:
                path.move(to: pt(20, 14.5))
                path.addArc(center: pt(17.67617498, 6.32382502), radius: 8.5 * s, startAngle: .degrees(74.13383814),
                            endAngle: .degrees(195.86616186), clockwise: false)
                path.addArc(center: pt(11.82382502, 12.17617498), radius: 8.5 * s, startAngle: .degrees(254.13383814),
                            endAngle: .degrees(15.86616186), clockwise: true)
                path.closeSubpath()
            case .heart:
                path.move(to: pt(12, 20))
                path.addCurve(to: pt(5, 10.6), control1: pt(8, 17.5), control2: pt(5, 14.2))
                path.addCurve(to: pt(12, 8), control1: pt(5, 6.1), control2: pt(10, 5.1))
                path.addCurve(to: pt(19, 10.6), control1: pt(14, 5.1), control2: pt(19, 6.1))
                path.addCurve(to: pt(12, 20), control1: pt(19, 14.2), control2: pt(16, 17.5))
            case .lungs:
                path.move(to: pt(12, 4)); path.addLine(to: pt(12, 12))
                path.move(to: pt(8.6, 20))
                path.addCurve(to: pt(5, 16.6), control1: pt(6.6, 20), control2: pt(5, 18.6))
                path.addCurve(to: pt(7.5, 9.9), control1: pt(5, 13.9), control2: pt(5.9, 11.5))
                path.addCurve(to: pt(9.6, 10.8), control1: pt(8.3, 9), control2: pt(9.6, 9.6))
                path.addLine(to: pt(9.6, 17.7))
                path.addCurve(to: pt(8.6, 20), control1: pt(9.6, 19), control2: pt(9.1, 20))
                path.move(to: pt(15.4, 20))
                path.addCurve(to: pt(19, 16.6), control1: pt(17.4, 20), control2: pt(19, 18.6))
                path.addCurve(to: pt(16.5, 9.9), control1: pt(19, 13.9), control2: pt(18.1, 11.5))
                path.addCurve(to: pt(14.4, 10.8), control1: pt(15.7, 9), control2: pt(14.4, 9.6))
                path.addLine(to: pt(14.4, 17.7))
                path.addCurve(to: pt(15.4, 20), control1: pt(14.4, 19), control2: pt(14.9, 20))
            case .spark:
                path.move(to: pt(12, 3.5)); path.addLine(to: pt(13.6, 9)); path.addLine(to: pt(19, 10.6))
                path.addLine(to: pt(13.6, 12)); path.addLine(to: pt(12, 17.5)); path.addLine(to: pt(10.4, 12))
                path.addLine(to: pt(5, 10.6)); path.addLine(to: pt(10.4, 9)); path.closeSubpath()
            }
            context.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: 1.7 * s, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Where a piece opens, as the page it belongs to.
enum LumenOpen {
    case forge(ForgeRoute)
    case tab(TabRoute)
    case more(MoreDestination)
    case breathe
    case coach
}

/// Wraps a piece in the tap that opens its page; a press shrinks it as every Today card does.
struct LumenOpening<Label: View>: View {
    let open: LumenOpen
    @ViewBuilder var label: () -> Label
    @EnvironmentObject private var router: NavRouter
    @Environment(\.forgeOpenCoach) private var openCoach

    var body: some View {
        switch open {
        case .forge(let route): NavigationLink(value: route) { label() }.buttonStyle(LiquidPressStyle())
        case .tab(let route): NavigationLink(value: route) { label() }.buttonStyle(LiquidPressStyle())
        case .more(let destination): NavigationLink(value: destination) { label() }.buttonStyle(LiquidPressStyle())
        case .breathe: Button { router.openBreathe() } label: { label() }.buttonStyle(LiquidPressStyle())
        case .coach:
            if let openCoach {
                Button {
                    openCoach(CoachEntryPage(kind: .today, day: Repository.logicalDayKey(Date()),
                                             suggestions: ForgeCoachButton.suggestions(for: .today)))
                } label: { label() }
                .buttonStyle(LiquidPressStyle())
            } else {
                NavigationLink(value: MoreDestination.coach) { label() }.buttonStyle(LiquidPressStyle())
            }
        }
    }
}

/// A duration as the set prints it: "1h 24m", "45m".
enum LumenText {
    static func duration(_ minutes: Double) -> String {
        guard minutes.isFinite else { return "—" }
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60, m = total % 60
        if h == 0 { return String(localized: "\(m)m") }
        return m == 0 ? String(localized: "\(h)h") : String(localized: "\(h)h \(m)m")
    }

    static func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
    }

    static func grouped(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        return Int(value.rounded()).formatted(.number.locale(AppLanguage.activeLocale))
    }
}
#endif
