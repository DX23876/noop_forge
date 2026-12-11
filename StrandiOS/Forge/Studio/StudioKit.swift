#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The Training Studio's visual grammar, shared by every Studio page (docs/fork/training-studio/ui-brief.md §3): a
// session's kind colour and symbol, its effort drawn as height, and the session card that carries both. Colours come
// from the one sport-colour source (`AppleInspiredColors.role(forSport:)`), so a run is the same green here as on
// the Cardio page and in the load calendar.
//
// Analysis migration required: no.

/// A session kind's colour, symbol and name.
enum StudioKind {
    static func tint(_ family: PlannedDay.Family) -> Color {
        AppleInspiredColors.role(forSport: sportKey(family)).color
    }

    /// The word the sport-colour source understands for a family.
    private static func sportKey(_ family: PlannedDay.Family) -> String {
        switch family {
        case .running: return "running"
        case .cycling: return "cycling"
        case .walking: return "walking"
        case .hiking: return "hiking"
        case .strength: return "strength"
        case .mobility: return "mobility"
        case .swimming: return "swimming"
        case .rowing: return "rowing"
        case .hiit: return "interval"
        case .other: return "ball"
        }
    }

    /// Rowing and swimming share the water colour; their symbols tell them apart.
    static func symbol(_ family: PlannedDay.Family) -> String {
        switch family {
        case .running: return "figure.run"
        case .walking: return "figure.walk"
        case .hiking: return "figure.hiking"
        case .cycling: return "figure.outdoor.cycle"
        case .strength: return "dumbbell.fill"
        case .swimming: return "figure.pool.swim"
        case .rowing: return "figure.rower"
        case .mobility: return "figure.flexibility"
        case .hiit: return "bolt.heart.fill"
        case .other: return "sportscourt.fill"
        }
    }

    static func name(_ family: PlannedDay.Family) -> String {
        switch family {
        case .running: return String(localized: "studio.family.running", defaultValue: "Running")
        case .walking: return String(localized: "Walking")
        case .hiking: return String(localized: "Hiking")
        case .cycling: return String(localized: "Cycling")
        case .strength: return String(localized: "Strength")
        case .swimming: return String(localized: "Swimming")
        case .rowing: return String(localized: "Rowing")
        case .mobility: return String(localized: "Mobility")
        case .hiit: return String(localized: "Intervals")
        case .other: return String(localized: "Sport")
        }
    }

    /// An effort in plain words (Simple mode), the way the session cards and the step sheet say it.
    static func effortWord(_ effort: StudioEffort) -> String {
        switch effort {
        case .recovery: return String(localized: "Very easy")
        case .easy: return String(localized: "Easy, you can talk")
        case .steady: return String(localized: "studio.effort.steady", defaultValue: "Steady")
        case .tempo: return String(localized: "Comfortably hard")
        case .threshold: return String(localized: "Hard, short sentences")
        case .hard: return String(localized: "Very hard")
        case .sprint: return String(localized: "All out")
        }
    }
}

// MARK: - Effort as height

/// One drawn step of an endurance profile: its share of the session's width and its height by effort.
struct StudioProfileBar: Equatable, Identifiable {
    let id: Int
    let start: Double
    let width: Double
    let height: Double
    let role: StudioStep.Role

    /// Effort to height: seven levels from a low floor to full height, so a recovery jog stays visible.
    static func height(_ effort: StudioEffort) -> Double {
        let order: [StudioEffort] = [.recovery, .easy, .steady, .tempo, .threshold, .hard, .sprint]
        let index = Double(order.firstIndex(of: effort) ?? 1)
        return 0.22 + 0.78 * index / Double(order.count - 1)
    }

    /// Seconds a step is drawn with. Distance steps use a pace for their effort (`metersPerSecond`), open steps and
    /// heart-rate recoveries their cap or a short default, so every step has a width.
    static func seconds(_ step: StudioStep, metersPerSecond: (StudioEffort) -> Double) -> Double {
        switch step.length {
        case .seconds(let s): return Double(max(s, 1))
        case .meters(let m): return m / max(metersPerSecond(step.target?.effort ?? .easy), 0.5)
        case .untilHeartRateBelow(_, let cap): return Double(max(cap, 30))
        case .open: return 300
        }
    }

    /// The bars of a session, left to right, widths summing to 1: a swim's lengths at swim speeds from the core
    /// (`StudioDuration.drawnSwimSeconds`), every other kind at the typical paces below. Empty for non-endurance work.
    static func bars(for session: StudioSession, profile: AthleteProfile? = nil) -> [StudioProfileBar] {
        guard case .endurance(let endurance) = session.content else { return [] }
        if let durations = StudioDuration.drawnSwimSeconds(session, profile: profile) {
            return bars(endurance.flattened, durations: durations)
        }
        return bars(endurance)
    }

    /// The bars of an endurance session, left to right, widths summing to 1.
    static func bars(_ endurance: StudioEndurance,
                     metersPerSecond: (StudioEffort) -> Double = StudioProfileBar.typicalPace) -> [StudioProfileBar] {
        let steps = endurance.flattened
        return bars(steps, durations: steps.map { seconds($0, metersPerSecond: metersPerSecond) })
    }

    private static func bars(_ steps: [StudioStep], durations: [Double]) -> [StudioProfileBar] {
        let total = max(durations.reduce(0, +), 1)
        var start = 0.0
        return steps.enumerated().map { index, step in
            let width = durations[index] / total
            defer { start += width }
            let effort = step.target?.effort ?? (step.role == .recover ? .recovery : .easy)
            return StudioProfileBar(id: index, start: start, width: width, height: height(effort), role: step.role)
        }
    }

    /// A drawing pace when the profile has no critical speed: a recreational runner's speeds by effort. Only the
    /// widths of distance steps depend on it; no number on screen comes from it.
    static func typicalPace(_ effort: StudioEffort) -> Double {
        switch effort {
        case .recovery: return 2.4
        case .easy: return 2.8
        case .steady: return 3.1
        case .tempo: return 3.4
        case .threshold: return 3.6
        case .hard: return 4.0
        case .sprint: return 5.0
        }
    }
}

/// An endurance session drawn as its steps: width by time, height by effort, in the session's kind colour. Recovery
/// and warm-up steps are lighter, so the work stands out. `highlight` lights one step (the guided session).
struct StudioStepProfile: View {
    let bars: [StudioProfileBar]
    let tint: Color
    var highlight: Int? = nil
    var gap: CGFloat = 2
    /// Points per unit of effort height. Nil fills the frame (the hardest possible step reaches the top); a value
    /// keeps one scale across sessions while the frame is only as tall as the session's hardest step.
    var unitHeight: CGFloat? = nil

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = unitHeight ?? proxy.size.height
            ZStack(alignment: .bottomLeading) {
                ForEach(bars) { bar in
                    let lit = highlight == nil || highlight == bar.id
                    let width = max(CGFloat(bar.width) * w - gap, 1.5)
                    let alpha = opacity(bar, lit: lit)
                    // Rounded on top only, so the steps stand on one floor; the light falls from the top of each.
                    UnevenRoundedRectangle(topLeadingRadius: min(4, width / 2), topTrailingRadius: min(4, width / 2),
                                           style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(alpha), tint.opacity(alpha * 0.55)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: width, height: CGFloat(bar.height) * h)
                        .offset(x: CGFloat(bar.start) * w)
                }
            }
            .frame(width: w, height: proxy.size.height, alignment: .bottomLeading)
        }
        .accessibilityHidden(true)
    }

    private func opacity(_ bar: StudioProfileBar, lit: Bool) -> Double {
        guard lit else { return 0.18 }
        switch bar.role {
        case .work, .strides: return 1
        case .steady: return 0.8
        case .recover, .warmup, .cooldown, .drill: return 0.42
        }
    }
}

// MARK: - The session card

/// One session as the board, the season band's week and the Today offer show it: the kind tile, title, minutes and
/// either the step profile or the first exercises. Key sessions carry a small mark.
struct StudioSessionCard: View {
    let session: StudioSession
    /// Exercise names by catalogue id, for the strength preview.
    var exerciseName: (String) -> String = { $0 }
    var compact = false

    private var tint: Color { StudioKind.tint(session.family) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: StudioKind.symbol(session.family))
                            .font(.system(.footnote, weight: .bold))
                            .accessibilityHidden(true)
                        Text(StudioSessionText.title(session))
                            .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                            .lineLimit(2)
                        if session.isKey {
                            Image(systemName: "key.fill")
                                .font(.system(.caption2, weight: .bold))
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(ForgeColor.onDarkPhoto)
                    if let detail {
                        // Full white: on the lighter kinds (running's green) the softened white fell under 4.5:1.
                        Text(detail)
                            .font(.system(.caption, weight: .medium))
                            .foregroundStyle(ForgeColor.onDarkPhoto)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                // The minutes as the card's one figure: bold and large, the unit small beside it.
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(session.minutes, format: .number)
                        .font(.system(compact ? .title3 : .title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Text(String(localized: "min"))
                        .font(.system(.caption2, weight: .semibold))
                        .foregroundStyle(ForgeColor.onDarkPhotoSecondary)
                }
                .foregroundStyle(ForgeColor.onDarkPhoto)
                .accessibilityHidden(true)
            }
            if !compact { preview }
        }
        .padding(compact ? 12 : 16)
        .padding(.bottom, profileFoot == nil ? 0 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        // An endurance session stands on its own shape: the steps drawn edge to edge along the card's foot, white on
        // the kind's colour, so intervals read as teeth and a long run as one long plateau before a word is read.
        .overlay(alignment: .bottom) {
            if let bars = profileFoot {
                StudioStepProfile(bars: bars, tint: .white, gap: 2, unitHeight: 30)
                    .frame(height: 30 * CGFloat(bars.map(\.height).max() ?? 0.3))
                    .opacity(0.5)
                    .allowsHitTesting(false)
            }
        }
        // The kind is the whole card: a deep surface in its colour, its symbol large and faint in the corner, so a
        // week reads by colour before a word is read.
        .background {
            StudioTileBackground(tint: tint)
                .overlay(alignment: .bottomTrailing) {
                    if profileFoot == nil {
                        Image(systemName: StudioKind.symbol(session.family))
                            .font(.system(size: compact ? 44 : 64, weight: .bold))
                            .foregroundStyle(.white.opacity(0.1))
                            .offset(x: 12, y: 18)
                            .accessibilityHidden(true)
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var subtitle: String {
        let minutes = String(localized: "\(session.minutes) min")
        switch session.content {
        case .endurance: return "\(minutes) · \(StudioKind.effortWord(session.effort))"
        default: return minutes
        }
    }

    /// The line under the title: the effort of an endurance session (its minutes stand at the right).
    private var detail: String? {
        if case .endurance = session.content { return StudioKind.effortWord(session.effort) }
        return nil
    }

    /// The endurance steps drawn at the card's foot; nil for other kinds and for the compact card.
    private var profileFoot: [StudioProfileBar]? {
        guard !compact, case .endurance = session.content else { return nil }
        let bars = StudioProfileBar.bars(for: session)
        // A steady session has no shape to show: one even band along the foot read as a progress bar.
        guard let low = bars.map(\.height).min(), let high = bars.map(\.height).max(), high - low > 0.05 else {
            return nil
        }
        return bars
    }

    @ViewBuilder private var preview: some View {
        switch session.content {
        case .endurance:
            // Drawn along the card's foot (`profileFoot`): the box is as tall as the hardest step. The foot sits in the
            // card's bottom padding; only the part above it needs room here. A steady session needs none.
            if let foot = profileFoot {
                Color.clear.frame(height: max(30 * CGFloat(foot.map(\.height).max() ?? 0) - 18, 4))
            }
        case .strength(let strength):
            VStack(alignment: .leading, spacing: 3) {
                ForEach(strength.exercises.prefix(3)) { exercise in
                    HStack(spacing: 6) {
                        Text(exerciseName(exercise.exerciseId)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(setsLine(exercise)).monospacedDigit()
                    }
                }
                if strength.exercises.count > 3 {
                    Text(String(localized: "+\(strength.exercises.count - 3) more"))
                        .opacity(0.8)
                }
            }
            .font(.system(.caption, weight: .medium))
            .foregroundStyle(ForgeColor.onDarkPhotoSecondary)
        case .mobility(let drills):
            Text(String(localized: "\(drills.count) drills"))
                .font(.system(.caption, weight: .medium)).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
        case .fixed, .rest:
            EmptyView()
        }
    }

    /// "3 × 6–8" for the working sets of an exercise.
    private func setsLine(_ exercise: StudioExercise) -> String {
        let working = exercise.sets.filter { $0.kind != .warmup }
        guard let first = working.first else { return "" }
        let reps: String
        switch (first.repsMin, first.repsMax) {
        case let (lo?, hi?) where lo != hi: reps = "\(lo)–\(hi)"
        case let (lo?, _): reps = "\(lo)"
        case let (nil, hi?): reps = "\(hi)"
        default: reps = first.durationS.map { "\($0) s" } ?? ""
        }
        return "\(working.count) × \(reps)"
    }

    private var accessibilityText: String {
        var parts = [StudioKind.name(session.family), StudioSessionText.title(session), subtitle]
        if session.isKey { parts.append(String(localized: "studio.session.key", defaultValue: "Matters most this week")) }
        return parts.joined(separator: ", ")
    }
}
/// A week's minutes by kind as one capsule, in the kinds' colours, with the total at its end and the kinds named under
/// it: what kind of week it
/// is, at a glance. Rest-only weeks draw nothing.
struct StudioWeekMix: View {
    let sessions: [StudioSession]

    private var parts: [(family: PlannedDay.Family, minutes: Int)] {
        var order: [PlannedDay.Family] = []
        var sums: [PlannedDay.Family: Int] = [:]
        for s in sessions where s.minutes > 0 {
            if sums[s.family] == nil { order.append(s.family) }
            sums[s.family, default: 0] += s.minutes
        }
        return order.map { ($0, sums[$0] ?? 0) }
    }

    var body: some View {
        let parts = parts
        let total = parts.map(\.minutes).reduce(0, +)
        if total > 0 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    GeometryReader { proxy in
                        HStack(spacing: 3) {
                            ForEach(parts, id: \.family) { part in
                                let tint = StudioKind.tint(part.family)
                                Capsule()
                                    .fill(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                                    .frame(width: max(proxy.size.width * CGFloat(part.minutes) / CGFloat(total) - 3, 6))
                            }
                        }
                    }
                    .frame(height: 12)
                    // The same hours as the plan's photo shows for the week, so the two never read differently.
                    Text(StudioStrategyText.duration(total))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(ForgeColor.text)
                        .fixedSize()
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { legend(parts) }
                    VStack(alignment: .leading, spacing: 4) { legend(parts) }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(parts.map { "\(StudioKind.name($0.family)) \(String(localized: "\($0.minutes) min"))" }
                .joined(separator: ", "))
        }
    }

    @ViewBuilder private func legend(_ parts: [(family: PlannedDay.Family, minutes: Int)]) -> some View {
        ForEach(parts, id: \.family) { part in
            HStack(spacing: 6) {
                Circle().fill(StudioKind.tint(part.family)).frame(width: 8, height: 8)
                Text(StudioKind.name(part.family))
                    .foregroundStyle(ForgeColor.text)
                Text(String(localized: "\(part.minutes) min"))
                    .foregroundStyle(ForgeColor.secondary)
                    .monospacedDigit()
            }
            .font(.system(.caption, weight: .medium))
            .fixedSize()
        }
    }
}

/// Text on the Studio's prominent buttons: the colour made for the accent fill while the button works, the dimmed
/// text colour while it is off (the off fill is pale, where the on-accent colour would vanish).
struct StudioProminentText: ViewModifier {
    /// The text colour made for the button's fill; Training's orange by default.
    var on: Color = ForgeColor.onTrainingAccent
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.foregroundStyle(isEnabled ? on : ForgeColor.secondary)
    }
}

/// The press feedback of the Studio's tiles and cards: a slight give under the finger, none with Reduce Motion.
struct StudioPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.8 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// A session's title as the wearer reads it: the engine's names (`StudioSessionTitle`) in the wearer's language,
/// any other title as written.
enum StudioSessionText {
    static func title(_ session: StudioSession) -> String {
        if let (day, letter) = StudioSessionTitle.strengthDay(session) {
            let name: String
            switch day {
            case .fullBody: name = String(localized: "Full body")
            case .upper: name = String(localized: "Upper body")
            case .lower: name = String(localized: "Lower body")
            case .push: name = String(localized: "Push")
            case .pull: name = String(localized: "Pull")
            case .legs: name = String(localized: "Legs")
            }
            return [name, letter].compactMap { $0 }.joined(separator: " ")
        }
        guard let name = StudioSessionTitle.match(session) else { return session.title }
        let f = session.family
        switch name {
        case .long: return f == .running ? String(localized: "Long run") : String(localized: "Long \(StudioKind.name(f))")
        case .easy: return f == .running ? String(localized: "Easy run") : String(localized: "Easy \(StudioKind.name(f))")
        case .brisk: return String(localized: "Brisk \(StudioKind.name(f))")
        case .easyWithStrides: return String(localized: "Easy run with strides")
        case .threshold: return String(localized: "Threshold \(StudioKind.name(f))")
        case .intervals: return String(localized: "studio.session.intervals", defaultValue: "Intervals")
        case .mobility: return String(localized: "studio.family.mobility", defaultValue: "Mobility")
        case .race: return String(localized: "studio.session.race", defaultValue: "Race")
        case .fieldTest: return String(localized: "Field test")
        case .balance: return String(localized: "studio.session.balance", defaultValue: "Balance")
        case .technique: return String(localized: "Technique swim")
        }
    }
}

#endif
