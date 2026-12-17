import Foundation
import StrandAnalytics

/// The one quiet goals line on Today (Forge round 2026-12-17, decision 2): the goal that needs a look first, as
/// every small goal surface picks it (`GoalSpotlight`), with how far it got; today's daily goals when no other goal
/// needs a look. A tap opens Goals. One text for both phones: the iPhone reads `text`, Android reads the line the
/// core puts on `goals.snapshot` (`CoreGoals.Output.todayLine`), worded here.
enum GoalTodayLine {
    /// The line, or nil without a goal to show.
    static func text(_ spot: GoalSpotlight) -> String? {
        if let first = spot.rows.first {
            switch first {
            case .period(let s, _):
                let pct = percent(s.result.fraction)
                return s.goal.period == .week
                    ? String(localized: "\(GoalFormat.shortName(s.goal)) · \(pct) this week")
                    : String(localized: "\(GoalFormat.shortName(s.goal)) · \(pct) this month")
            case .longTerm(let s, _):
                guard let fraction = s.progressFraction else { return s.goal.title }
                return "\(s.goal.title) · \(percent(fraction))"
            }
        }
        guard spot.dailyTotal > 0 else { return nil }
        return String(localized: "Today's goals: \(spot.dailyDone) of \(spot.dailyTotal) done")
    }

    /// A share as "40 %" in the app's language.
    static func percent(_ fraction: Double) -> String {
        (min(max(fraction, 0), 9.99)).formatted(.percent.precision(.fractionLength(0)).locale(AppLanguage.activeLocale))
    }
}
