import Foundation

/// How a goal draft of the coach names itself on the goals pages of both phones, before it is reviewed.
enum GoalDraftText {
    static func title(_ proposal: CoachGoalSetupProposal) -> String {
        if let goal = proposal.goal { return goal.goal.title }
        if let first = proposal.draftedPeriodGoals.first { return GoalFormat.title(first) }
        return String(localized: "Routine setup")
    }

    /// "1 goal · 2 routines · 1 weekly or monthly goal", leaving out what the draft does not carry.
    static func summary(_ proposal: CoachGoalSetupProposal) -> String {
        var parts: [String] = []
        if proposal.goal != nil { parts.append(String(localized: "1 goal")) }
        let routines = proposal.routines.count
        if routines == 1 { parts.append(String(localized: "1 routine")) }
        else if routines > 1 { parts.append(String(localized: "\(routines) routines")) }
        let periods = proposal.draftedPeriodGoals.count
        if periods == 1 { parts.append(String(localized: "1 weekly or monthly goal")) }
        else if periods > 1 { parts.append(String(localized: "\(periods) weekly or monthly goals")) }
        return parts.joined(separator: " · ")
    }
}
