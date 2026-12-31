import Foundation
import WhoopStore

/// App-side: applies the matcher's result to the plan store and posts the notifications (`CoachNotifier`).
@MainActor
enum PlanReconciliationCoordinator {
    /// Rebuild the closed loop from the canonical, already cross-source-deduplicated workout feed.
    @discardableResult
    static func reconcile(repo: any CoachDataReading, store suppliedStore: CoachPlanStore? = nil,
                          now: Date = Date()) async -> [PlanReconciliationResolution] {
        let store = suppliedStore ?? CoachPlanStore.shared
        PlanGoalAttributionMigration.runIfNeeded(store: store, goals: CoachGoalStore.shared.goals)
        // Without the heart-rate reconcile: matching keys on `(startTs, endTs, sport)` and never consults HR. `strain` is
        // carried into `completionEvidence`, which no view reads, and only for automatic matches. The
        // display-only HR reconcile would put one query per candidate workout on the launch path for
        // nothing. See `Repository.workoutRows(days:reconcileHrCap:)`.
        let workouts = await repo.planMatchingWorkouts(days: 45)
        for match in store.reconcile(with: workouts, now: now) {
            CoachNotifier.postAutomaticCompletion(proposal: match.proposal, workout: match.workout, now: now)
        }
        CoachNotifier.syncPlanReconciliation(store.reconciliationResolutions, proposals: store.proposals, now: now)
        return store.reconciliationResolutions
    }
}
