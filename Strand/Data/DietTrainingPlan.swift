import Foundation
import StrandTraining
import WhoopStore

/// The training planner's days as the diet plan reads them (owner, 2026-11-10): a day counts when the one plan
/// (`PlannedWeek`, Training Load plan Q76) holds strength work or a hard session on it that is still on (not
/// declined, skipped or only suggested), the days that use the most carbohydrate. A moved session counts on the day
/// it moved to. Read by family and intent (`PlannedDay.isTrainingDayForDiet`), never by words in the coach's free
/// text, so the wearer's language cannot change which days count. Passed to the core as `DietTrainingDays.planned`,
/// so the core reads no store. Shared with the Android core (`CoreFood`).
enum DietTrainingPlan {
    /// Days before and after today the planned training days are read for: the diet's expenditure window behind
    /// and the coming weeks the Food page shows ahead.
    static let daysBack = 60
    static let daysAhead = 21

    static func days(store: WhoopStore, today: String, weekStart: TrainingWeekStart) async -> Set<String> {
        let from = PlannedWeek.addDays(today, -daysBack)
        let to = PlannedWeek.addDays(today, daysAhead)
        let plan = (try? await store.trainingPlan(weekStartsOn: weekStart)) ?? TrainingPlan()
        let kinds = Dictionary(((try? await store.trainingPrograms()) ?? []).map { ($0.id, $0.kind) },
                               uniquingKeysWith: { first, _ in first })
        let entries = (try? await store.plannedDays(from: from, to: to)) ?? []
        return days(from: from, to: to, weekStart: weekStart, plan: plan, programKinds: kinds, entries: entries)
    }

    /// The pure half: every day from `from` through `to` whose planned week holds diet training.
    static func days(from: String, to: String, weekStart: TrainingWeekStart, plan: TrainingPlan,
                     programKinds: [UUID: TrainingProgramKind], entries: [PlannedDay]) -> Set<String> {
        var out = Set<String>()
        var cursor = PlannedWeek.weekStart(containing: from, weekStart: weekStart)
        while cursor <= to {
            let week = PlannedWeek.resolve(containing: cursor, weekStart: weekStart, plan: plan,
                                           programKinds: programKinds, entries: entries)
            for day in week.days where day.day >= from && day.day <= to && day.isTrainingDayForDiet {
                out.insert(day.day)
            }
            cursor = PlannedWeek.addDays(cursor, 7)
        }
        return out
    }

    /// The week start the wearer's calendar uses (`Calendar.firstWeekday`: 1 Sunday, 2 Monday).
    static func weekStart(firstWeekday: Int = Calendar.current.firstWeekday) -> TrainingWeekStart {
        firstWeekday == 1 ? .sunday : .monday
    }
}
