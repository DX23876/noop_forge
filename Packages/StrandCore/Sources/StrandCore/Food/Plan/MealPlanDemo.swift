import Foundation
import WhoopStore

/// The states of the meal plan for a photo round, which a real store shows only at certain hours or after certain meals (a fast, a
/// day that is over, a dish that is gone). Debug starts alone ask for it: iPhone `--demo-mealplan <kind>`, Android the Intent
/// extra `demo_mealplan`. Both draw the same day.
///
/// Analysis migration required: no.
public enum MealPlanDemo {
    /// `plan` and `ticked` show what the store holds; the others put today into the state of that name.
    public enum Kind: String, CaseIterable, Sendable {
        case plan, ticked, eaten, gone, conflict, lifted, failed
        case fits, short, over, empty, done, fasting, fastingDay, dayOver, mealsEaten, nothingSuits, noGoal, noFoodTable
    }

    static let goalKcal = 2_300.0, goalProteinG = 130.0

    /// Plans tomorrow in the demo store when nothing is planned yet, so there are dishes to show at any hour.
    public static func prepare(_ kind: Kind, store: WhoopStore, catalog: FoodCatalog = .shared, now: Int, calendar: Calendar, name: (CatalogPhrase) -> String) async {
        guard kind != .empty, let next = calendar.date(byAdding: .day, value: 1, to: Date(timeIntervalSince1970: TimeInterval(now))) else { return }
        let from = MealPlanner.day(now, calendar), through = MealPlanner.day(Int(next.timeIntervalSince1970), calendar)
        if (try? await store.mealPlan(from: through, to: through))?.isEmpty != false {
            _ = try? await MealPlanBook.make([.init(day: through, kcal: goalKcal, proteinG: goalProteinG)], plan: nil, store: store, catalog: catalog, now: now,
                                             calendar: calendar, name: name)
        }
        guard kind == .ticked, let needs = try? await MealPlanBook.shopping(from: from, through: through, plan: nil, store: store, catalog: catalog, now: now,
                                                                            calendar: calendar, name: name) else { return }
        for need in needs { try? await MealPlanBook.tick(need, on: true, through: through, store: store, now: now) }
    }

    /// `days` as read (today first, then tomorrow), with today in the asked state.
    public static func days(_ days: [MealPlanBook.Day], as kind: Kind, now: Int) -> [MealPlanBook.Day] {
        guard kind != .plan, kind != .ticked, kind != .failed, var day = days.first else { return days }
        // Today's own meals once it has some, else tomorrow's dishes at today's times.
        if day.items.isEmpty, let next = days.dropFirst().first {
            day.items = next.items.map { i in var i = i; i.row.day = day.day; i.row.plannedTs -= 86_400; return i }
        }
        let goal = day.goal ?? .init(kcal: goalKcal, proteinG: goalProteinG)
        day.goal = goal; day.missingKcal = 0; day.missingProteinG = 0; day.untilTs = nil; day.lifted = false
        day.items = day.items.map { i in var i = i; i.eaten = false; i.conflict = nil; return i }
        let open = day.items.reduce(MealPlanner.Totals()) { $0 + $1.totals }
        func fill(to kcal: Double) { day.eaten = .init(kcal: max(0, kcal - open.kcal), proteinG: max(0, goal.proteinG - open.proteinG)) }
        fill(to: goal.kcal)
        switch kind {
        case .plan, .ticked, .failed: break
        case .fits: day.state = .fits
        case .short: day.state = .short; day.missingKcal = 240; day.missingProteinG = 18; fill(to: goal.kcal - 240)
        case .over: day.state = .over; fill(to: goal.kcal + 420)
        case .eaten, .gone, .conflict, .lifted:
            day.state = .fits
            if kind == .lifted { day.goal = .init(kcal: DietTargets.weeklyFloorKcal, proteinG: goal.proteinG); day.lifted = true; day.unknownDishes = 2 }
            if kind == .eaten, !day.items.isEmpty { day.items[0].eaten = true; day.eaten = day.eaten + day.items[0].totals }
            if kind == .gone, !day.items.isEmpty { day.items[0].dish = nil }
            if kind == .conflict {
                if !day.items.isEmpty { day.items[0].conflict = .holds }
                if day.items.count > 1 { day.items[1].conflict = .unknown }
            }
        case .mealsEaten:
            day.state = .mealsEaten; day.missingKcal = 310
            day.items = day.items.map { i in var i = i; i.eaten = true; return i }
            day.eaten = .init(kcal: goal.kcal - 310, proteinG: goal.proteinG)
        case .empty, .done, .fasting, .fastingDay, .dayOver, .nothingSuits, .noGoal, .noFoodTable:
            day.items = []
            day.eaten = .init(kcal: goal.kcal * 0.4, proteinG: goal.proteinG * 0.4)
            switch kind {
            case .done: day.state = .done; day.eaten = .init(kcal: goal.kcal, proteinG: goal.proteinG)
            case .fasting: day.state = .fasting; day.untilTs = now + 3 * 3_600
            case .fastingDay: day.state = .fastingDay
            case .dayOver: day.state = .dayOver
            case .nothingSuits: day.state = .nothingSuits
            case .noGoal: day.state = .noGoal; day.goal = nil
            case .noFoodTable: day.state = .noFoodTable
            default: day.state = .empty
            }
        }
        day.planned = day.items.filter { !$0.eaten }.reduce(MealPlanner.Totals()) { $0 + $1.totals }
        return [day] + days.dropFirst()
    }
}
