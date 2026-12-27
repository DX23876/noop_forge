import Foundation
import StrandCore
import StrandTraining
import WhoopStore

// A planned day on another day of its week (`PlanMove`): the ways, and the one that was chosen. Android does the same through
// `studio.plan.moveDay*`.
//
// Analysis migration required: no.

extension StudioController {
    enum DayMoveFailure: Error { case store }

    /// The days of the week around `day` a session can still go to: today and later.
    func moveDays(_ plan: StudioPlan, around day: String) -> [String] {
        guard let week = plan.weekIndex(of: day) else { return [] }
        return (0..<7).map { StudioDay.add(plan.weekStart(week), $0) }
    }

    /// Whether the day holds a session that can still be moved.
    func canMoveDay(_ plan: StudioPlan, _ day: String) -> Bool {
        day >= today && plan.pause(on: day) == nil && plan.sessions(on: day).contains { !$0.isRace }
    }

    /// Every way to put the day or one of its sessions on `to`, with what follows. Throws `PlanMove.Refusal` with its sentence.
    func moveOptions(_ plan: StudioPlan, from: String, to: String, sessionId: String?, repo: any StudioRepository) async throws -> [PlanMove.Option] {
        guard let store = await repo.studioStore(),
              let done = try? await StudioPlanSync.doneSessions(store: store, plan: plan, around: from) else { throw DayMoveFailure.store }
        return try PlanMove.options(plan, from: from, to: to, sessionId: sessionId, today: today, done: done,
                                    library: Dictionary(exercises.map { ($0.id, $0) }) { a, _ in a })
    }

    /// Does it, in this week alone. Nil when it could not be stored; else what the plan's own check changed on top, if anything.
    func moveDay(_ option: PlanMove.Option, in plan: StudioPlan, limits: PlanLimits, repo: any StudioRepository) async -> (done: Bool, notice: String?) {
        let moved = PlanMove.apply(option, to: plan, now: Int(Date().timeIntervalSince1970))
        let (checked, notice) = StudioPlanLogic.checked(moved, studio: self, limits: limits, goals: plan.goals.goals)
        return (await update(checked, repo: repo), notice)
    }

    /// The plan as it was before a change, stored again.
    func putBack(_ plan: StudioPlan, repo: any StudioRepository) async -> Bool {
        var plan = plan
        plan.updatedAt = Int(Date().timeIntervalSince1970)
        return await update(plan, repo: repo)
    }
}
