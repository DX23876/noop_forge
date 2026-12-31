import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The plan book's part that needs the store (`CoachPlanView`): matching what was agreed with what was trained, the
/// goals the sessions serve and the question a session leaves open. Android kept the plan without this, so a session
/// the wearer had trained stayed open until they ticked it off by hand.
@MainActor
extension CorePlan {
    struct Candidate: Encodable { var key: String, line: String }
    /// A session that needs the wearer's word: a recorded workout that may be it, or a day that has passed.
    struct Check: Encodable { var row: Row, overdue: Bool, candidates: [Candidate] }
    struct GoalLine: Encodable { var id: String, title: String, line: String }

    /// Matches the open sessions of the plan with the last 45 days of workouts (`PlanReconciliationCoordinator`): a
    /// clear match completes the session, the rest become questions. Reads no workout while nothing agreed is due.
    static func reconcile(reader: StoreReader, settings: CoreGoals.Settings, now: Date = Date()) async {
        let store = CoachPlanStore.shared
        let today = StoreReader.localDayKey(now)
        let due = store.proposals.contains { p in
            p.status.isCommitment && p.status != .completed && p.day <= today
        }
        guard due else {
            if !store.reconciliationResolutions.isEmpty { store.setReconciliationResolutions([]) }
            return
        }
        let host = CoreGoals.Host(reader: reader, settings: settings, motivationEnabled: false, now: now)
        let closed = store.reconcile(with: await host.goalWorkoutRows(days: 45), now: now)
        keep(closed.map { PlanNotices.completed(proposal: $0.proposal, workout: $0.workout) })
    }

    // MARK: - For the inbox

    struct Notices: Codable, Equatable { var checks: [PlanNotices.Notice], completed: [PlanNotices.Notice] }

    /// Sessions a workout ticked off that the inbox has not told yet. Several reads match the plan (Today, the plan
    /// page), and only one of them posts, so what the others closed waits here.
    static let untoldKey = "coach.plan.untoldCompletions"

    static func untold() -> [PlanNotices.Notice] {
        guard let data = UserDefaults.standard.data(forKey: untoldKey) else { return [] }
        return (try? JSONDecoder().decode([PlanNotices.Notice].self, from: data)) ?? []
    }

    private static func keep(_ notices: [PlanNotices.Notice]) {
        guard !notices.isEmpty, let data = try? JSONEncoder().encode(untold() + notices) else { return }
        UserDefaults.standard.set(data, forKey: untoldKey)
    }

    /// What the inbox shows about the plan (`CoachNotifier` on Apple): the open questions as they stand, and each
    /// session closed by itself, handed out once.
    static func notices(reader: StoreReader, settings: CoreGoals.Settings, now: Date = Date()) async -> Notices {
        await reconcile(reader: reader, settings: settings, now: now)
        let store = CoachPlanStore.shared
        let checks = store.reconciliationResolutions.compactMap { resolution in
            store.proposals.first { $0.id == resolution.proposalId }.map { PlanNotices.check(resolution, proposal: $0) }
        }
        let completed = untold()
        if !completed.isEmpty { UserDefaults.standard.removeObject(forKey: untoldKey) }
        return Notices(checks: checks, completed: completed)
    }

    /// Reads the plan book, or changes one session of it first, with the questions and the goals on top.
    static func book(_ op: String, args: [String: Any], reader: StoreReader, settings: CoreGoals.Settings,
                     now: Date = Date()) async -> String {
        apply(op, args: args)
        await reconcile(reader: reader, settings: settings, now: now)
        let goals = (try? await CoreGoalState.read(store: reader.store) { context in
            context.goals.goals.filter { $0.status == .active }
        }) ?? []
        let scale = EffortScale(rawValue: args["effortScale"] as? String ?? "") ?? .hundred
        return CoreRead.json(output(store: CoachPlanStore.shared, scale: scale, goals: goals, now: now))
    }

    static func checks(_ store: CoachPlanStore, row: (PlanProposal) -> Row) -> [Check] {
        store.reconciliationResolutions.compactMap { resolution in
            guard let proposal = store.proposals.first(where: { $0.id == resolution.proposalId }) else { return nil }
            return Check(row: row(proposal), overdue: resolution.kind == .overdue,
                         candidates: resolution.candidates.map { Candidate(key: $0.workoutKey, line: $0.line) })
        }
    }

    static func goalLine(_ goal: CoachGoal) -> GoalLine {
        GoalLine(id: goal.id.uuidString, title: goal.title.isEmpty ? goal.kind.label.localizedCatalogValue : goal.title,
                 line: JourneyText.timeLeft(goal))
    }
}
