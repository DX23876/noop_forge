import SwiftUI
import StrandCore
import StrandDesign
import StrandAnalytics

/// Creating weekly and monthly goals (design §8.2, Q14).
///
/// The very first goal is set up step by step: period, what, how much, fine-tuning, preview. After that,
/// "+" opens a list of suggestions with the wearer's own recommended values, where one tap adds a goal;
/// "Customize" leads into the step-by-step path with the choice pre-filled. Start packs add two or three
/// goals at once. Everything here is arithmetic on the wearer's data and works without the coach.
struct PeriodGoalSetupView: View {
    var initialPeriod: PeriodGoal.Period?

    @EnvironmentObject private var repo: Repository
    @ObservedObject private var store = PeriodGoalStore.shared
    @ObservedObject private var tracking = GoalTrackingStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var inputs: PeriodGoalInputs?
    @State private var guided = false
    @State private var period: PeriodGoal.Period = .week
    @State private var preset: PeriodMetric?
    @State private var addedIds: Set<String> = []
    @FollowsSettings(GoalPrefs.periodLimitKey) private var followed
    @AppStorage(AppleInspiredColorsPrefs.enabledKey) private var appleColors = AppleInspiredColorsPrefs.defaultEnabled

    var body: some View {
        Group {
            if guided || store.goals.isEmpty {
                GuidedPeriodGoalSetup(initialPeriod: initialPeriod ?? period, preset: preset,
                                      inputs: inputs ?? tracking.periodInputs) { dismiss() }
            } else {
                quickList
            }
        }
        .task {
            if let initialPeriod { period = initialPeriod }
            inputs = await tracking.loadFullPeriodInputs(repo: repo)
        }
    }

    // MARK: - Quick list

    private var effectiveInputs: PeriodGoalInputs { inputs ?? tracking.periodInputs }

    private var quickList: some View {
        ScreenScaffold(title: "New goal", subtitle: "Suggestions from your own data. One tap adds one.",
                       topBackground: liquidScaffoldSky()) {
            Picker("Period", selection: $period) {
                Text("Weekly").tag(PeriodGoal.Period.week)
                Text("Monthly").tag(PeriodGoal.Period.month)
            }
            .pickerStyle(.segmented)

            NoopCard(padding: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Suggested for you").strandOverline()
                    if let limitLine {
                        Text(limitLine).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(suggestions, id: \.metric) { item in suggestionRow(item) }
                }
            }

            StartPacksView(period: period, inputs: effectiveInputs)

            Button { guided = true } label: {
                Label("Set up step by step", systemImage: "list.number")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.accent)
            }
            .buttonStyle(.plain)

            NavigationLink {
                LongTermGoalSetupView(onDone: { dismiss() }, dismissesItself: false)
            } label: {
                Label("A long-term goal instead", systemImage: "flag")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.accent)
            }
            .buttonStyle(.plain)
        }
    }

    private var limitLine: String? { GoalOffers.limitLine(store) }

    private var suggestions: [GoalOffers.Suggestion] {
        let now = Date()
        return GoalOffers.suggestions(for: period, inputs: effectiveInputs, periods: store, actions: GoalActionStore.shared.actions,
                                      longTerm: CoachGoalStore.shared.goals, today: Repository.localDayKey(now), now: now,
                                      calendar: TrainingPreferences.weekCalendar)
    }

    /// One suggestion: WHAT is measured as the title, the suggested target and the wearer's usual under
    /// it. Tapping the row opens the step-by-step setup with the metric chosen; the plus adds it as is.
    private func suggestionRow(_ item: GoalOffers.Suggestion) -> some View {
        let exists = item.existing != nil
        let key = "\(item.metric.rawValue)-\(period.rawValue)"
        let added = addedIds.contains(key)
        let identity = goalIdentityColor(item.metric, appleColors: appleColors)
        return HStack(spacing: 12) {
            Button {
                guard !exists else { return }
                preset = item.metric
                guided = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: item.metric.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(identity)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(identity.opacity(0.14)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                        Group {
                            if item.conflict != nil {
                                Label(item.line, systemImage: "exclamationmark.triangle")
                                    .foregroundStyle(StrandPalette.statusWarningForeground)
                            } else {
                                Text(item.line)
                            }
                        }
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(exists)
            .accessibilityHint(exists ? Text("") : Text("Customize"))
            if !exists, limitLine == nil || added {
                Button {
                    store.commit(item.goal, today: Repository.localDayKey(Date()))
                    addedIds.insert(key)
                    StrandHaptic.commit.play()
                    Task { await tracking.refresh(repo: repo) }
                } label: {
                    Image(systemName: added ? "checkmark.circle.fill" : "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(added ? StrandPalette.statusPositive : StrandPalette.accent)
                }
                .buttonStyle(.plain)
                .disabled(added)
                .accessibilityLabel(added ? Text("Added") : Text("Add \(GoalFormat.title(item.goal))"))
            }
        }
    }
}

// MARK: - Guided setup

struct GuidedPeriodGoalSetup: View {
    @FollowsSettings private var followed
    let initialPeriod: PeriodGoal.Period
    let preset: PeriodMetric?
    let inputs: PeriodGoalInputs
    let onDone: () -> Void

    @EnvironmentObject private var repo: Repository
    @ObservedObject private var store = PeriodGoalStore.shared
    @ObservedObject private var tracking = GoalTrackingStore.shared
    @ObservedObject private var longTerm = CoachGoalStore.shared
    /// The journal's entries a habit goal can count: active, not a feeling, not derived.
    @State private var habits: [JournalBook.Entry] = []

    private enum Step: Int, CaseIterable { case period, metric, amount, fineTune, preview }
    @State private var step: Step = .period
    @State private var draft = PeriodGoal(metric: .workouts, period: .week, target: 3)
    @State private var level: Int = 1          // 0 easy, 1 recommended, 2 ambitious, 3 own value
    @State private var sportText = ""
    @State private var typesSport = false
    /// The large number is a field while it is being typed.
    @State private var typing = false
    @State private var typed = ""
    private enum Field: Hashable { case target }
    @FocusState private var focus: Field?
    @AppStorage(AppleInspiredColorsPrefs.enabledKey) private var appleColors = AppleInspiredColorsPrefs.defaultEnabled
    @State private var restDays: Set<Int> = Set(TrainingPreferences.restWeekdays)
    @State private var onlyThisPeriod = false
    @State private var showLongTerm = false
    @State private var configured = false
    @State private var limitMessage: String?

    private var calendar: Calendar { TrainingPreferences.weekCalendar }

    var body: some View {
        ScreenScaffold(title: title, subtitle: subtitle, topBackground: liquidScaffoldSky()) {
            progressDots
            switch step {
            case .period:   periodStep
            case .metric:   metricStep
            case .amount:   amountStep
            case .fineTune: fineTuneStep
            case .preview:  previewStep
            }
            navigationButtons
        }
        .navigationDestination(isPresented: $showLongTerm) { LongTermGoalSetupView(onDone: onDone, dismissesItself: false) }
        .onAppear(perform: configure)
        .task { habits = await repo.journalHabitChoices() }
        .scrollDismissesKeyboard(.interactively)
    }

    private func configure() {
        guard !configured else { return }
        configured = true
        draft.period = initialPeriod
        if let preset {
            select(preset)
            step = .amount
        }
    }

    private var title: LocalizedStringKey {
        switch step {
        case .period:   return "What kind of goal?"
        case .metric:   return "What do you want to reach?"
        case .amount:   return "How much?"
        case .fineTune: return "Fine-tune"
        case .preview:  return "This is how it will look"
        }
    }

    private var subtitle: LocalizedStringKey? {
        switch step {
        case .period:   return "Weekly goals shape your week. Monthly goals give it room."
        case .metric:   return "Only what Forge can measure from your data."
        case .amount:   return "Read from your last weeks. The recommended level sits a little above your usual."
        case .fineTune: return "Optional. Skip it if you like."
        case .preview:  return "Exactly the row Today will show."
        }
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.rawValue) { s in
                Capsule().fill(s.rawValue <= step.rawValue ? StrandPalette.accent : StrandPalette.hairline)
                    .frame(height: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(step.rawValue + 1) of \(Step.allCases.count)"))
    }

    // MARK: Step 1

    private var periodStep: some View {
        VStack(spacing: 10) {
            bigChoice(icon: "calendar.badge.clock", title: "This week, every week",
                      detail: "Repeats every week until you change it.", selected: draft.period == .week) {
                setPeriod(.week)
                advance()
            }
            bigChoice(icon: "calendar", title: "This month, every month",
                      detail: "More room: a slow week can be made up.", selected: draft.period == .month) {
                setPeriod(.month)
                advance()
            }
            bigChoice(icon: "flag.checkered", title: "Long-term",
                      detail: "A target with a date: a race, a weight, a habit.", selected: false) {
                showLongTerm = true
            }
        }
    }

    /// Another period starts from its own recommendation: a week's target is no month's.
    private func setPeriod(_ period: PeriodGoal.Period) {
        guard period != draft.period else { return }
        draft.period = period
        draft.target = recommendation?.recommended.value ?? draft.metric.defaultTarget(for: period)
        level = recommendation == nil ? 3 : 1
    }

    private func bigChoice(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey, selected: Bool,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundStyle(StrandPalette.accent).frame(width: 34)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    Text(detail).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(StrandPalette.textTertiary).accessibilityHidden(true)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous)
                .fill(StrandPalette.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous)
                .strokeBorder(selected ? StrandPalette.accent : StrandPalette.hairline, lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Step 2

    private var metricStep: some View {
        let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]
        return VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(PeriodMetric.choices) { metric in metricTile(metric) }
            }
            if draft.metric == .habitDays { habitPicker }
        }
    }

    private func metricTile(_ metric: PeriodMetric) -> some View {
        // The minutes stand for all their kinds: there when one of them is, and opened on the first that is.
        let first = metric == .trainingMinutes ? availableMinuteKinds.first ?? metric : metric
        let availability = PeriodGoalTracker.availability(first, inputs: inputs, now: Date(), calendar: calendar)
        let available = availability == .available
        let selected = draft.metric == metric || (metric == .trainingMinutes && draft.metric.isMinuteKind)
        return Button {
            if !(selected && metric == .trainingMinutes) { select(first) }
            if metric != .habitDays { advance() }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: metric.icon).font(.title3)
                    .foregroundStyle(available ? goalIdentityColor(metric, appleColors: true) : StrandPalette.textTertiary)
                    .accessibilityHidden(true)
                Text(metric.label.localizedCatalogValue).font(StrandFont.subhead)
                    .foregroundStyle(available ? StrandPalette.textPrimary : StrandPalette.textTertiary)
                if case .unavailable(let reason) = availability {
                    Text(reason.localizedCatalogValue).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(metric.blurb.localizedCatalogValue).font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous)
                .fill(StrandPalette.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous)
                .strokeBorder(selected ? StrandPalette.accent : StrandPalette.hairline, lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityElement(children: .combine)
    }

    private var availableMinuteKinds: [PeriodMetric] {
        PeriodMetric.minuteKinds.filter {
            PeriodGoalTracker.availability($0, inputs: inputs, now: Date(), calendar: calendar) == .available
        }
    }

    /// Which minutes the goal adds up.
    private var minuteKindControl: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text("Which minutes count?").font(StrandFont.footnote).foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Picker("Which minutes count?", selection: Binding(get: { draft.metric }, set: { select($0) })) {
                    ForEach(availableMinuteKinds) { Text($0.label.localizedCatalogValue).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .noopTint(identity)
            }
            Text(draft.metric.blurb.localizedCatalogValue)
                .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var habitPicker: some View {
        NoopCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Which habit?").strandOverline()
                if habits.isEmpty {
                    Text("Your journal has no habits yet. Add one in Journal first.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                }
                Picker("Habit", selection: Binding(get: { draft.habitKey.map(JournalAnswers.stableKey) ?? "" },
                                                   set: { draft.habitKey = $0.isEmpty ? nil : $0 })) {
                    Text("Choose").tag("")
                    ForEach(habits) { item in Text(verbatim: item.name).tag(item.id) }
                }
                Picker("Goal", selection: $draft.habitWantsYes) {
                    Text("Do it").tag(true)
                    Text("Avoid it").tag(false)
                }
                .pickerStyle(.segmented)
                Text(draft.habitWantsYes ? "Counts days you log it with yes." : "Counts days you log it with no.")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    private func select(_ metric: PeriodMetric) {
        endTyping()
        draft.metric = metric
        draft.threshold = metric.defaultThreshold
        draft.sportFilter = metric == .distance ? ["Running"] : []
        draft.target = recommendation?.recommended.value ?? metric.defaultTarget(for: draft.period)
        level = recommendation == nil ? 3 : 1
    }

    // MARK: Step 3

    private var recommendation: PeriodRecommendation? {
        PeriodGoalTracker.recommendation(for: draft, inputs: inputs, now: Date(), calendar: calendar)
    }

    private var history: [Double] {
        PeriodGoalTracker.historyTotals(for: draft, inputs: inputs, now: Date(), calendar: calendar)
    }

    private var identity: Color { goalIdentityColor(draft.metric, appleColors: appleColors) }

    /// One question, one picture: the target large, the last weeks with the target as a line through them, the three levels, and below
    /// it what counts.
    private var amountStep: some View {
        let rec = recommendation, totals = history, metric = draft.metric
        return VStack(alignment: .leading, spacing: 16) {
            NoopCard(padding: 20) {
                VStack(spacing: 20) {
                    targetControl
                    if !totals.isEmpty { AmountHistory(values: totals, target: draft.target, usual: rec?.usual, metric: metric, period: draft.period, tint: identity) }
                    if let rec {
                        HStack(alignment: .top, spacing: 8) {
                            levelButton(0, "Easy", rec.easy)
                            levelButton(1, "Recommended", rec.recommended)
                            levelButton(2, "Ambitious", rec.ambitious)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Not enough history yet to recommend a value. After two \(draft.period == .week ? String(localized: "weeks") : String(localized: "months")) Forge will suggest one.")
                            .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            let kinds = metric.isMinuteKind && availableMinuteKinds.count > 1
            if kinds || metric.hasThreshold || metric.hasSportFilter {
                NoopCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        if kinds { minuteKindControl }
                        if metric.hasThreshold { thresholdControl }
                        if kinds, metric.hasSportFilter { Divider() }
                        if metric.hasSportFilter { sportControl }
                    }
                }
            }
            if let guideline = metric.guideline(for: draft.period) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "book.closed").foregroundStyle(StrandPalette.textSecondary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(guideline.text.localizedCatalogValue)
                            .font(StrandFont.footnote).foregroundStyle(StrandPalette.textPrimary)
                        Text(guideline.source).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    // Pieces of `targetControl`, because the older compiler that builds the release gives up on one expression this long.
    private var everyPeriod: String { draft.period == .week ? String(localized: "a week") : String(localized: "a month") }

    private var targetField: some View {
        let now = Text(GoalFormat.number(draft.target, draft.metric)).foregroundColor(StrandPalette.textTertiary)
        return TextField("Target value", text: $typed, prompt: now)
            .textFieldStyle(.plain).multilineTextAlignment(.center)
            #if os(iOS)
            .keyboardType(GoalFormat.takesDecimals(draft.metric) ? .decimalPad : .numberPad)
            #endif
            .focused($focus, equals: .target)
            .onSubmit { focus = nil }
            .onChange(of: typed) { takeTyped($0, final: false) }
            .onAppear { focus = .target }
            // On the field alone: on the row, the tap that opens it would close it again.
            .dismissesKeyboardOnTap($focus)
    }

    private var targetButton: some View {
        Button { typed = ""; typing = true } label: {
            Text(GoalFormat.number(draft.target, draft.metric)).contentTransition(.numericText()).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Target value"))
        .accessibilityValue(Text(GoalFormat.amount(draft.target, draft.metric)))
        .accessibilityAdjustableAction { nudge(up: $0 == .increment) }
    }

    /// The target with minus and plus beside it.
    private var targetControl: some View {
        let shown = GoalFormat.display(draft.target, draft.metric)
        return HStack(spacing: 12) {
            stepButton("minus", up: false).disabled(shown <= displayRange.lowerBound + 1e-6)
            VStack(spacing: 0) {
                Group { if typing { targetField } else { targetButton } }
                .font(StrandFont.rounded(56, weight: .bold)).monospacedDigit()
                .foregroundStyle(StrandPalette.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.5)
                Text("\(GoalFormat.unit(draft.metric, count: draft.target)) \(everyPeriod)")
                    .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            stepButton("plus", up: true).disabled(shown >= displayRange.upperBound - 1e-6)
        }
        .onChange(of: focus) { now in
            if now == nil { endTyping() }
        }
    }

    /// Takes the number as it stands and closes the field. First in everything else that changes the target or leaves the
    /// step: the field would otherwise write its number back over it, or leave with only the part typed so far.
    private func endTyping() {
        guard typing else { return }
        takeTyped(typed, final: true)
        typing = false
        focus = nil
    }

    /// The number as it is typed: the line in the chart follows as soon as it is a possible target; what lies outside is moved to the
    /// nearest possible one at the end.
    private func takeTyped(_ text: String, final: Bool) {
        guard let shown = GoalFormat.typed(text, draft.metric), final || displayRange.contains(shown) else { return }
        withAnimation(.snappy(duration: 0.2)) {
            draft.target = GoalFormat.stored(min(max(shown, displayRange.lowerBound), displayRange.upperBound), draft.metric)
            level = 3
        }
    }

    private func stepButton(_ symbol: String, up: Bool) -> some View {
        Button { nudge(up: up) } label: {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(identity)
                .frame(width: 52, height: 52)
                .background(Circle().fill(identity.opacity(0.15)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
        #if os(iOS)
        .buttonRepeatBehavior(.enabled)
        #endif
    }

    /// To the next round step above or below, in the unit shown.
    private func nudge(up: Bool) {
        endTyping()
        let step = draft.metric.step(for: draft.period), shown = GoalFormat.display(draft.target, draft.metric)
        let steps: Double = shown / step
        let whole: Double = up ? (steps + 1e-6).rounded(.down) + 1 : (steps - 1e-6).rounded(.up) - 1
        let next: Double = whole * step
        withAnimation(.snappy(duration: 0.2)) {
            draft.target = GoalFormat.stored(min(max(next, displayRange.lowerBound), displayRange.upperBound), draft.metric)
            level = 3
        }
        StrandHaptic.selection.play()
    }

    private var displayRange: ClosedRange<Double> {
        let r = draft.metric.range(for: draft.period)
        return GoalFormat.display(r.lowerBound, draft.metric)...GoalFormat.display(r.upperBound, draft.metric)
    }

    @ViewBuilder
    private var thresholdControl: some View {
        if draft.metric == .stepDays {
            Stepper(value: Binding(get: { draft.threshold ?? 8_000 }, set: { draft.threshold = $0; refreshLevels() }),
                    in: 2_000...30_000, step: 500) {
                Text("A day counts from \(Int(draft.threshold ?? 8_000).formatted()) steps").font(StrandFont.footnote)
            }
        } else {
            Stepper(value: Binding(get: { draft.threshold ?? 7 }, set: { draft.threshold = $0; refreshLevels() }),
                    in: 4...11, step: 0.5) {
                Text("A night counts from \((draft.threshold ?? 7).formatted(.number.precision(.fractionLength(0...1)))) h")
                    .font(StrandFont.footnote)
            }
        }
    }

    /// The sports trained lately and those chosen already.
    private var sportChoices: [String] {
        let recent = Array(Set(inputs.workouts.suffix(80).map(\.sport))).sorted().prefix(6)
        return Array(recent) + draft.sportFilter.filter { !recent.contains($0) }
    }

    private var sportControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Which sports count?").font(StrandFont.footnote).foregroundStyle(StrandPalette.textPrimary)
            ForgeFlowLayout(spacing: 8) {
                sportChip(String(localized: "All sports"), on: draft.sportFilter.isEmpty) { setSports([]) }
                ForEach(sportChoices, id: \.self) { sport in
                    let on = draft.sportFilter.contains(sport)
                    sportChip(WorkoutSource.localizedDisplaySport(sport), on: on) {
                        setSports(on ? draft.sportFilter.filter { $0 != sport } : draft.sportFilter + [sport])
                    }
                }
                sportChip(String(localized: "Other…"), on: false) { typesSport = true }
            }
            if typesSport {
                TextField("Sport, e.g. Running", text: $sportText).onSubmit(applySports).noopTint(identity)
            }
        }
    }

    private func sportChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            StrandHaptic.selection.play()
        } label: {
            Text(verbatim: title).font(StrandFont.footnote.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Capsule().fill(on ? identity.opacity(0.2) : StrandPalette.textTertiary.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func setSports(_ sports: [String]) {
        withAnimation(.snappy(duration: 0.2)) {
            draft.sportFilter = sports
            refreshLevels()
        }
    }

    private func applySports() {
        let typed = sportText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        setSports(draft.sportFilter + typed.filter { !draft.sportFilter.contains($0) })
        sportText = ""
        typesSport = false
    }

    private func refreshLevels() {
        guard let rec = recommendation, level < 3 else { return }
        draft.target = [rec.easy, rec.recommended, rec.ambitious][level].value
    }

    private func levelButton(_ index: Int, _ title: LocalizedStringKey, _ value: PeriodRecommendation.Level) -> some View {
        let selected = level == index
        return Button {
            endTyping()
            withAnimation(.snappy(duration: 0.2)) {
                level = index
                draft.target = value.value
            }
            StrandHaptic.selection.play()
        } label: {
            VStack(spacing: 4) {
                Text(title).font(StrandFont.caption).foregroundStyle(selected ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(GoalFormat.number(value.value, draft.metric)).font(StrandFont.headline).monospacedDigit()
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 12).padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous)
                .fill(selected ? identity.opacity(0.2) : StrandPalette.textTertiary.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(GoalFormat.amount(value.value, draft.metric)))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Step 4

    private var fineTuneStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draft.metric.usesRestDays {
                NoopCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your rest days").strandOverline()
                        RestDaysPicker(selection: $restDays)
                        Text("Training goals spread their pace over the other days. This applies to all of them; a single goal can differ in its details.")
                            .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            NoopCard(padding: 14) {
                Toggle(draft.period == .week ? "Only this week" : "Only this month", isOn: $onlyThisPeriod)
                    .font(StrandFont.footnote)
            }
            if !longTerm.activeGoals.isEmpty {
                NoopCard(padding: 14) {
                    Picker("Serves a long-term goal", selection: $draft.parentGoalId) {
                        Text("None").tag(UUID?.none)
                        ForEach(longTerm.activeGoals) { goal in
                            Text(goal.title.isEmpty ? goal.kind.label.localizedCatalogValue : goal.title).tag(Optional(goal.id))
                        }
                    }
                    .font(StrandFont.footnote)
                }
            }
        }
    }

    // MARK: Step 5

    private var previewSnapshot: PeriodGoalSnapshot? {
        var goal = finalDraft
        goal.targetHistory = [.init(fromDay: Repository.localDayKey(Date()), target: goal.target)]
        return PeriodGoalTracker.snapshots(goals: [goal], inputs: inputs, parents: longTerm.goals, frozen: [],
                                           corrections: [], now: Date(), calendar: calendar).first
    }

    private var finalDraft: PeriodGoal {
        var goal = draft
        goal.oneOffPeriodStart = onlyThisPeriod
            ? PeriodGoalTracker.periodDays(goal.period, containing: Repository.localDayKey(Date()), calendar: calendar).first
            : nil
        return goal
    }

    private var previewStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let snapshot = previewSnapshot {
                NoopCard(padding: 14) { PeriodGoalRow(snapshot: snapshot) }
            }
            if let warning = volumeWarning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.statusWarningForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(GoalConflicts.notes(adding: finalDraft, actions: GoalActionStore.shared.actions,
                                        period: store.goals, longTerm: longTerm.goals,
                                        today: Repository.localDayKey(Date())), id: \.self) { note in
                Label(note, systemImage: "exclamationmark.triangle")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.statusWarningForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let limitMessage {
                Text(limitMessage).font(StrandFont.footnote).foregroundStyle(StrandPalette.statusCritical)
            }
        }
    }

    /// A volume goal well above the wearer's usual gets a gentle note, never a block (the same posture as
    /// the long-term safety gate).
    private var volumeWarning: String? {
        guard [.trainingMinutes, .distance, .workingSets, .zoneMinutes].contains(draft.metric),
              let usual = recommendation?.usual, usual > 0, draft.target > usual * 1.1 else { return nil }
        let percent = Int(((draft.target / usual - 1) * 100).rounded())
        return String(localized: "That is \(percent) % above your usual. Raising volume by about 10 % a week is easier on the body.")
    }

    // MARK: Navigation

    private var navigationButtons: some View {
        HStack {
            if step != .period {
                Button("Back") { endTyping(); withAnimation(StrandMotion.fade) { step = Step(rawValue: step.rawValue - 1) ?? .period } }
                    .buttonStyle(.plain).foregroundStyle(StrandPalette.accent)
            }
            Spacer()
            switch step {
            case .period:
                EmptyView()
            case .metric:
                if draft.metric == .habitDays {
                    Button("Next") { advance() }.buttonStyle(.noopProminent).disabled(draft.habitKey == nil)
                }
            case .amount, .fineTune:
                Button("Next") { advance() }.buttonStyle(.noopProminent)
            case .preview:
                Button("Create goal", action: create).buttonStyle(.noopProminent)
            }
        }
        .font(StrandFont.subhead)
        .padding(.top, 6)
    }

    private func advance() {
        endTyping()
        withAnimation(StrandMotion.fade) { step = Step(rawValue: step.rawValue + 1) ?? .preview }
    }

    private func create() {
        let goal = finalDraft
        if let error = store.canAdd(goal) {
            switch error {
            case .limitReached:
                limitMessage = String(localized: "You have reached your limit of \(GoalPrefs.periodLimit) weekly and monthly goals. Raise it in goal settings or end one.")
            case .duplicate:
                limitMessage = String(localized: "You already track this over the same period.")
            }
            return
        }
        if draft.metric.usesRestDays { TrainingPreferences.setRestWeekdays(Array(restDays)) }
        store.commit(goal, today: Repository.localDayKey(Date()))
        StrandHaptic.commit.play()
        Task { await tracking.refresh(repo: repo) }
        onDone()
    }
}

/// The last finished weeks or months as columns, the target as a line through them: how often it would have been reached.
struct AmountHistory: View {
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed
    let values: [Double]
    let target: Double
    let usual: Double?
    let metric: PeriodMetric
    let period: PeriodGoal.Period
    let tint: Color

    var body: some View {
        let top = max(target * 1.2, values.max() ?? 0, 0.0001)
        let hits = values.filter { $0 >= target - 1e-9 }.count
        VStack(spacing: 12) {
            GeometryReader { geo in
                ZStack(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(values.indices, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(values[i] >= target - 1e-9 ? tint : StrandPalette.textTertiary.opacity(0.3))
                                .frame(height: max(4, geo.size.height * CGFloat(values[i] / top)))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    Rectangle().fill(StrandPalette.textPrimary).frame(height: 1.5)
                        .offset(y: -geo.size.height * CGFloat(target / top))
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 104)
            VStack(spacing: 4) {
                Text("Reached in \(hits) of your last \(values.count)")
                    .font(StrandFont.footnote.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                if let usual {
                    Text("Your last \(values.count) \(period == .week ? String(localized: "weeks") : String(localized: "months")): usually \(GoalFormat.amount(usual, metric))")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Start packs (§11.3)

struct StartPacksView: View {
    @FollowsSettings private var followed
    let period: PeriodGoal.Period
    let inputs: PeriodGoalInputs

    @EnvironmentObject private var repo: Repository
    @ObservedObject private var store = PeriodGoalStore.shared
    @ObservedObject private var tracking = GoalTrackingStore.shared
    @State private var openPack: GoalOffers.Pack?

    private var packs: [GoalOffers.Pack] {
        GoalOffers.packs(for: period, inputs: inputs, now: Date(), calendar: TrainingPreferences.weekCalendar)
    }

    var body: some View {
        let available = packs
        if !available.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Start packs").strandOverline().padding(.horizontal, 2)
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(available) { pack in
                            Button { openPack = pack } label: { packCard(pack) }.buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .sheet(item: $openPack) { pack in StartPackSheet(pack: pack) }
        }
    }

    private func packCard(_ pack: GoalOffers.Pack) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(pack.title, systemImage: pack.icon).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
            ForEach(pack.goals) { goal in
                Text(GoalFormat.title(goal)).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("Look").font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.accent)
        }
        .frame(width: 220, height: 96, alignment: .topLeading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous)
            .fill(StrandPalette.surfaceRaised))
    }
}

struct StartPackSheet: View {
    @FollowsSettings private var followed
    let pack: GoalOffers.Pack
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var store = PeriodGoalStore.shared
    @ObservedObject private var tracking = GoalTrackingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<UUID> = []
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(pack.goals) { goal in
                        Toggle(isOn: Binding(get: { chosen.contains(goal.id) },
                                             set: { if $0 { chosen.insert(goal.id) } else { chosen.remove(goal.id) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(GoalFormat.title(goal))
                                if let refused = store.canAdd(goal) {
                                    Text(verbatim: refused.words).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .disabled(store.canAdd(goal) != nil)
                    }
                } footer: {
                    Text("Values are read from your last weeks. You can change each goal later.")
                }
                if let message { Section { Text(message).foregroundStyle(StrandPalette.statusCritical) } }
            }
            .forgeListBackground()
            .navigationTitle(pack.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }.disabled(chosen.isEmpty)
                }
            }
            .onAppear { chosen = Set(pack.goals.filter { store.canAdd($0) == nil }.map(\.id)) }
        }
    }

    private func add() {
        let today = Repository.localDayKey(Date())
        for goal in pack.goals where chosen.contains(goal.id) {
            if store.canAdd(goal) == .limitReached {
                message = PeriodGoalStore.AddError.limitReached.words
                break
            }
            if store.canAdd(goal) == nil { store.commit(goal, today: today) }
        }
        StrandHaptic.commit.play()
        Task { await tracking.refresh(repo: repo) }
        if message == nil { dismiss() }
    }
}

// MARK: - Quick edit (Today's context menu)

struct PeriodGoalEditSheet: View {
    @FollowsSettings private var followed
    let goalId: UUID
    let onChange: () -> Void
    @ObservedObject private var store = PeriodGoalStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var target: Double = 1
    @State private var threshold: Double?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                if let goal = store.goal(id: goalId) {
                    Section {
                        Stepper(value: Binding(get: { GoalFormat.display(target, goal.metric) },
                                               set: { target = GoalFormat.stored($0, goal.metric) }),
                                in: GoalFormat.display(goal.metric.range(for: goal.period).lowerBound, goal.metric)
                                    ... GoalFormat.display(goal.metric.range(for: goal.period).upperBound, goal.metric),
                                step: goal.metric.step(for: goal.period)) {
                            HStack {
                                Text("Target")
                                Spacer()
                                Text(GoalFormat.amount(target, goal.metric)).foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                        if goal.metric == .stepDays {
                            Stepper(value: Binding(get: { threshold ?? 8_000 }, set: { threshold = $0 }),
                                    in: 2_000...30_000, step: 500) {
                                Text("A day counts from \(Int(threshold ?? 8_000).formatted()) steps")
                            }
                        } else if goal.metric == .sleepNights {
                            Stepper(value: Binding(get: { threshold ?? 7 }, set: { threshold = $0 }), in: 4...11, step: 0.5) {
                                Text("A night counts from \((threshold ?? 7).formatted(.number.precision(.fractionLength(0...1)))) h")
                            }
                        }
                    } footer: {
                        Text("Applies from this \(GoalFormat.periodWord(goal.period)) on; earlier ones keep their target.")
                    }
                }
            }
            .forgeListBackground()
            .navigationTitle("Change goal")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear {
                guard !loaded, let goal = store.goal(id: goalId) else { return }
                loaded = true
                target = goal.target
                threshold = goal.threshold
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard let index = store.goals.firstIndex(where: { $0.id == goalId }) else { dismiss(); return }
        store.setTarget(goalId, target, today: Repository.localDayKey(Date()))
        if store.goals[index].threshold != threshold { store.goals[index].threshold = threshold }
        StrandHaptic.commit.play()
        onChange()
        dismiss()
    }
}
