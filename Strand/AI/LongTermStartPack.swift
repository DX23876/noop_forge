import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The three long-term start packs (plan §9): a catalog goal plus the weekly goals that carry it, sized
/// from the wearer's last weeks. Built by the same `CatalogGoalDraft` the coach uses, so a pack makes the
/// goal the walkthrough would.
struct LongTermStartPack: Identifiable {
    let id: String
    let title: String
    let icon: String
    let goal: CoachGoal
    /// The weekly goal a weekly-rhythm template is measured by. It comes with the goal, never optional.
    let measuringWeekly: PeriodGoal?
    /// Further weekly goals that serve the goal; each can be left out.
    let extraWeekly: [PeriodGoal]

    var allWeekly: [PeriodGoal] { (measuringWeekly.map { [$0] } ?? []) + extraWeekly }

    static func packs(inputs: PeriodGoalInputs, weight: Double?, now: Date = Date(),
                      calendar: Calendar = TrainingPreferences.weekCalendar) -> [LongTermStartPack] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let fourWeeksAgo = calendar.date(byAdding: .weekOfYear, value: -4, to: weekStart) ?? weekStart
        func recent(_ sports: [String]) -> [WorkoutRow] {
            inputs.workouts.filter {
                let date = Date(timeIntervalSince1970: Double($0.startTs))
                return date >= fourWeeksAgo && date < weekStart && GoalActionEvaluator.matches($0, any: sports)
            }
        }
        func weekly(_ metric: PeriodMetric, _ target: Double, sports: [String] = [], parent: UUID) -> PeriodGoal {
            PeriodGoal(metric: metric, period: .week, target: target, threshold: metric.defaultThreshold,
                       sportFilter: sports, parentGoalId: parent)
        }
        var out: [LongTermStartPack] = []

        // Start running: the next round distance past the longest run of the last twelve weeks.
        let twelveWeeks = now.addingTimeInterval(-84 * 86_400).timeIntervalSince1970
        let longest = inputs.workouts.filter { Double($0.startTs) >= twelveWeeks && GoalActionEvaluator.matches($0, any: ["Running"]) }
            .compactMap(\.distanceM).max().map { $0 / 1_000 } ?? 0
        let distance = [5.0, 10, 21.1].first { $0 > longest + 0.5 } ?? 42.2
        var run = CatalogGoalDraft.Input()
        run.target = distance
        // The route starts where the wearer already is, as in the walkthrough: a 7 km runner aiming for
        // 10 km sees 7.5, 8, … rather than 1 km marks long behind them.
        run.baseline = longest
        run.sports = ["Running"]
        run.targetDate = calendar.date(byAdding: .weekOfYear, value: 12, to: now)
        run.title = String(localized: "Run \(LongTermFormat.value(distance, .longestDistance))")
        if case .success(let made) = CatalogGoalDraft.make(.longest, run, now: now) {
            let runs = recent(["Running"])
            let km = runs.compactMap(\.distanceM).reduce(0, +) / 1_000 / 4
            out.append(.init(id: "run", title: String(localized: "Start running"), icon: "figure.run",
                             goal: made.goal, measuringWeekly: nil,
                             extraWeekly: [weekly(.workouts, min(4, max(2, (Double(runs.count) / 4).rounded())), sports: ["Running"], parent: made.goal.id),
                                           weekly(.distance, max(5, (km / 5).rounded() * 5), sports: ["Running"], parent: made.goal.id)]))
        }

        // Build strength: working sets from a lifting log, otherwise strength sessions a week.
        var strength = CatalogGoalDraft.Input()
        let template: GoalTemplateID
        if let sets = inputs.setsByDay {
            let from = StoreReader.localDayKey(fourWeeksAgo), to = StoreReader.localDayKey(weekStart)
            let perWeek = sets.filter { $0.key >= from && $0.key < to }.values.reduce(0, +) / 4
            strength.target = max(30, (perWeek / 5).rounded() * 5)
            template = .setsWeekly
        } else {
            strength.target = 3
            strength.sports = ["Strength"]
            template = .trainingWeekly
        }
        if case .success(let made) = CatalogGoalDraft.make(template, strength, now: now) {
            let extra = template == .setsWeekly
                // Two to four sessions: the sets are the measure, the sessions only carry them.
                ? [weekly(.workouts, min(4, max(2, (Double(recent(["Strength"]).count) / 4).rounded())), sports: ["Strength"], parent: made.goal.id)]
                : []
            out.append(.init(id: "strength", title: String(localized: "Build strength"), icon: "dumbbell.fill",
                             goal: made.goal, measuringWeekly: made.weekly, extraWeekly: extra))
        }

        // Lose weight: five percent at half a kilo a week, a pace the safety gate calls conservative.
        if let weight, weight > 30 {
            var lose = CatalogGoalDraft.Input()
            lose.baseline = (weight * 10).rounded() / 10
            let target = ((weight * 0.95) * 2).rounded() / 2
            lose.target = target
            let weeks = max(4, Int(((weight - target) / 0.5).rounded(.up)))
            lose.targetDate = calendar.date(byAdding: .weekOfYear, value: weeks, to: now)
            if case .success(let made) = CatalogGoalDraft.make(.weightLose, lose, now: now) {
                out.append(.init(id: "lose", title: String(localized: "Lose weight"), icon: "scalemass.fill",
                                 goal: made.goal, measuringWeekly: nil,
                                 extraWeekly: [weekly(.workouts, 3, parent: made.goal.id),
                                               weekly(.stepDays, 5, parent: made.goal.id)]))
            }
        }
        return out
    }

    /// "10 km by 28 Dec", "91.0 kg by 12 Mar", "105 sets / week".
    static func goalLine(_ goal: CoachGoal) -> String {
        guard let metric = goal.measure?.metric, let target = goal.target else { return goal.title }
        let value: String
        switch metric {
        case .weeklyAdherence:
            let weekly = GoalCatalog.template(for: goal)?.id.weeklyMetric ?? .workouts
            value = LongTermFormat.perWeek(target, weekly)
        default:
            value = LongTermFormat.value(target, metric)
        }
        guard let date = goal.targetDate, metric != .weeklyAdherence else { return value }
        return String(localized: "\(value) by \(LongTermFormat.shortDate(date))")
    }

    enum AddProblem { case goalLimit, periodLimit }

    /// The goal already measuring the same thing, which keeps the pack from being added.
    @MainActor
    func sameGoal(in goals: CoachGoalStore) -> CoachGoal? {
        goals.activeGoal(measuringLike: goal, weeklyMetric: GoalCatalog.template(for: goal)?.id.weeklyMetric)
    }

    /// Adds the goal, the weekly goal that measures it and the `chosen` ones that serve it.
    @MainActor
    func add(chosen: Set<UUID>, goals: CoachGoalStore, periods: PeriodGoalStore, today: String) -> AddProblem? {
        guard goals.hasRoom() else { return .goalLimit }
        var goal = self.goal
        // The measuring weekly goal first: without it a weekly-rhythm goal has nothing to read.
        if let measuring = measuringWeekly {
            switch periods.canAdd(measuring) {
            case nil:
                periods.commit(measuring, today: today)
            case .duplicate(let existingId)?:
                // The same weekly slot is already tracked: the goal reads that one instead of a second.
                periods.link(existingId, to: goal.id)
                goal.measure?.weeklyGoalId = existingId
            case .limitReached?:
                return .periodLimit
            }
        }
        for weekly in extraWeekly where chosen.contains(weekly.id) {
            switch periods.canAdd(weekly) {
            case nil: periods.commit(weekly, today: today)
            case .duplicate(let existingId)?:
                if periods.goal(id: existingId)?.parentGoalId == nil { periods.link(existingId, to: goal.id) }
            case .limitReached?: break
            }
        }
        goals.commit(goal)
        return nil
    }
}
