#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining
import StrandCore

// "Build it yourself" (ui-brief.md §2): five cards, one question each, a progress line on top. Goals in order, the
// week, place and body, then the three strategies side by side with the forecast of the chosen one, and last the
// first week as it will stand with what the engine adjusted. Start takes the plan up; Save keeps it as a draft.
// Nothing is solved before the strategy card, so the earlier cards stay instant.
//
// Analysis migration required: no.

struct StudioBuilderView: View {
    @ObservedObject var studio: StudioController
    let limits: PlanLimits
    /// A proven system to start from: its goals, week and model fill the cards, and the path opens on the week.
    var system: StudioSystem? = nil
    var onFinished: () -> Void = {}
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Card: Int, CaseIterable { case goals, week, body, strategy, review }

    @State private var card = Card.goals
    @State private var goals = StudioGoalStack([])
    @State private var availability = StudioAvailability(days: [
        .init(weekday: .monday, minutes: 45), .init(weekday: .wednesday, minutes: 45), .init(weekday: .saturday, minutes: 60),
    ])
    @State private var setup = StudioSetup()
    @State private var editing: StudioGoal?
    @State private var editingFixed = false
    @State private var chosen = StudioStrategy.Kind.balanced
    /// Set once the wearer picks a way in the comparison; until then a new solve starts on the suggestion.
    @State private var pickedByHand = false
    @State private var comparing = false
    @State private var checked: (plan: StudioPlan, findings: [StudioFinding])?
    @State private var saving = false
    @State private var periodization = StudioPeriodization.automatic
    @State private var openEndedWeeks = 12
    /// Busy times from the device calendar, read only while the week card's switch is on.
    @State private var busy: [String: [ClosedRange<Int>]] = [:]
    /// Read once when the builder opens: the nutrition card shows only while no eating plan exists, and says when a
    /// weight is missing for one.
    @State private var hasEatingPlan = true
    @State private var hasWeight = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(card.rawValue + 1), total: Double(Card.allCases.count))
                    .tint(ForgeColor.tabTint(.training))
                    .padding(.horizontal, 16).padding(.top, 4)
                    .accessibilityLabel(Text(String(localized: "Step \(card.rawValue + 1) of \(Card.allCases.count)")))
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(title).font(ForgeFont.headerTitle).foregroundStyle(ForgeColor.text)
                            .accessibilityAddTraits(.isHeader)
                        content
                    }
                    .padding(16)
                }
                // Each card starts at its top: one scroll view per card, not one carried across them.
                .id(card)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                                  removal: .opacity))
                footer
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } }
                if card == .review {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(localized: "Save draft")) { Task { await finish(activate: false) } }
                            .disabled(saving)
                    }
                }
            }
            .sheet(item: $editing) { goal in
                StudioGoalDetailSheet(goal: goal, exercises: studio.exercises,
                                      played: Set(availability.sportSessions(goal.id).map(\.weekday)),
                                      playedMinutes: availability.sportSessions(goal.id).first?.minutes
                                          ?? StudioAvailability.defaultSportMinutes) { saved, days, minutes in
                    goals.replace(saved)
                    if saved.kind == .sport {
                        availability.setSportDays(days, minutes: minutes,
                                                  title: StudioSportText.name(saved.sport ?? .other), goalId: saved.id)
                    }
                }
            }
            .sheet(isPresented: $editingFixed) {
                StudioFixedSessionsSheet(availability: $availability)
            }
            // A sport goal taken off the stack takes its played days with it.
            .onChange(of: goals.goals.map(\.id)) { _, ids in
                for session in availability.fixed where session.id.hasPrefix("sport-") {
                    if !ids.contains(where: { session.id.hasPrefix("sport-\($0)-") }) {
                        availability.fixed.removeAll { $0.id == session.id }
                    }
                }
            }
            .onAppear {
                setup.experience = studio.profile.experience
                if let system, goals.goals.isEmpty {
                    goals = system.goalStack(startDay: startDay)
                    availability = system.availability
                    periodization = system.periodization
                    openEndedWeeks = system.openEndedWeeks
                    // The running the system presumes, as a stated start the wearer sees and can change; recorded
                    // runs still win in the engine.
                    if setup.statedLongestRunMinutes == nil {
                        setup.statedLongestRunMinutes = system.presumedLongestRunMinutes
                    }
                    if setup.statedWeeklyRunMinutes == nil {
                        setup.statedWeeklyRunMinutes = system.presumedWeeklyRunMinutes
                    }
                    card = .week
                }
            }
            .task {
                hasEatingPlan = DietPlan.decode(UserDefaults.standard.string(forKey: DietPlan.storageKey)) != nil
                hasWeight = await repo.latestWeightKg() != nil
            }
            .onChange(of: chosen) { _, kind in
                if let plan = studio.candidates.first(where: { $0.strategy == kind })?.plan { studio.simulate(plan) }
            }
        }
    }

    private var title: String {
        switch card {
        case .goals: return String(localized: "What do you train for?")
        case .week: return String(localized: "Your week")
        case .body: return String(localized: "Where and how")
        case .strategy: return String(localized: "Three ways to get there")
        case .review: return String(localized: "Your first week")
        }
    }

    @ViewBuilder private var content: some View {
        switch card {
        case .goals:
            Text(String(localized: "Pick what matters, then drag to put the most important first. The first goal leads; the others are kept going."))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            StudioGoalStackView(stack: $goals, onDetails: { editing = $0 })
            strengthOffer
        case .week:
            StudioWeekCard(availability: $availability, onAddFixed: { editingFixed = true })
        case .body:
            bodyCard
        case .strategy:
            strategyCard
        case .review:
            reviewCard
        }
    }

    // MARK: Place and body

    /// A running goal with no recorded runs to start from: the plan asks where the wearer stands instead of starting
    /// every runner at the twenty-minute floor. Recorded runs always win (`StudioSetup.effectiveProfile`).
    private var needsRunningStart: Bool {
        StudioSetup.needsStatedRunning(studio.profile)
            && goals.goals.contains { $0.isEndurance && ($0.family ?? .running) == .running }
    }

    private var runningStart: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Your running now")).font(ForgeFont.section)
            Text(String(localized: "There are no runs of yours here yet. Say where you stand and the plan starts there; recorded runs take over as soon as there are some."))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 8)
            HStack {
                Text(String(localized: "Longest recent run"))
                Spacer()
                Picker(String(localized: "Longest recent run"), selection: $setup.statedLongestRunMinutes) {
                    Text(String(localized: "Not sure")).tag(Int?.none)
                    ForEach([20, 30, 45, 60, 75, 90, 120], id: \.self) { m in
                        Text(String(localized: "\(m) min")).tag(Int?.some(m))
                    }
                }
                .pickerStyle(.menu)
                .tint(ForgeColor.tabTint(.training))
            }
            .padding(.vertical, 4)
            Divider()
            HStack {
                Text(String(localized: "Running in a usual week"))
                Spacer()
                Picker(String(localized: "Running in a usual week"), selection: $setup.statedWeeklyRunMinutes) {
                    Text(String(localized: "None yet")).tag(Int?.none)
                    ForEach([30, 60, 90, 120, 180, 240, 300], id: \.self) { m in
                        Text(Duration.seconds(m * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                            .tag(Int?.some(m))
                    }
                }
                .pickerStyle(.menu)
                .tint(ForgeColor.tabTint(.training))
            }
            .padding(.vertical, 4)
        }
        .forgeCard()
    }

    private var bodyCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Where you train")).font(ForgeFont.section)
                Picker(String(localized: "Where you train"), selection: $setup.place) {
                    Text(String(localized: "Gym")).tag(PlanIntent.Place.gym)
                    Text(String(localized: "Home")).tag(PlanIntent.Place.home)
                    Text(String(localized: "Outside")).tag(PlanIntent.Place.outside)
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Experience")).font(ForgeFont.section)
                Picker(String(localized: "Experience"), selection: $setup.experience) {
                    Text(String(localized: "New")).tag(TrainingExperience.beginner)
                    Text(String(localized: "Some years")).tag(TrainingExperience.intermediate)
                    Text(String(localized: "Many years")).tag(TrainingExperience.advanced)
                }
                .pickerStyle(.segmented)
                if let system, Self.rank(setup.experience) < Self.rank(system.experience) {
                    Text(String(localized: "This system is made for more experience. The plan starts where you are and grows from there."))
                        .font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if needsRunningStart { runningStart }
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "Spare these")).font(ForgeFont.section).padding(.bottom, 8)
                ForEach(BodyCare.Part.allCases, id: \.self) { part in
                    Toggle(TrainingFlagshipText.part(part), isOn: spare(part))
                        .padding(.vertical, 6)
                }
            }
            .forgeCard()
            if setup.trainsStrength(goals) {
                StudioStrengthPrefsCard(prefs: Binding(get: { setup.strength ?? recommendedStrength },
                                                       set: { setup.strength = $0 }),
                                        recommended: recommendedStrength, detailed: setup.detailed)
            }
            healthAndFood
            if !hasEatingPlan {
                StudioEatingCard(eating: $setup.eating, suggested: StudioSetup.suggestedEating(goals), hasWeight: hasWeight)
            }
            Toggle(isOn: $setup.detailed) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Detailed sessions"))
                    Text(String(localized: "Paces, zones and reps in reserve instead of plain words."))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .forgeCard()
        }
    }

    /// What the plan already respects from the rest of the app: the health limits of the safety layer and, with a
    /// weight goal, what food does and training does not. Read only; the limits are changed where they are set.
    private var healthAndFood: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Health and food")).font(ForgeFont.section)
            ForgeGroup {
                healthLine(symbol: "heart.text.square.fill", tint: ForgeColor.charge, text: healthText)
                if goals.goals.contains(where: { $0.kind == .weightLoss }) {
                    ForgeRowDivider(inset: 56)
                    healthLine(symbol: "fork.knife", tint: ForgeColor.food,
                               text: setup.strengthDose(goals)
                                   ? String(localized: "Weight comes off mostly through food. The plan keeps strength work in, so what you lose is fat rather than muscle.")
                                   : String(localized: "Weight comes off mostly through food. Strength work would help keep muscle while you lose; you can add it any time."))
                }
            }
        }
    }

    /// The one offer of strength work when no goal asks for it (S23): a plain question, two answers, no default, so
    /// strength is neither planned nor left out without the wearer's word.
    @ViewBuilder private var strengthOffer: some View {
        if StudioSetup.offersStrength(goals) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    ForgeSymbolTile(symbol: "dumbbell.fill", tint: StudioKind.tint(.strength), size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "Two short strength sessions as well?"))
                            .font(.system(.callout, weight: .semibold))
                            .foregroundStyle(ForgeColor.text)
                        Text(String(localized: "Twice a week keeps muscles and bones strong and helps your endurance too. Without it, the plan stays endurance only."))
                            .font(ForgeFont.caption)
                            .foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { offerAnswers }
                    VStack(spacing: 8) { offerAnswers }
                }
            }
            .forgeCard()
            .transition(.opacity)
        }
    }

    @ViewBuilder private var offerAnswers: some View {
        offerAnswer(String(localized: "Yes, add them"), value: true)
        offerAnswer(String(localized: "No, endurance only"), value: false)
    }

    private func offerAnswer(_ title: String, value: Bool) -> some View {
        let picked = setup.addsStrength == value
        return Button { setup.addsStrength = value } label: {
            Text(title)
                .font(.system(.callout, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(picked ? ForgeColor.onAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.tabTint(.training) : ForgeColor.fill))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: picked)
    }

    private static func rank(_ experience: TrainingExperience) -> Int {
        TrainingExperience.allCases.firstIndex(of: experience) ?? 0
    }

    private var healthText: String {
        var parts: [String] = []
        if limits.holdWeights { parts.append(String(localized: "Weights stay where they are for now.")) }
        if limits.noMaxStrength { parts.append(String(localized: "No very heavy sets.")) }
        if limits.clearance { parts.append(String(localized: "Ask your doctor before you start.")) }
        return parts.isEmpty
            ? String(localized: "Nothing in your health settings holds the plan back.")
            : parts.joined(separator: " ")
    }

    private func healthLine(symbol: String, tint: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ForgeSymbolTile(symbol: symbol, tint: tint, size: 28)
            Text(text).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }

    private func spare(_ part: BodyCare.Part) -> Binding<Bool> {
        Binding { setup.spare.contains(part) } set: { on in
            if on { setup.spare.insert(part) } else { setup.spare.remove(part) }
        }
    }

    // MARK: Strategies

    @ViewBuilder private var strategyCard: some View {
        if studio.solving {
            VStack(spacing: 12) {
                ProgressView()
                Text(String(localized: "Weighing your goals against your week…"))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 240)
        } else if studio.candidates.isEmpty {
            Text(limits.stop
                 ? String(localized: "Your health settings ask to hold off training for now, so no plan is built.")
                 : String(localized: "No plan fits yet. Add a goal or a day."))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
        } else {
            if let candidate = studio.candidates.first(where: { $0.strategy == chosen }) {
                StudioStrategyHero(goals: goals.goals, candidate: candidate,
                                   recommended: chosen == PlanSolver.recommended(studio.candidates, goals: goals))
            }
            if studio.candidates.count > 1 {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { comparing.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Text(String(localized: "Compare three ways"))
                            .font(.system(.subheadline, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(.footnote, weight: .semibold))
                            .rotationEffect(.degrees(comparing ? 180 : 0))
                    }
                    .foregroundStyle(ForgeColor.text)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(comparing ? .isSelected : [])
            }
            if comparing {
                StudioStrategyGrid(goals: goals.goals, candidates: studio.candidates,
                                   chosen: Binding(get: { chosen }, set: { chosen = $0; pickedByHand = true }),
                                   ageLess: Dictionary(studio.candidates.compactMap { c in
                                       studio.ageLess(c.plan).map { (c.strategy, $0) } }, uniquingKeysWith: { a, _ in a }))
                if studio.ageLessStart != nil {
                    Text(StudioAgeLessText.footnote)
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let candidate = studio.candidates.first(where: { $0.strategy == chosen }) {
                ForEach(candidate.conflicts, id: \.self) { conflict in
                    Label(StudioConflictText.sentence(conflict, goals: goals.goals), systemImage: "arrow.left.arrow.right")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if let forecast = studio.forecast {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "How fresh you are likely to be")).font(ForgeFont.section)
                        StudioForecastChart(forecast: forecast, eventDay: goals.anchorEvent(today: studio.today)?.dueDay)
                            .frame(height: 200)
                    }
                    .forgeCard()
                }
            }
        }
    }

    // MARK: Review

    @ViewBuilder private var reviewCard: some View {
        if let checked {
            let plan = checked.plan
            let start = plan.weekStart(0)
            StudioWeekBoard(days: (0..<7).map { offset in
                                let day = StudioDay.add(start, offset)
                                return (day, plan.datedWeek(0).filter { $0.day == day }.map(\.session))
                            },
                            canMove: { _, _ in false },
                            exerciseName: studio.exerciseName,
                            today: studio.today)
            let repaired = checked.findings.filter { $0.severity == .repaired || $0.severity == .notice }
            if !repaired.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "Adjusted for you")).font(ForgeFont.section)
                    ForEach(Array(repaired.prefix(5).enumerated()), id: \.offset) { _, f in
                        Text(StudioFindingText.sentence(f, goals: goals.goals))
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .forgeCard()
            }
            NavigationLink {
                StudioAuditView(plan: plan, audit: studio.audit(plan, limits: limits), experience: studio.profile.experience)
            } label: {
                Label(String(localized: "Check the whole plan"), systemImage: "checklist")
                    .font(.system(.callout, weight: .semibold))
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            if card != .goals {
                Button { go(-1) } label: {
                    Text(String(localized: "Back")).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
            }
            if card == .review {
                // While saving the buttons keep their colour and only stop taking taps: a faded bar reads as
                // broken, a spinner on the chosen button says the plan is being written.
                Button { Task { await finish(activate: true) } } label: {
                    ZStack {
                        Text(String(localized: "Start plan")).opacity(saving ? 0 : 1)
                        if saving { ProgressView().tint(ForgeColor.onTrainingAccent) }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(ForgeColor.tabTint(.training))
                .modifier(StudioProminentText())
                .allowsHitTesting(!saving)
            } else {
                // Drawn by hand: the system's disabled prominent button faded its word to almost nothing.
                Button { go(1) } label: {
                    Text(String(localized: "Next"))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(canAdvance ? ForgeColor.onTrainingAccent : ForgeColor.secondary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(canAdvance ? ForgeColor.tabTint(.training) : ForgeColor.fill))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canAdvance)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
        .sensoryFeedback(.impact(weight: .light), trigger: card)
    }

    private var canAdvance: Bool {
        switch card {
        // The strength offer is answered once, yes or no, before the plan is built (S23).
        case .goals: return !goals.isEmpty && (!StudioSetup.offersStrength(goals) || setup.addsStrength != nil)
        case .week: return availability.days.contains { $0.minutes > 0 }
        case .strategy: return studio.candidates.contains { $0.strategy == chosen }
        default: return true
        }
    }

    private func go(_ step: Int) {
        guard let next = Card(rawValue: card.rawValue + step) else { return }
        withAnimation(reduceMotion ? nil : .snappy) { card = next }
        switch next {
        case .strategy: Task { await solve() }
        case .review: review()
        default: break
        }
    }

    // MARK: Engine

    private var request: StudioRequest {
        var s = setup
        let place: EquipmentProfiles.Place = s.place == .gym ? .gym : (s.place == .home ? .home : .away)
        let saved = EquipmentProfiles.decode(UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey))
        s.equipment = saved.equipment(place) ?? (s.place == .gym ? [] : ["bodyweight"])
        // What the strength card shows is what the engine plans: the recommendation until the wearer changes it.
        if s.strength == nil, s.trainsStrength(goals) { s.strength = recommendedStrength }
        // Kinds the wearer said felt good lead goals without a sport of their own (round-2 plan B.2.2).
        if s.preferredFamilies == nil, !studio.feedback.preferred.isEmpty { s.preferredFamilies = studio.feedback.preferred }
        var r = StudioRequest(goals: goals, availability: availability, setup: s, periodization: periodization,
                              profile: studio.profile, limits: limits, startDay: startDay, today: studio.today,
                              busy: availability.usesCalendar ? busy : [:], openEndedWeeks: openEndedWeeks)
        // A joint report holds an exercise out of this solve for 14 days, as in the old planner.
        r.held = ExerciseSwap.held(ExerciseSwap.decode(UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)),
                                   today: studio.today)
        return r
    }

    /// The coach's suggestion for how strength is trained, from the place, the experience and the week.
    private var recommendedStrength: StudioStrengthPrefs {
        StudioStrengthPrefs.recommended(goals: goals, experience: setup.experience, place: setup.place,
                                        availability: availability)
    }

    /// The plan's first day: today when the week starts today, else the next week's first day.
    private var startDay: String {
        let today = studio.today
        let thisWeek = PlannedWeek.weekStart(containing: today, weekStart: .stored())
        return thisWeek == today ? today : StudioDay.add(thisWeek, 7)
    }

    private func solve() async {
        if availability.usesCalendar {
            if let read = await StudioCalendar.busy(from: startDay, days: 28) {
                busy = read
            } else {
                // Access refused: the switch goes back off, so the card never claims a calendar it cannot read.
                availability.usesCalendar = false
                busy = [:]
            }
        }
        await studio.solve(request)
        if !pickedByHand, let suggested = PlanSolver.recommended(studio.candidates, goals: goals) {
            chosen = suggested
        } else if !studio.candidates.contains(where: { $0.strategy == chosen }), let first = studio.candidates.first {
            chosen = first.strategy
        }
        if let plan = studio.candidates.first(where: { $0.strategy == chosen })?.plan { studio.simulate(plan) }
    }

    private func review() {
        guard let plan = studio.candidates.first(where: { $0.strategy == chosen })?.plan else { return }
        checked = studio.validated(plan, limits: limits)
    }

    private func finish(activate: Bool) async {
        guard var plan = checked?.plan else { return }
        if system != nil { plan.origin = .template }
        saving = true
        defer { saving = false }
        if activate { await studio.activate(plan, repo: repo) } else { await studio.saveDraft(plan, repo: repo) }
        onFinished()
        dismiss()
    }
}
#endif
