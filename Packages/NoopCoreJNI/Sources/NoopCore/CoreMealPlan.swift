import Foundation
import StrandCore
import WhoopStore

/// The meal plan on Android: every `mealPlan.*` operation over the shared `MealPlanBook`. Args every operation takes:
/// `now` (unix seconds) and `timeZone` (IANA id). Days with their goal come as `goals: [{day, kcal, proteinG}]`, as
/// `food.planDayGoal` answered them, and `plan` is the diet plan the food page passes. `imperial` writes amounts in ounces
/// and cups. A refusal answers `{"error": "<MealPlanBook.Refusal>", "text": "..."}`.
enum CoreMealPlan {
    struct IngredientWire: Encodable { var name: String; var grams: Double; var amount: String }
    struct DishWire: Encodable {
        var source: MealPlanner.Source, sourceId: String, name: String, sourceText: String
        var servings: Double, servingsText: String
        var kcal: Double, proteinG: Double, carbsG: Double, fatG: Double
        var motif: FoodGroupMotif?
        var minutes: Int?, minutesText: String?
        var ingredients: [IngredientWire]
        var steps: [String]
    }
    struct ItemWire: Encodable {
        var id: String, slot: String, plannedTs: Int, timeText: String, eaten: Bool, entryIds: [String]
        /// Nil when the pot, the meal or the food behind it is gone; `name` still says what it was.
        var dish: DishWire?
        var name: String
        var goneText: String?
        /// Planned before the wearer left something out: "holds" or "unknown", with the line to show.
        var conflict: MealContents.Verdict?, conflictText: String?
    }
    struct TotalsWire: Encodable {
        var kcal: Double, proteinG: Double, carbsG: Double, fatG: Double
        init(_ t: MealPlanner.Totals) { kcal = t.kcal; proteinG = t.proteinG; carbsG = t.carbsG; fatG = t.fatG }
    }
    struct DayWire: Encodable {
        var day: String, state: MealPlanBook.State, stateText: String
        var goalKcal: Double?, goalProteinG: Double?
        var eaten: TotalsWire, planned: TotalsWire
        var missingKcal: Double, missingProteinG: Double
        var untilTs: Int?
        var items: [ItemWire]
        var unknownText: String?
        /// The plan is made for more than the wearer's own goal.
        var liftedText: String?
        /// Meals to pick by hand (`mealPlan.make` with `slots`), and whether planning again can change anything.
        var pickable: [FoodLog.MealKind]; var replans: Bool
    }
    struct PlanWire: Encodable {
        var title: String; var days: [DayWire]
        /// After `mealPlan.make`: the same dishes came out as before.
        var sameText: String?
        var estimateText: String; var allergyText: String; var citation: String?
    }
    /// The card on the food page: what is planned and not eaten, and whether there is room to plan.
    struct CardWire: Encodable {
        struct Planned: Encodable { var id: String; var slot: String; var name: String }
        var shown: Bool; var roomToPlan: Bool; var planned: [Planned]
    }
    struct ExclusionsWire: Encodable {
        /// A typed word no food goes by: it leaves nothing out, and the page says so.
        struct Unmatched: Encodable { var word: String; var text: String }
        struct Choice: Encodable { var id: MealExclusions.Diet; var text: String; var on: Bool }
        var diets: [Choice]; var foods: [String]; var unmatched: [Unmatched]; var allergyText: String
        /// What the way of eating of the diet plan leaves out by itself.
        var planText: String?
    }
    struct NeedWire: Encodable { var id: String; var name: String; var grams: Double; var amount: String; var motif: FoodGroupMotif?; var ticked: Bool }
    struct ListWire: Encodable { var title: String; var items: [NeedWire]; var noteText: String }

    static func dish(_ d: MealPlanner.Dish, _ servings: Double, imperial: Bool) -> DishWire {
        let t = MealPlanner.Totals.of(d, servings), recipe = d.source == .recipe ? MealRecipes.recipe(d.sourceId) : nil
        let ingredients = MealPlanShow.ingredients(d, servings: servings, imperial: imperial, name: { CorePhrase.text($0) })
            .map { IngredientWire(name: $0.name, grams: $0.grams, amount: CorePhrase.text($0.amount)) }
        return DishWire(source: d.source, sourceId: d.sourceId, name: d.name, sourceText: CorePhrase.text(MealPlanText.source(d.source)), servings: servings,
                        servingsText: CorePhrase.text(MealPlanText.servings(servings)), kcal: t.kcal, proteinG: t.proteinG, carbsG: t.carbsG, fatG: t.fatG,
                        motif: MealPlanShow.motif(d),
                        minutes: recipe?.minutes, minutesText: recipe.map { CorePhrase.text(MealPlanText.minutes($0.minutes)) },
                        ingredients: ingredients, steps: recipe?.steps.map(CorePhrase.text) ?? [])
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, catalog: FoodCatalog = .shared) async -> String {
        let clock = CoreClock(args), now = clock.now, imperial = args["imperial"] as? Bool ?? false
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = clock.timeZone
        func number(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        func string(_ k: String) -> String? { args[k] as? String }
        let name: (CatalogPhrase) -> String = { CorePhrase.text($0) }
        let plan = DietPlan.decode(string("plan"))
        let goals = (args["goals"] as? [[String: Any]] ?? []).compactMap { g -> MealPlanBook.DayGoal? in
            guard let day = g["day"] as? String, WallClock.weekday(day) != nil else { return nil }
            return .init(day: day, kcal: (g["kcal"] as? NSNumber)?.doubleValue, proteinG: (g["proteinG"] as? NSNumber)?.doubleValue)
        }
        // `demo`: a debug start asks for one state of the page (`MealPlanDemo`).
        let demo = string("demo").flatMap(MealPlanDemo.Kind.init(rawValue:))
        func wire(_ days: [MealPlanBook.Day], sameText: String? = nil) -> String {
            // The clock the wearer chose, for the sentence and for each meal.
            let clockText = DateFormatter()
            clockText.locale = Locale(identifier: "en_US_POSIX")
            clockText.timeZone = clock.timeZone; clockText.dateFormat = AppClock.uses24Hour ? "HH:mm" : "h:mm a"
            func time(_ ts: Int) -> String { clockText.string(from: Date(timeIntervalSince1970: TimeInterval(ts))) }
            return CoreRead.json(PlanWire(title: name(MealPlanText.title), days: days.map { d in
                DayWire(day: d.day, state: d.state, stateText: name(MealPlanText.state(d, until: d.untilTs.map(time))),
                        goalKcal: d.goal?.kcal, goalProteinG: d.goal?.proteinG, eaten: .init(d.eaten), planned: .init(d.planned),
                        missingKcal: d.missingKcal, missingProteinG: d.missingProteinG, untilTs: d.untilTs,
                        items: d.items.map { i in
                            ItemWire(id: i.id, slot: i.row.slot, plannedTs: i.row.plannedTs, timeText: time(i.row.plannedTs), eaten: i.eaten, entryIds: i.row.entryIds,
                                     dish: i.dish.map { dish($0, i.row.servings, imperial: imperial) }, name: i.dish?.name ?? i.row.name,
                                     goneText: i.dish == nil && !i.eaten ? name(MealPlanText.refusal(.gone)) : nil,
                                     conflict: i.conflict, conflictText: i.conflict.flatMap(MealPlanText.conflict).map(name))
                        }, unknownText: MealPlanText.unknown(d.unknownDishes).map(name), liftedText: MealPlanText.lifted(d).map(name),
                        pickable: MealPlanShow.pickable(d.state), replans: MealPlanShow.replans(d))
            }, sameText: sameText, estimateText: name(MealPlanText.estimate), allergyText: name(MealPlanText.allergy), citation: FoodCatalog.bundledMeta()?.citation))
        }
        func read() async throws -> String {
            let days = try await MealPlanBook.read(goals, plan: plan, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
            return wire(demo.map { MealPlanDemo.days(days, as: $0, now: now) } ?? days)
        }
        do {
            switch op {
            case "mealPlan.read":
                if let demo {
                    if demo == .failed { return #"{"error":"read"}"# }
                    await MealPlanDemo.prepare(demo, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
                }
                return try await read()
            case "mealPlan.make":
                // `slots`: the meals the wearer picked, whatever the clock says. Answers like `mealPlan.read`.
                let before = try await MealPlanBook.read(goals, plan: plan, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
                let made = try await MealPlanBook.make(goals, plan: plan, store: store, catalog: catalog, now: now, calendar: calendar,
                                                       slots: (args["slots"] as? [String])?.compactMap(FoodLog.MealKind.init(rawValue:)), name: name)
                let same = made.contains { m in before.contains { $0.day == m.day && MealPlanShow.replans($0) && MealPlanShow.same($0, m) } }
                return wire(made, sameText: same ? name(MealPlanText.same) : nil)
            case "mealPlan.card":
                // {day, goalKcal, eatenKcal}, as the food page shows them.
                let c = await MealPlanShow.card(day: string("day") ?? MealPlanner.day(now, calendar), goalKcal: number("goalKcal"), eatenKcal: number("eatenKcal") ?? 0, store: store)
                return CoreRead.json(CardWire(shown: c.shown, roomToPlan: c.roomToPlan, planned: c.planned.map { .init(id: $0.id, slot: $0.slot, name: $0.name) }))
            case "mealPlan.alternatives":
                guard let id = string("id"), let goal = goals.first else { return #"{"error":"args"}"# }
                let meals = try await MealPlanBook.alternatives(id: id, goal: goal, plan: plan, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
                return CoreRead.json(["dishes": meals.map { (m: MealPlanner.Meal) -> DishWire in dish(m.dish, m.servings, imperial: imperial) }])
            case "mealPlan.swap":
                // {id, source, sourceId, servings}: one of the dishes `mealPlan.alternatives` answered, or none of the
                // three for the best one.
                guard let id = string("id"), let goal = goals.first else { return #"{"error":"args"}"# }
                let meals = try await MealPlanBook.alternatives(id: id, goal: goal, plan: plan, store: store, catalog: catalog, now: now, calendar: calendar, limit: .max, name: name)
                let key = string("sourceId")
                guard var meal = key == nil ? meals.first : meals.first(where: { $0.dish.sourceId == key && $0.dish.source.rawValue == string("source") }) else { throw MealPlanBook.Refusal.gone }
                if let servings = number("servings") { meal.servings = servings }
                try await MealPlanBook.swap(id: id, to: meal, store: store, now: now)
                return try await read()
            case "mealPlan.servings":
                guard let id = string("id"), let servings = number("servings") else { return #"{"error":"args"}"# }
                try await MealPlanBook.setServings(id: id, servings, store: store, now: now)
                return try await read()
            case "mealPlan.remove":
                guard let id = string("id") else { return #"{"error":"args"}"# }
                try await MealPlanBook.remove(id: id, store: store)
                return try await read()
            case "mealPlan.eat":
                // {id, at}: logs it and answers the entries as `food.*` does, for the health store.
                guard let id = string("id") else { return #"{"error":"args"}"# }
                let entries = try await MealPlanBook.eat(id: id, at: number("at").map { Int($0) } ?? now, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
                return CoreRead.json(["entries": entries.map { CoreFood.EntryWire($0) }])
            case "mealPlan.exclusions", "mealPlan.setExclusions":
                if op == "mealPlan.setExclusions" {
                    guard let diets = args["diets"] as? [String], let foods = args["foods"] as? [String] else { return #"{"error":"args"}"# }
                    let known = diets.compactMap(MealExclusions.Diet.init(rawValue:))
                    guard known.count == diets.count else { return #"{"error":"args"}"# }
                    try await MealPlanBook.setExclusions(.init(diets: Set(known), foods: foods), store: store, now: now)
                }
                let e = try await MealPlanBook.exclusions(store: store)
                return CoreRead.json(ExclusionsWire(diets: MealExclusions.Diet.allCases.map { .init(id: $0, text: name(MealPlanText.diet($0)), on: e.diets.contains($0)) },
                                                    foods: e.foods, unmatched: await MealPlanBook.unmatchedWords(e, catalog: catalog, name: name).map { .init(word: $0, text: name(MealPlanText.unmatched($0))) },
                                                    allergyText: name(MealPlanText.allergy), planText: MealPlanText.fromPlan(plan?.addon).map(name)))
            case "mealPlan.shopping", "mealPlan.tick":
                // {from, through}, today without them; `mealPlan.tick` also takes {id, on}.
                let today = MealPlanner.day(now, calendar), from = string("from") ?? today, through = string("through") ?? from
                if let demo {
                    if demo == .failed { return #"{"error":"read"}"# }
                    if op == "mealPlan.shopping" { await MealPlanDemo.prepare(demo, store: store, catalog: catalog, now: now, calendar: calendar, name: name) }
                }
                func list() async throws -> [MealPlanBook.Need] {
                    try await MealPlanBook.shopping(from: from, through: through, plan: plan, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
                }
                if op == "mealPlan.tick" {
                    guard let need = try await list().first(where: { $0.id == string("id") }), let on = args["on"] as? Bool else { return #"{"error":"args"}"# }
                    try await MealPlanBook.tick(need, on: on, through: through, store: store, now: now)
                }
                return CoreRead.json(ListWire(title: name(MealPlanText.shopping), items: try await list().map {
                    NeedWire(id: $0.id, name: $0.name, grams: $0.grams, amount: name(MealAmount.phrase($0.grams, unit: $0.unit, imperial: imperial, shopping: true)), motif: $0.motif, ticked: $0.ticked)
                }, noteText: name(MealPlanText.shoppingNote)))
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch let r as MealPlanBook.Refusal {
            return CoreRead.json(["error": r.rawValue, "text": name(MealPlanText.refusal(r))] as [String: String])
        } catch {
            // What the wearer leaves out could not be read or a change not be written: nothing is planned or shown then.
            return #"{"error":"write"}"#
        }
    }
}
