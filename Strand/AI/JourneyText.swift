import Foundation
import StrandAnalytics

/// The sentences of a goal's journey page, shared by `JourneyView` and the Android core so both say the same.
enum JourneyText {
    /// How long a goal has left, one line under its name in the plan book.
    static func timeLeft(_ goal: CoachGoal) -> String {
        guard let weeks = goal.weeksRemaining() else { return String(localized: "No target date set") }
        return weeks < 0 ? String(localized: "target date passed")
                         : String(localized: "\(Int(weeks.rounded())) weeks to go")
    }

    /// Where the plan says the goal should be and what the trend implies.
    static func course(_ course: GoalMilestones.Course, goal: CoachGoal) -> String {
        let unit = goal.kind.shownUnit
        let planned = String(format: "%.1f", locale: .current, goal.kind.shown(course.plannedNow))
        switch course.verdict {
        case .notEnoughData:
            return String(localized: "Plan says \(planned) \(unit) today. Not enough measured history yet to judge the pace.")
        case .onCourse:
            return String(localized: "Plan says \(planned) \(unit) today — you're on course.")
        case .movingAway:
            return String(localized: "Plan says \(planned) \(unit) today. The recent trend moves away from the target, so there's no arrival date to give.")
        case .unforeseeable:
            return String(localized: "Plan says \(planned) \(unit) today. The current pace is too slow to project an arrival.")
        case .ahead, .behind:
            let off = String(format: "%.1f", locale: .current, goal.kind.shown(abs(course.deviation)))
            let word = course.verdict == .ahead
                ? String(localized: "ahead of plan") : String(localized: "behind plan")
            guard let projected = course.projectedDate, let late = course.daysLate else {
                return String(localized: "Plan says \(planned) \(unit) today — \(off) \(unit) \(word).")
            }
            let dateText = projected.formatted(.dateTime.day().month(.abbreviated))
            return late > 0
                ? String(localized: "Plan says \(planned) \(unit) today — \(off) \(unit) \(word). At this pace: \(dateText), about \(late) days late.")
                : String(localized: "Plan says \(planned) \(unit) today — \(off) \(unit) \(word). At this pace: \(dateText), about \(abs(late)) days early.")
        }
    }

    /// The real measurement and the sentence that places it; the fraction is the engine's own, never worked out here.
    static func measured(_ snapshot: GoalTrackingSnapshot, goal: CoachGoal) -> (fraction: Double?, line: String)? {
        guard let measurement = snapshot.measurement else { return nil }
        func shown(_ v: Double) -> String { String(format: "%.1f", locale: .current, goal.kind.shown(v)) }
        let value = shown(measurement.value)
        let unit = goal.kind.shownUnit
        // Held, not scored: the kinds NOOP can put a number on without knowing what "on track" would
        // mean for them. A number with no bar and no percentage, said in as many words.
        guard goal.kind.isQuantified else {
            return (nil, String(localized: "Currently \(value) \(unit). Held, not scored."))
        }
        guard let baseline = goal.baseline, let target = goal.target, target != baseline else {
            return (nil, String(localized: "Currently \(value) \(unit). Set a starting point and target to see a progress bar."))
        }
        let from = shown(baseline), to = shown(target)
        let line = goal.kind == .consistency
            ? String(localized: "Averaging \(value) \(unit), from \(from) toward \(to).")
            : String(localized: "\(value) \(unit) now, from \(from) toward \(to) \(unit).")
        return (snapshot.progressFraction, line)
    }

    static func logPlaceholder(_ kind: CoachGoal.Kind) -> String {
        switch kind {
        case .stress:   return String(localized: "e.g. 10 min breathing")
        case .recovery: return String(localized: "e.g. full rest day")
        case .strength: return String(localized: "e.g. full-body session")
        default:        return String(localized: "what you did")
        }
    }

    static func week(_ week: GoalTrackingSnapshot.GoalWeek) -> String {
        let state: String
        switch week.state {
        case .successful: state = String(localized: "successful")
        case .unsuccessful: state = String(localized: "below plan")
        case .protected: state = String(localized: "protected")
        case .neutral: state = String(localized: "neutral")
        case .pending: state = String(localized: "waiting for a decision")
        }
        let start = week.start.formatted(date: .abbreviated, time: .omitted)
        return String(localized: "Week of \(start): \(state), \(week.completed) of \(week.planned) completed")
    }

    static var weeksExplanation: String {
        String(localized: "Execution and outcome stay separate. A completed calendar week counts when both non-empty lanes — planned sessions and due daily actions — reach at least 80%. Paused weeks and weeks protected by illness, pain or travel neither extend nor break the run. Weeks with nothing due are neutral.")
    }

    /// What this card records — facts about what happened, not a streak or a score — and which inputs
    /// each one reads. Mirrors `JourneyMilestones.achieved`. Deliberately worded WITHOUT the word
    /// "milestone", which on this page belongs to the dated waypoints under "Your route".
    static func reachedExplanation(_ kind: CoachGoal.Kind) -> String {
        let rule = JourneyExplain.sessionRule(for: kind)
        return String(localized: "These are statements about what has already happened, never streaks or scores: a first week with at least one \(rule.localizedNoun) done, the \(rule.localizedPluralNoun) you've completed, your longest recorded run, a week without a pain or illness skip, and a week whose average Charge ran higher than the one before it. The dated waypoints ahead of you live under Your route.")
    }

    /// The words of `LiquidTodayView.readinessWord`, in the wearer's language. "Rest" has its own key, because
    /// the plain word is the old name of the sleep score.
    static func readinessWord(_ level: ReadinessEngine.Level) -> String {
        switch level {
        case .primed:                  return String(localized: "Push")
        case .balanced:                 return String(localized: "Maintain")
        case .strained, .rundown:      return String(localized: "readiness.rest", defaultValue: "Rest")
        case .insufficient:            return String(localized: "Calibrating")
        }
    }

    /// Same restructuring as `CoachPlanView.statusLine` (#P14): every branch resolves via
    /// `String(localized:)`, with `SkipReason.label` pre-resolved through `.localizedCatalogValue` so the
    /// embedded word follows the system language too, not just the sentence around it.
    static func planStatus(_ p: PlanProposal) -> String {
        switch p.status {
        case .skipped:
            if let reason = p.skipReason {
                return String(localized: "didn't happen — \(reason.label.localizedCatalogValue)")
            }
            return String(localized: "didn't happen")
        case .declined:    return String(localized: "passed on this one")
        case .rescheduled: return String(localized: "moved to another day")
        default:           return p.status.rawValue
        }
    }
}
