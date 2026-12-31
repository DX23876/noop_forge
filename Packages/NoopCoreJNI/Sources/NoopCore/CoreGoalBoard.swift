import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// What the iPhone's goals page says around the goals themselves: the wearer's own daily goals, the proposal for a
/// first set, the look back in words, the ended goals and the workout still to be placed. Built inside the snapshot's
/// transaction, so it always belongs to the goals beside it.
public struct CoreGoalBoard: Encodable {
    /// A daily goal outside the three measured slots, or the line under one of those (`id` is then the slot).
    public struct Daily: Encodable {
        public var id: String, title: String, subtitle: String, value: String
        /// `GoalAction.Requirement` in one word, for the symbol.
        public var kind: String
        public var isDone: Bool, fraction: Double?, note: String?
        /// The day a box can be ticked, nil for a goal that is measured or not due.
        public var tickDay: String?
    }
    public struct Start: Encodable { public var slot: String, text: String, usual: String }
    public struct Next: Encodable { public var goalId: String, value: Double, text: String }
    public struct Review: Encodable {
        public var period: String, delta: String?, sentence: String?, next: [Next]
    }
    public struct Ended: Encodable { public var id: String, period: String, title: String, line: String }
    public struct Question: Encodable { public var key: String, text: String }

    public var own: [Daily] = []
    public var slots: [Daily] = []
    public var water: Daily?
    /// The proposed first daily goals; empty once answered or while a daily goal is due today.
    public var start: [Start] = []
    /// No daily goal is due today and the proposal was answered: the page offers a step goal instead.
    public var offersSteps = false
    public var reviews: [Review] = []
    public var ended: [Ended] = []
    /// The newest workout that could serve a goal and was not placed yet.
    public var question: Question?

    @MainActor
    static func make(model: GoalTrackingModel, context: CoreGoalState.Context, today: String, now: Date,
                     water: (ml: Double?, goal: Double)?) -> CoreGoalBoard {
        var board = CoreGoalBoard()
        let actions = context.actions.actions
        let notes = GoalConflicts.notes(actions: actions, period: context.periods.goals, longTerm: context.goals.goals,
                                        today: today)
        func daily(_ action: GoalAction, id: String, title: String, value: String) -> Daily {
            let occurrence = model.todayActions.first { $0.action.id == action.id }
            let done = occurrence?.isCompleted ?? false
            var tickDay: String?
            if case .manual = action.requirement { tickDay = occurrence?.day }
            let streak = model.motivation?.streaks[action.id]?.current
            return Daily(id: id, title: title,
                         subtitle: action.dailySubtitle(occurrence, today: today, streak: streak),
                         value: value, kind: kind(action.requirement), isDone: done,
                         fraction: occurrence?.fraction ?? (done ? 1 : nil),
                         note: notes.first { $0.goalId == action.id }?.text, tickDay: tickDay)
        }
        var inSlots = Set<UUID>()
        for slot in DailyGoalSlot.allCases {
            guard let action = slot.current(in: actions, today: today) else { continue }
            inSlots.insert(action.id)
            let value = slot.value(of: action.requirement).map(slot.format) ?? ""
            board.slots.append(daily(action, id: slot.rawValue, title: slot.defaultTitle, value: value))
        }
        board.own = actions
            .filter { $0.isActive && !$0.hasEnded(today: today) && !inSlots.contains($0.id) }
            .map { daily($0, id: $0.id.uuidString, title: $0.title, value: $0.rowValue) }
        if let water {
            let share: Double? = water.ml.map { water.goal > 0 ? $0 / water.goal : 0 }
            board.water = Daily(id: "water", title: String(localized: "Hydration"),
                                subtitle: String(localized: "Set from your profile and the day's training"),
                                value: WaterText.total(water.goal), kind: "water", isDone: (share ?? 0) >= 1,
                                fraction: share, note: nil, tickDay: nil)
        }
        if model.todayActions.isEmpty {
            if GoalPreferences.standard.bool(forKey: DailyGoalStart.doneKey) {
                board.offersSteps = true
            } else {
                board.start = starts(model.periodInputs, now: now).map {
                    Start(slot: $0.slot.rawValue, text: $0.slot.format($0.value), usual: $0.usualLine(format: $0.slot.format))
                }
            }
        }
        board.reviews = [PeriodGoal.Period.week, .month].compactMap { review(model, period: $0) }
        board.ended = ended(context, today: today)
        if let open = model.pendingWorkoutAttributions.first {
            let sport = WorkoutSource.localizedDisplaySport(open.workout.sport)
            board.question = Question(key: open.id, text: String(localized: "Which goals did \(sport) support?"))
        }
        return board
    }

    static func starts(_ inputs: PeriodGoalInputs, now: Date) -> [DailyGoalStart] {
        DailyGoalStart.suggestions(inputs, from: StoreReader.localDayKey(now.addingTimeInterval(-28 * 86_400)))
    }

    static func kind(_ requirement: GoalAction.Requirement) -> String {
        switch requirement {
        case .steps: return "steps"
        case .workout: return "workout"
        case .sleep: return "sleep"
        case .activeCalories: return "activeCalories"
        case .manual: return "manual"
        case .journal: return "journal"
        }
    }

    @MainActor
    private static func review(_ model: GoalTrackingModel, period: PeriodGoal.Period) -> Review? {
        var lines: [(goal: PeriodGoal, entry: PeriodGoalSnapshot.HistoryEntry)] = []
        var before: [PeriodGoalSnapshot.HistoryEntry] = []
        var next: [Next] = []
        for snapshot in model.periodSnapshots where snapshot.goal.period == period {
            guard let last = snapshot.history.last else { continue }
            lines.append((goal: snapshot.goal, entry: last))
            if let previous = snapshot.history.dropLast().last { before.append(previous) }
            if let value = PeriodGoalMaintenance.adjustment(for: snapshot) {
                let amount = GoalFormat.amount(value, snapshot.goal.metric)
                next.append(Next(goalId: snapshot.id.uuidString, value: value,
                                 text: "\(GoalFormat.shortName(snapshot.goal)): \(amount)?"))
            }
        }
        guard !lines.isEmpty else { return nil }
        let achieved = lines.filter { $0.entry.outcome == .achieved }.count
        let achievedBefore = before.filter { $0.outcome == .achieved }.count
        return Review(period: period.rawValue, delta: before.isEmpty ? nil : GoalReviewText.delta(achieved - achievedBefore),
                      sentence: GoalReviewText.sentence(lines), next: next)
    }

    @MainActor
    private static func ended(_ context: CoreGoalState.Context, today: String) -> [Ended] {
        let period: [Ended] = context.periods.goals.filter { $0.status == .ended }
            .sorted { ($0.endedAt ?? $0.createdAt) > ($1.endedAt ?? $1.createdAt) }
            .map { Ended(id: $0.id.uuidString, period: "period", title: GoalFormat.title($0),
                         line: GoalReviewText.reachedLine(context.periods.results(for: $0.id))) }
        let daily: [Ended] = context.actions.actions.filter { $0.hasEnded(today: today) }
            .sorted { ($0.endsOn ?? "") > ($1.endsOn ?? "") }
            .map { Ended(id: $0.id.uuidString, period: "daily", title: $0.title, line: GoalReviewText.endedLine($0)) }
        return period + daily
    }
}

/// The editors behind the board: an own daily goal, the proposal's answer and which goals a workout served.
@MainActor
enum CoreGoalActionEditor {
    struct GoalChoice: Encodable { var id: String, title: String, selected: Bool }
    struct Sport: Encodable { var id: String, name: String }
    struct Editor: Encodable { var form: GoalActionForm, goals: [GoalChoice], sports: [Sport], isNew: Bool }
    struct Placement: Encodable { var key: String, sport: String, startTs: Int, goals: [GoalChoice] }

    static func run(_ op: String, args: [String: Any], reader: StoreReader, now: Date = Date()) async -> String {
        let id = (args["id"] as? String).flatMap(UUID.init(uuidString:))
        let settings = CoreGoalEnergy.settings(args)
        let today = StoreReader.localDayKey(now)
        do {
            switch op {
            case "goals.action.edit":
                let source = try await CoreGoals.source(reader: reader, settings: settings, now: now)
                let editor = try await CoreGoalState.read(store: reader.store) { context -> Editor in
                    let action = id.flatMap { wanted in context.actions.actions.first { $0.id == wanted } }
                    let form = action.map { GoalActionForm($0, today: today) } ?? GoalActionForm()
                    let sports = GoalActionForm.sportChoices(source.workouts.map(\.sport), chosen: form.workout)
                    return Editor(form: form, goals: choices(context.goals.activeGoals, selected: Set(form.goalIds)),
                                  sports: sports.map { Sport(id: $0, name: WorkoutSource.localizedDisplaySport($0)) },
                                  isNew: action == nil)
                }
                return CoreRead.json(editor)
            case "goals.action.suggest":
                // "Use local suggestions": the goals this one serves by its kind and name.
                guard let form = form(args) else { return CoreRead.json([String]()) }
                let ids = try await CoreGoalState.read(store: reader.store) { context in
                    GoalAttributionSuggester.suggestedGoalIds(for: form.suggestionText, goals: context.goals.activeGoals)
                        .map(\.uuidString)
                }
                return CoreRead.json(ids)
            case "goals.action.save":
                guard let form = form(args), form.canSave else { return refused("invalid") }
                return CoreRead.json(try await CoreGoalState.change(store: reader.store) { context -> CoreGoals.Change in
                    let existing = id.flatMap { wanted in context.actions.actions.first { $0.id == wanted } }
                    context.actions.upsert(form.action(existing: existing, activeGoals: context.goals.activeGoals,
                                                       today: today, now: now))
                    return CoreGoals.Change(ok: true, error: nil)
                })
            case "goals.action.delete":
                guard let id else { return refused("invalid") }
                return CoreRead.json(try await CoreGoalState.change(store: reader.store) { context -> CoreGoals.Change in
                    context.actions.remove(id)
                    return CoreGoals.Change(ok: true, error: nil)
                })
            case "goals.action.start":
                // The proposal's answer: the kept slots become goals, and it is not asked again.
                let kept = Set(args["slots"] as? [String] ?? [])
                let source = try await CoreGoals.source(reader: reader, settings: settings, now: now)
                let chosen = CoreGoalBoard.starts(source.periodInputs, now: now).filter { kept.contains($0.slot.rawValue) }
                return CoreRead.json(try await CoreGoalState.change(store: reader.store) { context -> CoreGoals.Change in
                    DailyGoalStart.create(chosen, in: context.actions, today: today)
                    GoalPreferences.standard.set(true, forKey: DailyGoalStart.doneKey)
                    return CoreGoals.Change(ok: true, error: nil)
                })
            case "goals.placement":
                let key = args["key"] as? String ?? ""
                let source = try await CoreGoals.source(reader: reader, settings: settings, now: now)
                let placement = try await CoreGoalState.read(store: reader.store) { context -> Placement? in
                    guard let found = suggestion(key, source: source, context: context, now: now) else { return nil }
                    let selected = Set(found.suggestedGoalIds)
                    let goals = context.goals.goals.filter { $0.status == .active || selected.contains($0.id) }
                    return Placement(key: key, sport: WorkoutSource.localizedDisplaySport(found.workout.sport),
                                     startTs: found.workout.startTs,
                                     goals: choices(goals, selected: Set(selected.map(\.uuidString))))
                }
                return CoreRead.json(placement)
            case "goals.place":
                // No goal chosen is the explicit "supports none of these".
                let key = args["key"] as? String ?? ""
                let chosen = Set(args["goals"] as? [String] ?? [])
                let source = try await CoreGoals.source(reader: reader, settings: settings, now: now)
                return CoreRead.json(try await CoreGoalState.change(store: reader.store) { context -> CoreGoals.Change in
                    guard let found = suggestion(key, source: source, context: context, now: now) else {
                        return CoreGoals.Change(ok: false, error: "missing")
                    }
                    let ids = context.goals.goals.map(\.id).filter { chosen.contains($0.uuidString) }
                    context.contributions.confirm(found.workout, goalIds: ids, now: now)
                    return CoreGoals.Change(ok: true, error: nil)
                })
            default:
                return #"{"error":"unknown"}"#
            }
        } catch {
            return #"{"error":"goalState"}"#
        }
    }

    private static func refused(_ error: String) -> String { CoreRead.json(CoreGoals.Change(ok: false, error: error)) }

    private static func form(_ args: [String: Any]) -> GoalActionForm? {
        guard let json = args["form"] as? String else { return nil }
        return try? JSONDecoder().decode(GoalActionForm.self, from: Data(json.utf8))
    }

    private static func choices(_ goals: [CoachGoal], selected: Set<String>) -> [GoalChoice] {
        goals.map { goal in
            GoalChoice(id: goal.id.uuidString, title: goal.title.isEmpty ? goal.kind.label.localizedCatalogValue : goal.title,
                       selected: selected.contains(goal.id.uuidString))
        }
    }

    /// The workout as it was placed before, else as the evaluation proposes it.
    private static func suggestion(_ key: String, source: GoalTrackingModel.Source, context: CoreGoalState.Context,
                                   now: Date) -> GoalWorkoutAttributionSuggestion? {
        if let placed = context.contributions.contributions.first(where: { $0.id == key }) {
            return GoalWorkoutAttributionSuggestion(workout: placed.workout, suggestedGoalIds: placed.goalIds)
        }
        return CoreGoals.evaluate(source: source, context: context, now: now).pendingWorkoutAttributions
            .first { $0.id == key }
    }
}
