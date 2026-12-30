import Foundation

/// The words of the goals' look back, shared by `GoalsReviewBlock` and the Android core.
enum GoalReviewText {
    /// How many more or fewer goals were achieved than in the period before.
    static func delta(_ delta: Int) -> String {
        if delta == 0 { return String(localized: "same as before") }
        return delta > 0 ? String(localized: "+\(delta) on the period before")
                         : String(localized: "\(delta) on the period before")
    }

    /// One rule-based sentence on what went well (the coach can say more in its own words).
    static func sentence(_ items: [(goal: PeriodGoal, entry: PeriodGoalSnapshot.HistoryEntry)]) -> String? {
        let achieved = items.filter { $0.entry.outcome == .achieved }
        if let best = achieved.max(by: { $0.entry.fraction < $1.entry.fraction }) {
            let percent = Int((best.entry.fraction * 100).rounded())
            return String(localized: "\(GoalFormat.shortName(best.goal)) went best: \(percent) % of the target.")
        }
        if let closest = items.max(by: { $0.entry.fraction < $1.entry.fraction }), closest.entry.fraction > 0 {
            let percent = Int((closest.entry.fraction * 100).rounded())
            return String(localized: "Closest: \(GoalFormat.shortName(closest.goal)) at \(percent) %.")
        }
        return nil
    }

    /// How often an ended weekly or monthly goal was reached.
    static func reachedLine(_ results: [PeriodGoalResult]) -> String {
        let achieved = results.filter { $0.outcome == .achieved }.count
        return results.isEmpty ? String(localized: "No finished period")
                               : String(localized: "Reached \(achieved) of \(results.count)")
    }

    /// What an ended daily goal asked for and when it ended.
    static func endedLine(_ action: GoalAction) -> String {
        let label = action.requirement.displayLabel
        guard let endsOn = action.endsOn, let date = PeriodGoalTracker.date(endsOn, calendar: .autoupdatingCurrent) else {
            return label
        }
        let day = date.formatted(.dateTime.day().month(.abbreviated).year())
        return label.isEmpty ? String(localized: "Ended \(day)") : String(localized: "\(label) · ended \(day)")
    }
}
