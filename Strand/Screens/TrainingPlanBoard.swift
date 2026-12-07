import SwiftUI
import MuscleMap
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining

/// Everything the guided way and the board share: the answers, the plan they build and what the wearer chose on the
/// board. Every change rebuilds the plan through `PlanBuilder.draft`, so the board is always the plan the answers
/// make; nothing is decided here (strength planner, 2026-12-07).
@MainActor
final class PlanBuilderState: ObservableObject {
    // The week
    @Published var daysPerWeek = 3 { didSet { rebuild() } }
    @Published var minutes = 60 { didSet { rebuild() } }
    @Published var experience = TrainingExperience.beginner { didSet { rebuild() } }
    @Published var emphasis = TrainingEmphasis.balanced { didSet { rebuild() } }
    @Published var blockWeeks: Int? { didSet { rebuild() } }
    @Published var weightStepKg = TrainingPreferences.weightStep(for: ["barbell"]) { didSet { rebuild() } }
    // The goal and the if-then plan (Q46, Q61)
    @Published var goal = PlanIntent.Goal.stronger {
        didSet { emphasis = PlanIntent.emphasis(for: goal); eating = PlanIntake.suggestedEating(for: goal) }
    }
    @Published var dueDate: Date?
    @Published var important = false
    @Published var cue: PlanIntent.Cue?
    @Published var place: PlanIntent.Place? { didSet { rebuild() } }
    // The body
    @Published var focus: [TrainingBodyRegion] = [] { didSet { rebuild() } }
    @Published var spare: Set<BodySpot> = [] { didSet { rebuild() } }
    @Published var pins: [PlanPin] = [] { didSet { rebuild() } }
    // Health and eating, written only when the plan is saved
    @Published var knownCondition: Bool?
    @Published var pulseMedication: Bool?
    @Published var eating: PlanIntake.EatingGoal? = .maintain

    @Published private(set) var draft: PlanDraft?
    @Published private(set) var path = PlanIntake.path(.init())
    private var exercises: [TrainingExercise] = []
    private var ready = false

    var intent: PlanIntent {
        PlanIntent(goal: goal, dueDay: dueDate.map(Repository.localDayKey), important: dueDate != nil && important,
                   cue: cue, place: place)
    }

    /// The equipment the plan is built with: the chosen place's, else the wearer's usual selection.
    var equipment: Set<String> {
        if let place {
            return PlanIntake.equipment(
                for: place,
                profiles: EquipmentProfiles.decode(UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey)))
        }
        return TrainingPreferences.availableEquipment
    }

    var request: PlanRequest {
        var r = PlanRequest(daysPerWeek: daysPerWeek, equipment: equipment, experience: experience,
                            emphasis: emphasis, minutesPerSession: minutes, weightStepKg: weightStepKg)
        r.block = blockWeeks.map { TrainingProgramBlock(weeks: $0) }
        r.intent = intent
        r.focus = focus
        r.spare = spare
        r.pins = pins
        return r
    }

    /// Reads what the app already knows, sets the path and the prefill, and builds the first plan.
    func start(exercises: [TrainingExercise], sessionDays: [String]) {
        guard !ready else { return }
        self.exercises = exercises
        let today = Repository.localDayKey(Date())
        let safety = TrainingSafetyPrefs.load()
        let known = PlanIntake.Known(
            experience: ExperienceCheck.suggest(sessionDays: sessionDays, today: today),
            typicalDays: PlanIntake.typicalDays(sessionDays: sessionDays, today: today),
            equipmentKnown: !TrainingPreferences.availableEquipment.isEmpty,
            healthAnswered: safety.knownCondition != nil,
            hasEatingPlan: DietPlan.decode(UserDefaults.standard.string(forKey: DietPlan.storageKey)) != nil)
        path = PlanIntake.path(known)
        daysPerWeek = path.prefill.daysPerWeek
        minutes = path.prefill.minutes
        experience = path.prefill.experience
        knownCondition = safety.knownCondition
        pulseMedication = safety.pulseMedication
        ready = true
        rebuild()
    }

    func rebuild() {
        guard ready else { return }
        let next = PlanBuilder.draft(request, exercises: exercises, now: Int(Date().timeIntervalSince1970))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { draft = next }
    }

    func toggle(_ region: TrainingBodyRegion) {
        if let i = focus.firstIndex(of: region) { focus.remove(at: i) } else { focus.append(region) }
    }

    func toggle(_ spot: BodySpot) {
        if spare.contains(spot) { spare.remove(spot) } else { spare.insert(spot) }
    }

    /// The wearer chose `exerciseId` for the slot an entry fills; every later rebuild keeps it.
    func choose(_ exerciseId: String, for entry: RoutineExercise) {
        guard let slot = draft?.slots[entry.id] else { return }
        pins = PlanPin.setting(PlanPin(pattern: slot.pattern, occurrence: slot.occurrence, exerciseId: exerciseId),
                               in: pins)
    }

    var exerciseCount: Int { draft?.routines.reduce(0) { $0 + $1.exercises.count } ?? 0 }
}

// MARK: - The guided way

/// One card of the guided way, full width, with its picture, one line and big choices.
struct PlanIntakeCard: View {
    let card: PlanIntake.Card
    @ObservedObject var state: PlanBuilderState

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space6) {
            HStack(alignment: .center, spacing: NoopMetrics.space4) {
                CoachPicture(main: PlanBoardText.symbol(card), accentA: "sparkle", accentB: "circle.fill",
                             tint: TrainingMuscleMapAppearance.accent)
                    .frame(width: CoachPictureSize.medium, height: CoachPictureSize.medium)
                VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                    Text(PlanBoardText.title(card))
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(PlanBoardText.line(card))
                        .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
    }

    @ViewBuilder private var content: some View {
        switch card {
        case .goal: PlanGoalChoices(state: state)
        case .week: PlanWeekChoices(state: state)
        case .place: PlanPlaceChoices(state: state)
        case .body: PlanBodyChoices(state: state)
        case .health: PlanHealthChoices(state: state)
        case .nutrition: PlanEatingChoices(state: state)
        }
    }
}

/// A big choice tile: symbol, word, chosen or not. The one shape every card uses for picking.
struct PlanChoiceTile: View {
    let symbol: String
    let title: String
    var caption: String? = nil
    /// One line, icon beside the words: for yes and no and other short answers that need no big tile.
    var compact = false
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if compact {
                    HStack(spacing: NoopMetrics.space3) {
                        icon
                        label
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                        icon
                        Spacer(minLength: NoopMetrics.space4)
                        label
                    }
                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(NoopMetrics.space4)
            .background(chosen ? TrainingMuscleMapAppearance.accent : StrandPalette.surfaceRaised,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .sensoryFeedbackCompat(chosen)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: compact ? 17 : 22, weight: .semibold))
            .foregroundStyle(chosen ? .white : TrainingMuscleMapAppearance.accent)
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space1) {
            Text(title)
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(chosen ? .white : StrandPalette.textPrimary)
                .multilineTextAlignment(.leading)
            if let caption {
                Text(caption).font(StrandFont.caption)
                    .foregroundStyle(chosen ? .white.opacity(0.85) : StrandPalette.textSecondary)
                    .multilineTextAlignment(.leading)
            }
        }
    }
}

private let twoColumns = [GridItem(.flexible(), spacing: NoopMetrics.space3),
                          GridItem(.flexible(), spacing: NoopMetrics.space3)]

struct PlanGoalChoices: View {
    @ObservedObject var state: PlanBuilderState
    var body: some View {
        LazyVGrid(columns: twoColumns, spacing: NoopMetrics.space3) {
            ForEach(PlanIntent.Goal.allCases, id: \.self) { goal in
                PlanChoiceTile(symbol: PlanBoardText.symbol(goal), title: PlanIntentText.goal(goal),
                               chosen: state.goal == goal) { state.goal = goal }
            }
        }
    }
}

struct PlanWeekChoices: View {
    @ObservedObject var state: PlanBuilderState
    private static let minuteSteps = [20, 30, 45, 60, 75, 90, 120]

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space5) {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text(PlanBoardText.daysAWeek(state.daysPerWeek))
                    .font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    .contentTransition(.numericText())
                HStack(spacing: NoopMetrics.space2) {
                    ForEach(2...6, id: \.self) { n in
                        Button { state.daysPerWeek = n } label: {
                            Text("\(n)")
                                .font(.system(.title3, design: .rounded).weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .foregroundStyle(state.daysPerWeek == n ? .white : StrandPalette.textPrimary)
                                .background(state.daysPerWeek == n ? TrainingMuscleMapAppearance.accent
                                                                    : StrandPalette.surfaceRaised,
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                let shape = PlanBuilder.weekShape(daysPerWeek: state.daysPerWeek, emphasis: state.emphasis)
                TrainingWeekStrip(days: Set(shape.map(\.weekday)), titles: shape.map { PlanBoardText.session($0.title) })
            }
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text(PlanBoardText.minutesEach(state.minutes))
                    .font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    .contentTransition(.numericText())
                HStack(spacing: NoopMetrics.space1) {
                    ForEach(Self.minuteSteps, id: \.self) { m in
                        Button { state.minutes = m } label: {
                            Text("\(m)")
                                .font(StrandFont.subhead.weight(.semibold).monospacedDigit())
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(state.minutes == m ? .white : StrandPalette.textPrimary)
                                .background(state.minutes == m ? TrainingMuscleMapAppearance.accent
                                                               : StrandPalette.surfaceRaised, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct PlanPlaceChoices: View {
    @ObservedObject var state: PlanBuilderState
    var body: some View {
        VStack(spacing: NoopMetrics.space3) {
            ForEach(PlanIntent.Place.allCases, id: \.self) { place in
                PlanChoiceTile(symbol: PlanBoardText.symbol(place), title: PlanBoardText.placeTitle(place),
                               caption: PlanBoardText.placeCaption(place),
                               chosen: state.place == place) { state.place = place }
            }
        }
    }
}

/// The body card: tap the muscles that should grow, then any spot that hurts. A map, not a list of conditions.
struct PlanBodyChoices: View {
    @ObservedObject var state: PlanBuilderState
    @State private var side: BodySide = .front

    /// The side of the figure a region is seen from; nil where both sides show it.
    static func side(showing r: TrainingBodyRegion) -> BodySide? {
        switch r {
        case .back: return .back
        case .chest, .core: return .front
        default: return nil
        }
    }
    @AppStorage("profile.sex") private var profileSex = ""

    private var figure: BodyGender { profileSex == "female" ? .female : .male }

    /// Every muscle of a focused region lit, so the figure shows the choice as a whole region.
    private var lit: [String: Double] {
        var values: [String: Double] = [:]
        for muscle in Muscle.allCases {
            for id in TrainingMuscleMapAppearance.ids(for: muscle)
            where state.focus.contains(TrainingBodyRegion.forMuscle(id)) { values[id] = 1 }
        }
        return values
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space5) {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack {
                    Text(PlanBoardText.growPrompt).font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    Picker("", selection: $side) {
                        Text(PlanBoardText.front).tag(BodySide.front)
                        Text(PlanBoardText.back).tag(BodySide.back)
                    }
                    .pickerStyle(.segmented).frame(width: 150)
                }
                MuscleMap.BodyView(gender: figure, side: side, style: TrainingMuscleMapAppearance.style)
                    .heatmap(TrainingMuscleMapAppearance.intensities(lit), colorScale: TrainingMuscleMapAppearance.scale)
                    .showSubGroups()
                    .onMuscleSelected { muscle, _ in
                        guard let id = TrainingMuscleMapAppearance.ids(for: muscle).first else { return }
                        let region = TrainingBodyRegion.forMuscle(id)
                        guard region != .other else { return }
                        state.toggle(region)
                    }
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                // The same choice as words, for VoiceOver and for anyone who would rather tap a name.
                PlanFlowChips(items: TrainingBodyRegion.allCases.filter { $0 != .other },
                          title: { PlanBoardText.region($0) }, chosen: { state.focus.contains($0) },
                          action: { r in
                              // Turn the figure to where the chosen region shows: the back from behind.
                              if !state.focus.contains(r), let shown = Self.side(showing: r), shown != side {
                                  withAnimation(.snappy) { side = shown }
                              }
                              state.toggle(r)
                          })
            }
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text(PlanBoardText.hurtPrompt).font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                PlanFlowChips(items: BodySpot.allCases, title: { PlanBoardText.spot($0) },
                          chosen: { state.spare.contains($0) }, action: { state.toggle($0) })
                Text(PlanBoardText.hurtNote).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }
}

/// The safety layer's own questions, asked once (Q67, Q68). Nothing new is collected here.
struct PlanHealthChoices: View {
    @ObservedObject var state: PlanBuilderState
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space5) {
            question(TrainingFlagshipText.knownCondition, caption: TrainingFlagshipText.knownConditionCaption,
                     value: $state.knownCondition)
            question(TrainingFlagshipText.pulseQuestionTitle, caption: TrainingFlagshipText.pulseCaption,
                     value: $state.pulseMedication)
        }
    }

    private func question(_ title: String, caption: String, value: Binding<Bool?>) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            Text(title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: NoopMetrics.space3) {
                PlanChoiceTile(symbol: "checkmark", title: TrainingFlagshipText.yes, compact: true,
                               chosen: value.wrappedValue == true) { value.wrappedValue = true }
                PlanChoiceTile(symbol: "xmark", title: TrainingFlagshipText.no, compact: true,
                               chosen: value.wrappedValue == false) { value.wrappedValue = false }
            }
            Text(caption).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }
}

struct PlanEatingChoices: View {
    @ObservedObject var state: PlanBuilderState
    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            LazyVGrid(columns: twoColumns, spacing: NoopMetrics.space3) {
                ForEach(PlanIntake.EatingGoal.allCases, id: \.self) { goal in
                    PlanChoiceTile(symbol: PlanBoardText.symbol(goal), title: PlanBoardText.eating(goal),
                                   chosen: state.eating == goal) { state.eating = goal }
                }
            }
            PlanChoiceTile(symbol: "fork.knife", title: PlanBoardText.notNow, compact: true,
                           chosen: state.eating == nil) { state.eating = nil }
            Text(PlanBoardText.eatingNote).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }
}

/// Chips that wrap onto as many lines as they need.
struct PlanFlowChips<Item: Hashable>: View {
    let items: [Item]
    let title: (Item) -> String
    let chosen: (Item) -> Bool
    let action: (Item) -> Void

    var body: some View {
        PlanFlowLayout(spacing: NoopMetrics.space2) {
            ForEach(items, id: \.self) { item in
                let on = chosen(item)
                Button { action(item) } label: {
                    Text(title(item))
                        .font(StrandFont.subhead.weight(.medium))
                        .padding(.horizontal, NoopMetrics.space3).frame(minHeight: 36)
                        .foregroundStyle(on ? .white : StrandPalette.textPrimary)
                        .background(on ? TrainingMuscleMapAppearance.accent : StrandPalette.surfaceRaised, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct PlanFlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += line + spacing; line = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

private extension View {
    @ViewBuilder func sensoryFeedbackCompat(_ trigger: Bool) -> some View {
        if #available(iOS 17.0, macOS 14.0, *) {
            sensoryFeedback(.selection, trigger: trigger)
        } else {
            self
        }
    }
}

// MARK: - The board

/// The plan as a board: one column per training day, an exercise card for each movement with why it is there.
/// Tapping a card offers other exercises for the same movement; the one picked stays through every later change.
struct PlanBoardView: View {
    @ObservedObject var state: PlanBuilderState
    @ObservedObject var model: TrainingHubModel
    @AppStorage(TrainingDetailMode.settingKey) private var modeRaw = ""
    @State private var lever: PlanIntake.Lever?
    @State private var swapping: SwapRequest?

    struct SwapRequest: Identifiable {
        let entry: RoutineExercise
        var id: UUID { entry.id }
    }

    private var detailed: Bool { (TrainingDetailMode(rawValue: modeRaw) ?? .detailed) == .detailed }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space5) {
            levers
            if let draft = state.draft, !draft.routines.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: NoopMetrics.space3) {
                        ForEach(orderedDays(draft), id: \.routine.id) { day in
                            column(day.weekday, day.routine, draft: draft)
                        }
                    }
                    .padding(.horizontal, NoopMetrics.space4)
                    .scrollTargetLayoutCompat()
                }
                .scrollTargetBehaviorCompat()
            } else if state.draft != nil {
                Text(PlanBoardText.noPlan).font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.statusWarningForeground)
                    .padding(.horizontal, NoopMetrics.space4)
            }
        }
        .sheet(item: $lever) { lever in
            NavigationStack {
                ScrollView { PlanLeverEditor(lever: lever, state: state).padding(NoopMetrics.space5) }
                    .forgeScreenBackground()
                    .navigationTitle(PlanBoardText.leverTitle(lever))
                    .toolbar { ToolbarItem(placement: .confirmationAction) {
                        Button(TrainingFlagshipText.markDone) { self.lever = nil } } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $swapping) { request in
            PlanBoardSwapSheet(entry: request.entry, state: state, model: model)
                .presentationDetents([.medium, .large])
        }
    }

    /// The levers as chips, each showing its current answer. Simple shows the five everyone needs, Detailed every
    /// question the old builder asked.
    private var levers: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: NoopMetrics.space2) {
                ForEach(PlanIntake.levers(detailed: detailed), id: \.self) { lever in
                    Button { self.lever = lever } label: {
                        Label(PlanBoardView.leverValue(lever, state), systemImage: PlanBoardText.symbol(lever))
                            .font(StrandFont.subhead.weight(.semibold))
                            .padding(.horizontal, NoopMetrics.space3).frame(minHeight: 36)
                            .foregroundStyle(StrandPalette.textPrimary)
                            .background(StrandPalette.surfaceRaised, in: Capsule())
                            .contentTransition(.numericText())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, NoopMetrics.space4)
        }
    }

    private struct Day { let weekday: TrainingWeekday; let routine: TrainingRoutine }

    private func orderedDays(_ draft: PlanDraft) -> [Day] {
        let byId = Dictionary(draft.routines.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return draft.program.schedule.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { day in
            (draft.program.schedule[day] ?? []).compactMap { byId[$0].map { Day(weekday: day, routine: $0) } }
        }
    }

    private func column(_ day: TrainingWeekday, _ routine: TrainingRoutine, draft: PlanDraft) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: NoopMetrics.spaceHalf) {
                    Text(TrainingFlagshipText.weekdayName(day).uppercased())
                        .font(StrandFont.caption.weight(.semibold)).tracking(1.2)
                        .foregroundStyle(TrainingMuscleMapAppearance.accent)
                    Text(PlanBoardText.session(routine.title)).font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(PlanBoardText.minutes(SessionEstimate.minutes(routine)))
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                }
                Spacer(minLength: NoopMetrics.space2)
                TrainingMusclePicture(values: TrainingMuscleProjection.routine(routine, exercises: model.exerciseById),
                                      showsBack: true, height: CoachPictureSize.small)
            }
            ForEach(routine.exercises) { entry in
                exerciseCard(entry, reason: draft.reasons[entry.id])
                    .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity),
                                            removal: .opacity))
            }
        }
        .padding(NoopMetrics.space4)
        .frame(width: 290, alignment: .topLeading)
        .background(StrandPalette.surfaceRaised.opacity(0.6), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func exerciseCard(_ entry: RoutineExercise, reason: PlanReason?) -> some View {
        Button { swapping = SwapRequest(entry: entry) } label: {
            HStack(spacing: NoopMetrics.space3) {
                if let exercise = model.exerciseById[entry.exerciseId] {
                    TrainingExercisePicture(exercise: exercise)
                }
                VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                    Text(model.exerciseById[entry.exerciseId]?.title ?? entry.exerciseId)
                        .font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(PlanBoardText.sets(entry))
                        .font(StrandFont.caption.monospacedDigit()).foregroundStyle(StrandPalette.textSecondary)
                    if let reason {
                        Label(PlanBoardText.reason(reason), systemImage: PlanBoardText.symbol(reason))
                            .font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(TrainingMuscleMapAppearance.accent)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
            .padding(NoopMetrics.space3)
            .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(PlanBoardText.swapHint)
    }
}

/// One lever, opened from its chip on the board: the same controls as its card, plus the Detailed questions.
struct PlanLeverEditor: View {
    let lever: PlanIntake.Lever
    @ObservedObject var state: PlanBuilderState

    var body: some View {
        switch lever {
        case .days, .minutes: PlanWeekChoices(state: state)
        case .goal: PlanGoalChoices(state: state)
        case .place: PlanPlaceChoices(state: state)
        case .body: PlanBodyChoices(state: state)
        case .experience:
            Picker(PlanBoardText.leverTitle(.experience), selection: $state.experience) {
                Text("New to this").tag(TrainingExperience.beginner)
                Text("A while").tag(TrainingExperience.intermediate)
                Text("Years").tag(TrainingExperience.advanced)
            }
            .pickerStyle(.segmented)
        case .emphasis:
            VStack(spacing: NoopMetrics.space3) {
                ForEach(TrainingEmphasis.allCases, id: \.self) { e in
                    PlanChoiceTile(symbol: "scope", title: PlanBoardText.emphasis(e),
                                   chosen: state.emphasis == e) { state.emphasis = e }
                }
                Text("A lean adds to the plan rather than taking anything out.")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
        case .block:
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Toggle("Run for a set number of weeks", isOn: Binding(
                    get: { state.blockWeeks != nil }, set: { state.blockWeeks = $0 ? 8 : nil }))
                if let weeks = state.blockWeeks {
                    Stepper("\(weeks) weeks, the last one lighter", value: Binding(
                        get: { weeks }, set: { state.blockWeeks = $0 }), in: 4...16)
                }
            }
        case .weightStep:
            Stepper(PlanBoardText.weightStep(state.weightStepKg), value: $state.weightStepKg, in: 0.5...5, step: 0.5)
        case .ifThen:
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Picker("When", selection: $state.cue) {
                    Text("Not yet").tag(PlanIntent.Cue?.none)
                    ForEach(PlanIntent.Cue.allCases, id: \.self) { Text(PlanIntentText.cue($0)).tag(PlanIntent.Cue?.some($0)) }
                }
                if let sentence = PlanIntentText.ifThen(state.intent) {
                    Label(sentence, systemImage: "calendar.badge.clock").font(StrandFont.subhead.weight(.semibold))
                }
                Text(PlanIntentText.ifThenNote).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
        case .date:
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Toggle("By a date", isOn: Binding(
                    get: { state.dueDate != nil },
                    set: { state.dueDate = $0 ? (Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()) : nil }))
                if let due = state.dueDate {
                    DatePicker("Date", selection: Binding(get: { due }, set: { state.dueDate = $0 }),
                               in: Date()..., displayedComponents: .date)
                    Toggle("The date matters to me", isOn: $state.important)
                }
                Text("A long-term goal keeps a calm pace. A date that matters makes the plan say more often how it is going.")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }
}

/// Other exercises for the same movement, from the swap rule the logger already uses; the one picked is kept.
struct PlanBoardSwapSheet: View {
    let entry: RoutineExercise
    @ObservedObject var state: PlanBuilderState
    @ObservedObject var model: TrainingHubModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let current = model.exerciseById[entry.exerciseId] {
                    Section {
                        Button {
                            state.choose(current.id, for: entry)
                            dismiss()
                        } label: { row(current, chosen: true) }
                    } footer: { Text(PlanBoardText.keepNote) }
                    Section(PlanBoardText.otherExercises) {
                        ForEach(ExerciseSwap.suggestions(for: current, library: model.exercises,
                                                         equipment: state.equipment, limit: 8)) { option in
                            Button {
                                state.choose(option.id, for: entry)
                                dismiss()
                            } label: { row(option, chosen: false) }
                        }
                    }
                }
            }
            .forgeListBackground()
            .navigationTitle(PlanBoardText.swapTitle)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button(TrainingFlagshipText.cancel) { dismiss() } } }
        }
    }

    private func row(_ exercise: TrainingExercise, chosen: Bool) -> some View {
        HStack(spacing: NoopMetrics.space3) {
            TrainingExercisePicture(exercise: exercise)
            Text(exercise.title).font(StrandFont.subhead.weight(.medium)).foregroundStyle(StrandPalette.textPrimary)
            Spacer()
            if chosen { Image(systemName: "pin.fill").foregroundStyle(TrainingMuscleMapAppearance.accent) }
        }
    }
}

private extension View {
    @ViewBuilder func scrollTargetLayoutCompat() -> some View {
        if #available(iOS 17.0, macOS 14.0, *) { scrollTargetLayout() } else { self }
    }
    @ViewBuilder func scrollTargetBehaviorCompat() -> some View {
        if #available(iOS 17.0, macOS 14.0, *) { scrollTargetBehavior(.viewAligned) } else { self }
    }
}

extension PlanIntake.Lever: Identifiable { public var id: String { rawValue } }

extension PlanBoardView {
    /// A lever's chip: its current answer in words.
    static func leverValue(_ lever: PlanIntake.Lever, _ s: PlanBuilderState) -> String {
        switch lever {
        case .days: return PlanBoardText.daysAWeek(s.daysPerWeek)
        case .minutes: return PlanBoardText.minutes(s.minutes)
        case .goal: return PlanIntentText.goal(s.goal)
        case .place: return s.place.map(PlanBoardText.placeTitle) ?? PlanBoardText.myEquipment
        case .body:
            let n = s.focus.count + s.spare.count
            return n == 0 ? PlanBoardText.bodyLever : PlanBoardText.bodyMarked(n)
        case .experience: return PlanBoardText.experience(s.experience)
        case .emphasis: return PlanBoardText.emphasis(s.emphasis)
        case .block: return s.blockWeeks.map(PlanBoardText.weeks) ?? PlanBoardText.noEnd
        case .weightStep: return PlanBoardText.weightStep(s.weightStepKg)
        case .ifThen: return s.cue.map(PlanIntentText.cue) ?? PlanBoardText.whenLever
        case .date: return s.dueDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? PlanBoardText.noDate
        }
    }
}
