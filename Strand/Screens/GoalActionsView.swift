import SwiftUI
import StrandCore
import StrandDesign

struct GoalWorkoutAttributionSheet: View {
    let suggestion: GoalWorkoutAttributionSuggestion
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var goals = CoachGoalStore.shared
    @ObservedObject private var contributions = GoalContributionStore.shared
    @State private var selected: Set<UUID>

    init(suggestion: GoalWorkoutAttributionSuggestion, onChange: @escaping () -> Void) {
        self.suggestion = suggestion
        self.onChange = onChange
        _selected = State(initialValue: Set(suggestion.suggestedGoalIds))
    }

    private var eligibleGoals: [CoachGoal] {
        goals.goals.filter { $0.status == .active || selected.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(suggestion.workout.sport).font(StrandFont.headline)
                    Text(Date(timeIntervalSince1970: Double(suggestion.workout.startTs))
                        .formatted(date: .abbreviated, time: .shortened))
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
                Section("Supports goals") {
                    ForEach(eligibleGoals) { goal in
                        Button {
                            if selected.contains(goal.id) { selected.remove(goal.id) }
                            else { selected.insert(goal.id) }
                        } label: {
                            HStack {
                                Image(systemName: selected.contains(goal.id) ? "checkmark.circle.fill" : "circle")
                                Text(goal.title.isEmpty ? goal.kind.label.localizedCatalogValue : goal.title)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plainRow)
                    }
                }
                Section {
                    Button("This activity supports none of these", role: .destructive) {
                        contributions.dismiss(suggestion.id); onChange(); dismiss()
                    }
                }
            }
            .forgeListBackground()
            .navigationTitle("Link activity")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let ordered = eligibleGoals.map(\.id).filter { selected.contains($0) }
                        contributions.confirm(suggestion.workout, goalIds: ordered)
                        onChange(); dismiss()
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
    }
}

struct GoalActionEditorView: View {
    let editingId: UUID?
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var store = GoalActionStore.shared
    @ObservedObject private var goals = CoachGoalStore.shared

    private enum Kind: String, CaseIterable, Identifiable {
        case steps, workout, sleep, calories, manual
        var id: String { rawValue }
        var label: String {
            switch self {
            case .steps:    return "Steps"
            case .workout:  return "Workout"
            case .sleep:    return "Sleep"
            case .calories: return "Calories"
            case .manual:   return "Manual"
            }
        }
    }

    @State private var title = ""
    @State private var kind: Kind = .steps
    @State private var sleepHours: Double = 7.5
    @State private var activeKcal = 500
    @State private var steps = 10_000
    @State private var workout = ""
    @State private var minimumMinutes = 20
    @State private var hasMinimum = true
    @State private var daily = true
    @State private var weekdays: Set<Int> = Set(1...7)
    @State private var goalIds: Set<UUID> = []
    @State private var loaded = false
    @State private var runs: DailyGoalSheet.Runs = .ongoing
    @State private var showsAsRing = true
    @State private var endDate = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    /// A box to tick that the journal ticks (§17j): done the day the chosen entry is logged.
    @State private var fromJournal = false
    @State private var journalQuestion = ""
    @State private var journalWantsYes = true
    /// The journal's entries a goal action can tick from: active, not a feeling, not derived.
    @State private var habits: [JournalBook.Entry] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Daily goal") {
                    TextField("Name", text: $title)
                    Picker("Type", selection: $kind) {
                        ForEach(Kind.allCases) { Text($0.label.localizedCatalogValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if kind == .steps {
                        Stepper("\(steps.formatted()) steps", value: $steps, in: 1_000...50_000, step: 500)
                        // Same honesty the calories row gets below: a step total is a device estimate
                        // from a motion counter, not a measured count — and which device it comes from
                        // depends on your source preference.
                        Text("Read from your daily step total — strap or Health, whichever your source preference resolves to. An estimate, not an exact count.")
                            .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    } else if kind == .sleep {
                        Stepper(String(format: "%.1f h", locale: .current, sleepHours), value: $sleepHours, in: 4...12, step: 0.5)
                    } else if kind == .calories {
                        Stepper("\(activeKcal.formatted()) kcal", value: $activeKcal, in: 100...2_000, step: 50)
                        Text("Checked against Forge's own active-energy estimate, not a measured figure.")
                            .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    } else if kind == .workout {
                        // Picked from the sports in the wearer's own workouts (plan §17i, Q25): typed names
                        // ("Laufen" for "Running", a typo) never matched a workout, so the goal never ticked.
                        Picker("Activity", selection: $workout) {
                            Text("Any workout").tag("")
                            ForEach(sportChoices, id: \.self) { Text($0).tag($0) }
                        }
                        Toggle("Minimum duration", isOn: $hasMinimum)
                        if hasMinimum {
                            Stepper("\(minimumMinutes) minutes", value: $minimumMinutes, in: 5...240, step: 5)
                        }
                    } else if kind == .manual {
                        Toggle("Tick off from the journal", isOn: $fromJournal)
                        if fromJournal {
                            Picker("Journal entry", selection: $journalQuestion) {
                                Text("Choose").tag("")
                                ForEach(habits) { item in Text(verbatim: item.name).tag(item.id) }
                            }
                            Picker("Goal", selection: $journalWantsYes) {
                                Text("Do it").tag(true)
                                Text("Avoid it").tag(false)
                            }
                            .pickerStyle(.segmented)
                            Text(journalWantsYes ? "Done the day you log it with yes." : "Done the day you log it with no.")
                                .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                        } else {
                            Text("If it is still open the next day, Forge asks whether you did it.")
                                .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                }
                if kind != .manual && (kind != .workout || hasMinimum) {
                    Section {
                        Toggle("Show as a ring", isOn: $showsAsRing)
                    } footer: {
                        Text("Up to three daily goals are rings; the others are counted below them.")
                    }
                }
                Section("How long it runs") {
                    Picker("How long it runs", selection: $runs) {
                        ForEach(DailyGoalSheet.Runs.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if runs == .untilDate {
                        DatePicker("Last day", selection: $endDate, in: Date()..., displayedComponents: .date)
                    }
                }
                Section("Schedule") {
                    Toggle("Every day", isOn: $daily)
                    if !daily {
                        HStack {
                            ForEach(1...7, id: \.self) { weekday in
                                Button(shortWeekday(weekday)) {
                                    if weekdays.contains(weekday) { weekdays.remove(weekday) }
                                    else { weekdays.insert(weekday) }
                                }
                                .buttonStyle(.noopBordered)
                                .noopTint(weekdays.contains(weekday) ? StrandPalette.accent : StrandPalette.textTertiary)
                            }
                        }
                    }
                }
                Section("Supports goals") {
                    ForEach(goals.activeGoals) { goal in
                        Button {
                            if goalIds.contains(goal.id) { goalIds.remove(goal.id) } else { goalIds.insert(goal.id) }
                        } label: {
                            HStack {
                                Image(systemName: goalIds.contains(goal.id) ? "checkmark.circle.fill" : "circle")
                                Text(goal.title.isEmpty ? goal.kind.label.localizedCatalogValue : goal.title)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plainRow)
                    }
                    Button("Use local suggestions") {
                        goalIds.formUnion(GoalAttributionSuggester.suggestedGoalIds(
                            for: suggestionText, goals: goals.activeGoals))
                    }
                    .foregroundStyle(StrandPalette.accent)
                }
                if editingId != nil {
                    Section {
                        Button("Delete daily goal", role: .destructive) {
                            if let editingId { store.remove(editingId) }
                            onSave(); dismiss()
                        }
                    }
                }
            }
            .forgeListBackground()
            .navigationTitle(editingId == nil ? "New daily goal" : "Edit daily goal")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .onAppear(perform: load)
            .task { habits = await repo.journalHabitChoices() }
        }
    }

    private var sportChoices: [String] {
        GoalActionForm.sportChoices(GoalTrackingStore.shared.periodInputs.workouts.map(\.sport), chosen: workout)
    }

    private var form: GoalActionForm {
        var f = GoalActionForm()
        f.kind = kind.rawValue; f.title = title
        f.steps = steps; f.sleepHours = sleepHours; f.activeKcal = activeKcal
        f.workout = workout; f.hasMinimum = hasMinimum; f.minimumMinutes = minimumMinutes
        f.daily = daily; f.weekdays = weekdays.sorted()
        f.goalIds = goalIds.map(\.uuidString)
        f.runs = runs.rawValue
        f.endsOn = runs == .untilDate ? Repository.localDayKey(endDate) : nil
        f.showsAsRing = showsAsRing
        f.fromJournal = fromJournal; f.journalQuestion = journalQuestion; f.journalWantsYes = journalWantsYes
        return f
    }

    private var suggestionText: String { form.suggestionText }
    private var canSave: Bool { form.canSave }

    private func load() {
        guard !loaded else { return }; loaded = true
        guard let id = editingId, let action = store.actions.first(where: { $0.id == id }) else { return }
        let f = GoalActionForm(action, today: Repository.localDayKey(Date()))
        kind = Kind(rawValue: f.kind) ?? .steps; title = f.title
        steps = f.steps; sleepHours = f.sleepHours; activeKcal = f.activeKcal
        workout = f.workout; hasMinimum = f.hasMinimum; minimumMinutes = f.minimumMinutes
        daily = f.daily; weekdays = Set(f.weekdays)
        goalIds = Set(f.goalIds.compactMap(UUID.init(uuidString:)))
        runs = DailyGoalSheet.Runs(rawValue: f.runs) ?? .ongoing
        if runs == .untilDate, let day = f.endsOn {
            endDate = PeriodGoalTracker.date(day, calendar: .autoupdatingCurrent) ?? endDate
        }
        showsAsRing = f.showsAsRing
        fromJournal = f.fromJournal; journalQuestion = f.journalQuestion; journalWantsYes = f.journalWantsYes
    }

    private func save() {
        let existing = editingId.flatMap { id in store.actions.first { $0.id == id } }
        store.upsert(form.action(existing: existing, activeGoals: goals.activeGoals, today: Repository.localDayKey(Date())))
        onSave(); dismiss()
    }

    private func shortWeekday(_ value: Int) -> String {
        let names = Calendar.current.shortStandaloneWeekdaySymbols
        return names.indices.contains(value - 1) ? String(names[value - 1].prefix(2)) : "\(value)"
    }
}
