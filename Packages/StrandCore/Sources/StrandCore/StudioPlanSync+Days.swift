import Foundation
import StrandTraining
import WhoopStore

extension StudioPlanSync {
    /// Whether a plan speaks for the coming days: a followed Studio plan, a programme on its weekdays or open days of the
    /// older running and walking plan. The session for a day without a plan and the question about a pause both ask here.
    public static func followed(store: WhoopStore, today: String) async -> Bool {
        if (try? await store.activeStudioPlan()?.plan) != nil { return true }
        let programs = (try? await store.trainingPrograms()) ?? []
        if programs.contains(where: { $0.isActive && !isCarrier($0) && $0.schedule.values.contains { !$0.isEmpty } }) { return true }
        let rows = (try? await store.plannedDays(from: today, to: StudioDay.add(today, 6), source: nil)) ?? []
        return rows.contains { $0.status.isOpen && ($0.source == .runPlan || $0.source == .walkPlan) }
    }

    /// The sessions of the plan's week around `day` that are done, by their ids in the plan.
    public static func doneSessions(store: WhoopStore, plan: StudioPlan, around day: String) async throws -> Set<String> {
        let rows = try await store.plannedDays(from: StudioDay.add(day, -7), to: StudioDay.add(day, 7), source: .studio)
        guard let week = plan.weekIndex(of: day) else { return [] }
        let prefix = StudioMaterialize.rowId(planId: plan.id, week: week, sessionId: "")
        return Set(rows.filter { $0.status == .done && $0.id.hasPrefix(prefix) }.map { String($0.id.dropFirst(prefix.count)) })
    }
}
