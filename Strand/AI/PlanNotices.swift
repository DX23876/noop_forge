import Foundation

/// What the inbox says about the plan of its own accord, in one wording for both phones: a session that needs the
/// wearer's word and a session a recorded workout ticked off. Apple posts them through `CoachNotifier`; the Android core
/// answers them (`coach.plan.notices`) and its host posts them.
enum PlanNotices {
    struct Notice: Codable, Equatable {
        /// The state the row stands for, so that it is posted once.
        let key: String
        let title: String
        let text: String
    }

    static let checkPrefix = "plan-reconciliation:"
    static let completedPrefix = "plan-completed:"

    static func check(_ resolution: PlanReconciliationResolution, proposal: PlanProposal) -> Notice {
        let text: String
        switch resolution.kind {
        case .candidates:
            text = String(localized: "We found a possible workout for \(proposal.sport). Please confirm the link.")
        case .overdue:
            text = String(localized: "\(proposal.sport) is still open. Tell Forge whether it happened, moved, or did not happen.")
        }
        return Notice(key: checkPrefix + resolution.proposalId.uuidString,
                      title: String(localized: "Plan needs your check"), text: text)
    }

    static func completed(proposal: PlanProposal, workout: PlanWorkoutReference) -> Notice {
        Notice(key: completedPrefix + proposal.id.uuidString, title: String(localized: "Plan updated"),
               text: String(localized: "Matched \(workout.sport) to \(proposal.sport)."))
    }
}
