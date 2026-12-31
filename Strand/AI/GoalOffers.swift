import Foundation
import StrandAnalytics

/// What the goals pages offer the wearer: weekly and monthly goals suggested from their own data, a weekly goal that steps up
/// under a long-term rate, and the question what becomes of a weekly goal whose long-term goal has ended. The same offers on
/// every platform; the pages only draw them.
@MainActor
enum GoalOffers {
    /// One metric's suggestion for a period.
    struct Suggestion {
        let metric: PeriodMetric
        /// The goal one tap adds.
        let goal: PeriodGoal
        /// What the wearer usually reaches, when the history says.
        let usual: Double?
        /// The open goal that already tracks this metric over the period.
        let existing: PeriodGoal?
        /// What adding it would contradict (`GoalConflicts`).
        var conflict: String?

        var title: String { metric.label.localizedCatalogValue }
        /// The line under the title: the goal it already is, what it contradicts, or the target beside the usual.
        var line: String {
            if let existing { return String(localized: "Already a goal: \(GoalFormat.title(existing))") }
            if let conflict { return conflict }
            if let usual { return String(localized: "\(GoalFormat.title(goal)) · usually \(GoalFormat.amount(usual, metric))") }
            return "\(GoalFormat.title(goal)) · \(metric.blurb.localizedCatalogValue)"
        }
    }

    /// Most relevant first. The minutes stand once, for all their kinds; a habit needs its question first and is not offered here.
    private static let order: [PeriodMetric] = [.workouts, .stepDays, .sleepNights, .trainingMinutes, .distance, .workingSets,
                                                .sleepAverage, .restDays, .activeEnergy, .hydrationDays,
                                                .proteinDays, .recoveryAverage]

    /// The metrics that can be measured, each with its recommended target; those already tracked over the period sink to the end.
    static func suggestions(for period: PeriodGoal.Period, inputs: PeriodGoalInputs, periods: PeriodGoalStore,
                            actions: [GoalAction], longTerm: [CoachGoal], today: String, now: Date,
                            calendar: Calendar) -> [Suggestion] {
        let items: [Suggestion] = order.compactMap { listed in
            func available(_ metric: PeriodMetric) -> Bool {
                PeriodGoalTracker.availability(metric, inputs: inputs, now: now, calendar: calendar) == .available
            }
            let metric = listed == .trainingMinutes ? PeriodMetric.minuteKinds.first(where: available) ?? listed : listed
            guard available(metric) else { return nil }
            var goal = PeriodGoal(metric: metric, period: period, target: metric.defaultTarget(for: period),
                                  threshold: metric.defaultThreshold)
            let advice = PeriodGoalTracker.recommendation(for: goal, inputs: inputs, now: now, calendar: calendar)
            if let advice { goal.target = advice.recommended.value }
            // "7 protein days, usually 7" asks for what already happens by itself: nothing to win.
            if let usual = advice?.usual, usual >= goal.target { return nil }
            var existing: PeriodGoal?
            if case .duplicate(let id)? = periods.canAdd(goal) { existing = periods.openGoals.first { $0.id == id } }
            let conflict = existing != nil ? nil : GoalConflicts.notes(adding: goal, actions: actions, period: periods.goals,
                                                                       longTerm: longTerm, today: today).first
            return Suggestion(metric: metric, goal: goal, usual: advice?.usual, existing: existing, conflict: conflict)
        }
        return items.filter { $0.existing == nil } + items.filter { $0.existing != nil }
    }

    /// Two goals that belong together, added at once.
    struct Pack: Identifiable {
        let id: String, title: String, icon: String
        let goals: [PeriodGoal]
    }

    /// The packs whose goals can both be measured, with recommended targets.
    static func packs(for period: PeriodGoal.Period, inputs: PeriodGoalInputs, now: Date, calendar: Calendar) -> [Pack] {
        func pack(_ id: String, _ title: String, _ icon: String, _ metrics: [PeriodMetric], sports: [String] = []) -> Pack? {
            var ahead = false
            let goals: [PeriodGoal] = metrics.compactMap { metric in
                guard PeriodGoalTracker.availability(metric, inputs: inputs, now: now, calendar: calendar) == .available else { return nil }
                var goal = PeriodGoal(metric: metric, period: period, target: metric.defaultTarget(for: period),
                                      threshold: metric.defaultThreshold, sportFilter: metric.isWorkoutBased ? sports : [])
                if let advice = PeriodGoalTracker.recommendation(for: goal, inputs: inputs, now: now, calendar: calendar) {
                    goal.target = advice.recommended.value
                    if advice.usual < goal.target { ahead = true }
                } else { ahead = true }
                return goal
            }
            // A pack the wearer already lives by in every part is no offer.
            return ahead && goals.count == metrics.count ? Pack(id: id, title: title, icon: icon, goals: goals) : nil
        }
        return [
            pack("fit", String(localized: "Stay fit"), "figure.mixed.cardio", [.workouts, .stepDays]),
            pack("run", String(localized: "Build running"), "figure.run", [.workouts, .distance], sports: ["Running"]),
            pack("sleep", String(localized: "Sleep better"), "moon.stars.fill", [.sleepNights, .restDays]),
            pack("strength", String(localized: "Strength"), "dumbbell.fill", [.workouts, .workingSets], sports: ["Strength"]),
            pack("recovery", String(localized: "Recovery"), "leaf.fill", [.restDays, .sleepNights]),
        ].compactMap { $0 }
    }

    /// Said once above the suggestions while no further goal fits; nil while there is room.
    static func limitLine(_ periods: PeriodGoalStore) -> String? {
        guard periods.openGoals.count >= GoalPrefs.periodLimit else { return nil }
        return String(localized: "You have reached your limit of \(GoalPrefs.periodLimit) weekly and monthly goals. Raise it in goal settings or end one.")
    }

    // MARK: - A weekly goal under a long-term rate

    static let linkDismissedKey = "goals.linkOfferDismissed"

    /// Long-term goals that are a weekly rate ("4 sessions a week by December") and have no weekly goal serving them yet: offered
    /// once to get one that steps up with the plan. Not while the same weekly goal stands already or no further goal fits: a yes
    /// would then add nothing.
    static func linkCandidates(goals: CoachGoalStore, periods: PeriodGoalStore) -> [CoachGoal] {
        let dismissed = Set(GoalPreferences.standard.stringArray(forKey: linkDismissedKey) ?? [])
        let served = Set(periods.openGoals.compactMap(\.parentGoalId))
        return goals.activeGoals.filter { goal in
            guard goal.status == .active, let metric = PeriodGoalTracker.rampMetric(for: goal.kind),
                  !served.contains(goal.id), !dismissed.contains(goal.id.uuidString) else { return false }
            return periods.canAdd(PeriodGoal(metric: metric, period: .week, target: metric.defaultTarget(for: .week))) == nil
        }
    }

    static func linkText(_ goal: CoachGoal) -> String {
        let name = goal.title.isEmpty ? goal.kind.label.localizedCatalogValue : goal.title
        return String(localized: "Add a weekly goal that steps up with \(name)?")
    }

    /// Adds the weekly goal at the step the plan is on today. Either answer ends the offer. Returns whether a goal was added.
    @discardableResult
    static func answerLink(_ goal: CoachGoal, accept: Bool, periods: PeriodGoalStore, today: String, now: Date) -> Bool {
        let dismissed = GoalPreferences.standard.stringArray(forKey: linkDismissedKey) ?? []
        GoalPreferences.standard.set(dismissed + [goal.id.uuidString], forKey: linkDismissedKey)
        guard accept, let metric = PeriodGoalTracker.rampMetric(for: goal.kind) else { return false }
        let start = goal.baseline ?? metric.defaultTarget(for: .week)
        var target = start
        if let end = goal.target, let date = goal.targetDate {
            let week = 7.0 * 86_400
            let total = max(1, Int((date.timeIntervalSince(goal.createdAt) / week).rounded()))
            let index = max(0, Int(now.timeIntervalSince(goal.createdAt) / week))
            target = PeriodRampPlan.target(start: start, goal: end, totalWeeks: total, weekIndex: index,
                                           step: metric.step(for: .week))
        }
        let range = metric.range(for: .week)
        let draft = PeriodGoal(metric: metric, period: .week, target: min(range.upperBound, max(range.lowerBound, target)),
                               parentGoalId: goal.id, createdAt: now)
        guard periods.canAdd(draft) == nil else { return false }
        periods.commit(draft, today: today)
        return true
    }

    // MARK: - A weekly goal whose long-term goal has ended

    static func chainQuestions(_ periods: PeriodGoalStore) -> [PeriodGoal] {
        let pending = PeriodGoalStore.pendingChainQuestions
        return periods.openGoals.filter { pending.contains($0.id) }
    }

    static func chainText(_ goal: PeriodGoal) -> String {
        String(localized: "The goal \(GoalFormat.title(goal)) served has ended.")
    }

    static func answerChain(_ id: UUID, keep: Bool, periods: PeriodGoalStore, now: Date) {
        PeriodGoalStore.pendingChainQuestions.remove(id)
        if keep {
            if let index = periods.goals.firstIndex(where: { $0.id == id }) { periods.goals[index].parentGoalId = nil }
        } else {
            periods.end(id, on: now)
        }
    }
}
