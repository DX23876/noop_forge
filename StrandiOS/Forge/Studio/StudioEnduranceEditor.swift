#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The endurance step builder (ui-brief.md §6): the session's profile on top, full width, a tap on a bar opens that
// step; below it the steps as a native list, repeat groups as their own sections with ×N. Simple mode sets targets as
// feelings; Detailed adds zone, pace, heart rate and power. The profile follows every change at once.
//
// Analysis migration required: no.

struct StudioEnduranceEditor: View {
    @Binding var session: StudioSession
    let detailed: Bool
    /// What the sheet shows above the steps (its photo header), scrolled with them.
    var top: AnyView? = nil

    @State private var editing: StepRef?

    /// Where a step sits: top level, or inside a group.
    struct StepRef: Identifiable, Hashable {
        let top: Int
        let child: Int?
        var id: String { "\(top)-\(child ?? -1)" }
    }

    private var steps: [StudioStep] {
        if case .endurance(let e) = session.content { return e.steps }
        return []
    }

    private func setSteps(_ steps: [StudioStep]) {
        session.content = .endurance(StudioEndurance(steps: steps))
        // Measured as the validator measures (`StudioDuration`): a swim's lengths at a swim's pace, not a run's.
        session.minutes = max(1, Int(StudioDuration.minutes(session, profile: nil).rounded()))
    }

    private var tint: Color { StudioKind.tint(session.family) }

    var body: some View {
        List {
            if let top {
                Section {
                    top.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            Section {
                profile
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    .listRowBackground(Color.clear)
            }
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if step.isGroup {
                    groupSection(step, index: index)
                } else {
                    Section { stepRow(step, ref: StepRef(top: index, child: nil)) }
                }
            }
            Section { addMenu }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .sheet(item: $editing) { ref in
            StudioStepSheet(step: binding(ref), family: session.family, detailed: detailed)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: Profile

    private var profile: some View {
        let bars = StudioProfileBar.bars(StudioEndurance(steps: steps))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "Session profile"))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(ForgeColor.text)
                Spacer()
                Text(String(localized: "Tap a bar to change it"))
                    .font(.system(.caption, weight: .medium))
                    .foregroundStyle(ForgeColor.secondary)
            }
            // The tallest step sets the height, so an easy run is a calm low band, not a tall empty box.
            StudioStepProfile(bars: bars, tint: tint, unitHeight: 72)
                .frame(height: 72 * CGFloat(bars.map(\.height).max() ?? 0.3))
                .contentShape(Rectangle())
                .overlay {
                    GeometryReader { proxy in
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture(coordinateSpace: .local) { point in
                                let x = point.x / max(proxy.size.width, 1)
                                if let bar = bars.first(where: { x >= $0.start && x < $0.start + $0.width }) {
                                    editing = ref(ofFlattened: bar.id)
                                }
                            }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Session profile"))
                .accessibilityValue(String(localized: "\(bars.count) steps, \(session.minutes) minutes"))
        }
    }

    /// The step behind the n-th drawn bar (groups unrolled), so a tap on any repeat opens the step it repeats.
    private func ref(ofFlattened n: Int) -> StepRef? {
        var count = 0
        for (top, step) in steps.enumerated() {
            if step.isGroup {
                let round = step.children.flatMap(\.flattened).count
                let span = round * step.repeats
                if n < count + span {
                    let inRound = (n - count) % max(round, 1)
                    var acc = 0
                    for (c, child) in step.children.enumerated() {
                        acc += child.flattened.count
                        if inRound < acc { return StepRef(top: top, child: c) }
                    }
                    return StepRef(top: top, child: 0)
                }
                count += span
            } else {
                if n == count { return StepRef(top: top, child: nil) }
                count += 1
            }
        }
        return nil
    }

    // MARK: Rows

    private func groupSection(_ group: StudioStep, index: Int) -> some View {
        Section {
            ForEach(Array(group.children.enumerated()), id: \.element.id) { c, child in
                stepRow(child, ref: StepRef(top: index, child: c))
            }
            .onDelete { offsets in
                var copy = steps
                copy[index].children.remove(atOffsets: offsets)
                if copy[index].children.isEmpty { copy.remove(at: index) }
                setSteps(copy)
            }
            Button {
                var copy = steps
                copy[index].children.append(StudioStep(role: .recover, length: .seconds(120), target: .effort(.recovery)))
                setSteps(copy)
            } label: {
                Label(String(localized: "Add a step to the set"), systemImage: "plus")
            }
        } header: {
            Stepper(value: Binding(get: { group.repeats }, set: { value in
                var copy = steps
                copy[index].repeats = max(1, min(value, 40))
                setSteps(copy)
            }), in: 1...40) {
                Text(String(localized: "Repeat \(group.repeats)×"))
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                    .textCase(nil)
            }
        }
    }

    private func stepRow(_ step: StudioStep, ref: StepRef) -> some View {
        Button { editing = ref } label: {
            HStack(spacing: 12) {
                // The step's effort as a deep tile: hard steps in the kind's colour, easy ones a step quieter.
                StudioDeepSymbol(symbol: StudioStepText.symbol(step.role),
                                 tint: step.role == .work || step.role == .strides ? tint : tint.opacity(0.55),
                                 size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.role == .drill ? (StudioStepText.swimDrill(step.cue) ?? StudioStepText.role(step.role)) : StudioStepText.role(step.role))
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(ForgeColor.text)
                    Text(StudioStepText.target(step.target, detailed: detailed))
                        .font(.system(.footnote, weight: .medium))
                        .foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 8)
                Text(StudioStepText.length(step.length))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(ForgeColor.text)
                    .monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button(role: .destructive) { delete(ref) } label: { Label(String(localized: "Delete"), systemImage: "trash") }
        }
        .accessibilityElement(children: .combine)
    }

    private func effort(_ step: StudioStep) -> StudioEffort {
        step.target?.effort ?? (step.role == .recover ? .recovery : .easy)
    }

    private var addMenu: some View {
        Menu {
            ForEach(StudioStep.Role.allCases, id: \.self) { role in
                Button(StudioStepText.role(role)) { append(StudioStepText.template(role)) }
            }
            Divider()
            Button(String(localized: "Repeat set")) {
                append(StudioStep(role: .work, length: .seconds(180), children: [
                    StudioStep(role: .work, length: .seconds(180), target: .effort(.hard)),
                    StudioStep(role: .recover, length: .seconds(120), target: .effort(.recovery))
                ], repeats: 4))
            }
        } label: {
            Label(String(localized: "Add step"), systemImage: "plus.circle.fill")
                .font(.system(.callout, weight: .semibold))
        }
    }

    // MARK: Editing

    private func append(_ step: StudioStep) {
        var copy = steps
        // A new step goes before the cool-down, where it belongs in almost every session.
        if let last = copy.last, last.role == .cooldown, step.role != .cooldown {
            copy.insert(step, at: copy.count - 1)
        } else {
            copy.append(step)
        }
        setSteps(copy)
    }

    private func delete(_ ref: StepRef) {
        var copy = steps
        if let child = ref.child {
            copy[ref.top].children.remove(at: child)
            if copy[ref.top].children.isEmpty { copy.remove(at: ref.top) }
        } else {
            copy.remove(at: ref.top)
        }
        setSteps(copy)
    }

    private func binding(_ ref: StepRef) -> Binding<StudioStep> {
        Binding(get: {
            let all = steps
            guard ref.top < all.count else { return StudioStep(role: .steady, length: .seconds(60)) }
            if let child = ref.child, child < all[ref.top].children.count { return all[ref.top].children[child] }
            return all[ref.top]
        }, set: { value in
            var copy = steps
            guard ref.top < copy.count else { return }
            if let child = ref.child, child < copy[ref.top].children.count {
                copy[ref.top].children[child] = value
            } else {
                copy[ref.top] = value
            }
            setSteps(copy)
        })
    }

    /// Seconds of a step list, distance steps at a typical pace for their effort (the editor's running total only).
    static func totalSeconds(_ steps: [StudioStep]) -> Double {
        steps.flatMap(\.flattened).reduce(0) { sum, step in
            sum + StudioProfileBar.seconds(step, metersPerSecond: StudioProfileBar.typicalPace)
        }
    }
}

/// Words for steps, shared by the editor, the board's VoiceOver text and the guided session.
enum StudioStepText {
    static func role(_ role: StudioStep.Role) -> String {
        switch role {
        case .warmup: return String(localized: "Warm up")
        case .work: return String(localized: "Work")
        case .recover: return String(localized: "Recover")
        case .cooldown: return String(localized: "Cool down")
        case .steady: return String(localized: "studio.step.steady", defaultValue: "Steady")
        case .strides: return String(localized: "Strides")
        case .drill: return String(localized: "studio.step.drill", defaultValue: "Drill")
        }
    }

    /// The symbol a step's tile carries.
    static func symbol(_ role: StudioStep.Role) -> String {
        switch role {
        case .warmup: return "sunrise.fill"
        case .work: return "flame.fill"
        case .recover: return "wind"
        case .cooldown: return "sunset.fill"
        case .steady: return "waveform.path"
        case .strides: return "bolt.fill"
        case .drill: return "figure.pool.swim"
        }
    }

    /// A swim drill's name (`StudioSwim.drills`), nil for any other cue.
    static func swimDrill(_ key: String?) -> String? {
        switch key {
        case "catch-up": return String(localized: "Catch-up")
        case "single-arm": return String(localized: "Single-arm")
        case "fingertip-drag": return String(localized: "Fingertip drag")
        case "kick-with-board": return String(localized: "Kick with a board")
        case "side-kick": return String(localized: "Side kick")
        case "sculling": return String(localized: "Sculling")
        default: return nil
        }
    }

    /// A swim pace per 100 m from seconds per km.
    static func swimPace(_ secondsPerKm: Int) -> String {
        Duration.seconds(Int((Double(secondsPerKm) / 10).rounded())).formatted(.time(pattern: .minuteSecond))
    }

    static func template(_ role: StudioStep.Role) -> StudioStep {
        switch role {
        case .warmup: return StudioStep(role: .warmup, length: .seconds(600), target: .effort(.easy))
        case .work: return StudioStep(role: .work, length: .seconds(300), target: .effort(.threshold))
        case .recover: return StudioStep(role: .recover, length: .seconds(120), target: .effort(.recovery))
        case .cooldown: return StudioStep(role: .cooldown, length: .seconds(600), target: .effort(.easy))
        case .steady: return StudioStep(role: .steady, length: .seconds(1800), target: .effort(.easy))
        case .strides: return StudioStep(role: .strides, length: .seconds(20), target: .effort(.sprint))
        case .drill: return StudioStep(role: .drill, length: .meters(50), target: .effort(.easy), cue: StudioSwim.drills[0])
        }
    }

    static func length(_ length: StudioStepLength) -> String {
        switch length {
        case .seconds(let s):
            return Duration.seconds(s).formatted(.time(pattern: s >= 3600 ? .hourMinuteSecond : .minuteSecond))
        case .meters(let m):
            let value = m >= 1000 ? Measurement(value: m / 1000, unit: UnitLength.kilometers)
                                  : Measurement(value: m, unit: UnitLength.meters)
            return value.formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                                numberFormatStyle: .number.precision(.fractionLength(0...2))))
        case .untilHeartRateBelow(let bpm, _): return String(localized: "until < \(bpm) bpm")
        case .open: return String(localized: "open")
        }
    }

    static func target(_ target: StudioTarget?, detailed: Bool) -> String {
        guard let target else { return String(localized: "By feel") }
        if !detailed { return StudioKind.effortWord(target.effort) }
        switch target {
        case .effort(let e): return StudioKind.effortWord(e)
        case .zone(let z): return String(localized: "Zone \(z)")
        case .pace(let fast, let slow): return String(localized: "\(pace(fast))–\(pace(slow)) /km")
        case .heartRate(let low, let high): return String(localized: "\(low)–\(high) bpm")
        case .power(let low, let high): return String(localized: "\(low)–\(high) W")
        case .criticalSpeedShare, .criticalPowerShare, .cssShare: return StudioKind.effortWord(target.effort)
        }
    }

    static func pace(_ secondsPerKm: Int) -> String {
        Duration.seconds(secondsPerKm).formatted(.time(pattern: .minuteSecond))
    }
}
#endif
