import Foundation

/// The daily goals proposed to someone who has none yet (plan §17i, Q22): a little above the wearer's own last four
/// weeks, rounded to a number a person would pick. Shared by `DailyGoalStarter` and the Android core.
struct DailyGoalStart: Identifiable {
    /// Set once the proposal was answered, either way.
    static let doneKey = "goals.dailyStarterDone"

    let slot: DailyGoalSlot
    let value: Double
    let usual: Double?
    var id: String { slot.rawValue }

    static func suggestions(_ inputs: PeriodGoalInputs, from cutoff: String) -> [DailyGoalStart] {
        func median(_ values: [Double]) -> Double? {
            guard values.count >= 7 else { return nil }
            let sorted = values.sorted()
            return sorted[sorted.count / 2]
        }
        var result: [DailyGoalStart] = []
        let stepDays: [Double] = inputs.stepsByDay.filter { $0.key >= cutoff }.map { Double($0.value) }
        let steps = median(stepDays)
        let stepGoal: Double = steps.map { min(30_000, max(5_000, (($0 * 1.1) / 500).rounded(.up) * 500)) } ?? 10_000
        result.append(DailyGoalStart(slot: .steps, value: stepGoal, usual: steps))
        let nights: [Double] = inputs.days.filter { $0.day >= cutoff }.compactMap { $0.totalSleepMin }.map { $0 / 60 }
        let sleep = median(nights)
        let sleepGoal: Double = sleep.map { max(7, ($0 * 4).rounded() / 4) } ?? 7.5
        result.append(DailyGoalStart(slot: .sleep, value: sleepGoal, usual: sleep))
        let burned: [Double] = inputs.activeKcalByDay.filter { $0.key >= cutoff }.map(\.value)
        if let kcal = median(burned) {
            result.append(DailyGoalStart(slot: .activeCalories, value: max(200, ((kcal * 1.1) / 50).rounded() * 50),
                                         usual: kcal))
        }
        return result
    }

    /// "Usually 8,200 steps", or that the number is only a common place to start.
    func usualLine(format: (Double) -> String) -> String {
        guard let usual else { return String(localized: "A common starting point") }
        let rounded = slot == .sleep ? (usual * 4).rounded() / 4 : (usual / 100).rounded() * 100
        return String(localized: "Usually \(format(rounded))")
    }

    /// Sets the chosen ones; a slot that already has a goal keeps it.
    @MainActor
    static func create(_ chosen: [DailyGoalStart], in store: GoalActionStore, today: String) {
        for item in chosen where item.slot.current(in: store.actions, today: today) == nil {
            store.upsert(GoalAction(title: item.slot.defaultTitle, requirement: item.slot.requirement(item.value), goalIds: []))
        }
    }
}
