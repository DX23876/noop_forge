import Foundation
import WhoopStore

// MealPlanBook.swift: the meal plan over the store, for both phones.
//
// The host passes the goal of each day as its food page shows it (`FoodTargets.dayGoal`), so there is no second reading of
// that number, and `name`, its translation of a catalogue phrase. Nothing here writes to the food log except `eat`, which
// runs on the wearer's tap and logs through the same functions as every other meal.
//
// Analysis migration required: no.

public enum MealPlanBook {
    /// One day to plan or to show, with its goal.
    public struct DayGoal: Equatable, Sendable {
        public var day: String
        public var kcal: Double?
        public var proteinG: Double?
        public init(day: String, kcal: Double?, proteinG: Double?) { self.day = day; self.kcal = kcal; self.proteinG = proteinG }
    }

    public enum State: String, CaseIterable, Codable, Sendable {
        /// Eaten and planned meet the goal.
        case fits
        /// Meals are planned and something is still missing (`missingKcal`, `missingProteinG`).
        case short
        /// Eaten and planned are above what the goal allows, after a change by hand or more food than planned.
        case over
        /// Nothing is planned yet.
        case empty
        /// The day's goal is eaten.
        case done
        /// The wearer fasts; `untilTs` when the fast has an end.
        case fasting
        /// A fasting day of the diet plan without calories.
        case fastingDay
        /// The last meal of today is over.
        case dayOver
        /// Every meal of the day is eaten and calories are left (`missingKcal`).
        case mealsEaten
        /// Nothing suits: too much is left out, or no dish fits what is left.
        case nothingSuits
        case noGoal
        /// The food table is not there.
        case noFoodTable
    }

    public struct Item: Equatable, Sendable, Identifiable {
        public var row: MealPlanRow
        /// Nil when the pot, the meal or the food is gone, or the pot is empty by now.
        public var dish: MealPlanner.Dish?
        public var eaten: Bool
        /// Planned before the wearer left something out: `.holds` or `.unknown` for what they leave out now. Nil when the
        /// dish passes, is eaten or is gone. Such a meal stays until the wearer changes it; its food is on no shopping list.
        public var conflict: MealContents.Verdict?
        public var id: String { row.id }
        public var totals: MealPlanner.Totals { dish.map { .of($0, row.servings) } ?? .init() }
    }

    public struct Day: Equatable, Sendable {
        public var day: String
        public var state: State
        public var goal: MealPlanner.Goal?
        public var eaten: MealPlanner.Totals
        /// What is planned and not eaten.
        public var planned: MealPlanner.Totals
        public var items: [Item]
        public var missingKcal: Double = 0
        public var missingProteinG: Double = 0
        public var untilTs: Int?
        /// The wearer's own dishes left out because it is not known what is in them.
        public var unknownDishes: Int = 0
        /// The wearer's own goal is below what a plan is made for (`MealPlanner.Goal.day`), so `goal` is the higher one.
        public var lifted: Bool = false
    }

    // MARK: What is left out

    /// Throws when they cannot be read: "nothing is left out" must never be the answer to a failed read.
    public static func exclusions(store: WhoopStore) async throws -> MealExclusions {
        let rows = try await store.mealPlanExclusions()
        return MealExclusions(diets: Set(rows.filter { $0.kind == "diet" }.compactMap { .init(rawValue: $0.value) }),
                              foods: rows.filter { $0.kind == "food" }.map(\.value))
    }

    public static func setExclusions(_ e: MealExclusions, store: WhoopStore, now: Int) async throws {
        try await store.setMealPlanExclusions(e.diets.map { ("diet", $0.rawValue) }.sorted { $0.1 < $1.1 } + e.foods.map { ("food", $0) }, at: now)
    }

    /// The typed words that match no food the app knows and so leave nothing out.
    public static func unmatchedWords(_ e: MealExclusions, catalog: FoodCatalog = .shared, name: (CatalogPhrase) -> String) async -> [String] {
        guard !e.foods.isEmpty else { return [] }
        if await catalog.item(id: MealRecipes.foods[0].foodId) == nil { try? await catalog.prepareBundled() }
        return e.unmatched(in: MealRecipes.foods.map { [$0.name.key, name($0.name)] } + Array(await catalog.tableNames().values))
    }

    // MARK: Dishes

    /// Every dish by its source, before anything is left out.
    struct Kitchen { var dishes: [MealPlanner.Dish]; var hasTable: Bool; var pots: [String: FoodRecipe]; var meals: [String: FoodSavedMeal]; var foods: [String: (item: FoodItem, grams: Double)]; var table: [String: [String]] }

    static func recipeDishes(catalog: FoodCatalog, name: (CatalogPhrase) -> String) async -> [MealPlanner.Dish] {
        var foods: [String: FoodItem] = [:]
        for f in MealRecipes.foods {
            if foods.isEmpty, await catalog.item(id: f.foodId) == nil { try? await catalog.prepareBundled() }
            guard let item = await catalog.item(id: f.foodId) else { return [] }
            foods[f.foodId] = item
        }
        return MealRecipes.all.map { r in
            MealPlanner.Dish(source: .recipe, sourceId: r.id, name: name(r.name), items: r.ingredients.compactMap { i in
                foods[i.food.foodId].map { FoodRecipe.Item(foodId: $0.id, name: $0.name, grams: i.grams, per100g: $0.per100g.stored) }
            }, slots: r.slots)
        }
    }

    /// `planned`: favourites already on the plan. They are in the kitchen whatever is said of new snacks, so a planned one
    /// can always be shown and logged.
    static func kitchen(store: WhoopStore, catalog: FoodCatalog, history: [FoodLogEntry], planned: Set<String> = [], calendar: Calendar, name: (CatalogPhrase) -> String) async -> Kitchen {
        let recipes = await recipeDishes(catalog: catalog, name: name)
        let pots = ((try? await store.foodRecipes()) ?? []).filter { !$0.hidden && $0.servings > 0 }
        let meals = (try? await store.foodMeals()) ?? [], favourites = (try? await store.foodFavourites()) ?? []
        let recent = Dictionary(((try? await store.recentFoods(limit: 400)) ?? []).map { ($0.foodId, $0) }, uniquingKeysWith: { a, _ in a })
        // Which meal of the day a dish was eaten as; lunch and dinner count as one.
        let logged = Dictionary(grouping: history, by: \.day).values.flatMap { FoodLog.meals($0, calendar: calendar) }
        func slots(kcal: Double, _ holds: (FoodLog.Meal) -> Bool) -> Set<FoodLog.MealKind> {
            var out = Set(logged.filter(holds).map(\.kind))
            if out.isEmpty { out = kcal < 250 ? [.snack] : [.lunch, .dinner] }
            return out.isDisjoint(with: [.lunch, .dinner]) ? out : out.union([.lunch, .dinner])
        }
        var dishes = recipes, foods: [String: (item: FoodItem, grams: Double)] = [:]
        for m in meals {
            let ids = Set(m.items.compactMap(\.foodId)), kcal = FoodLog.kcal(of: m)
            dishes.append(.init(source: .meal, sourceId: m.id, name: m.name, items: m.items, slots: slots(kcal: kcal) { !ids.isEmpty && ids.isSubset(of: $0.entries.compactMap(\.foodId)) }))
        }
        for p in pots {
            let one = p.items.map { FoodRecipe.Item(foodId: $0.foodId, name: $0.name, grams: $0.grams / p.servings, per100g: $0.per100g) }
            let kcal = one.reduce(0) { $0 + ($1.per100g["energy_kcal"] ?? 0) * $1.grams / 100 }
            dishes.append(.init(source: .pot, sourceId: p.id, name: p.name, items: one, slots: slots(kcal: kcal) { $0.entries.contains { $0.recipeId == p.id } }, available: FoodPot.left(in: p)))
        }
        let kept = favourites.map(\.foodId) + planned.subtracting(favourites.map(\.foodId)).sorted()
        for f in kept {
            // A favourite is a snack when the wearer eats it as one, or when it is a fruit or a dairy food: oil is a
            // favourite too.
            let asSnack = logged.contains { $0.kind == .snack && $0.entries.contains { $0.foodId == f } }
            guard let item = await FoodLibrary.item(store: store, catalog: catalog, id: f), item.source != .recipe,
                  asSnack || planned.contains(f) || [.fruit, .dairy].contains(FoodGroupMotif.forFoodId(f)),
                  let grams = recent[f]?.grams ?? item.servingG, grams > 0 else { continue }
            foods[f] = (item, grams)
            dishes.append(.init(source: .favourite, sourceId: f, name: item.name, items: [.init(foodId: item.id, name: item.name, grams: grams, per100g: item.per100g.stored)], slots: [.snack]))
        }
        // Both names of every food of the table, and for the recipes' foods the words the app shows.
        var table = await catalog.tableNames(Set(dishes.flatMap(\.items).compactMap(\.foodId)))
        for f in MealRecipes.foods { table[f.foodId, default: []] += [f.name.key, name(f.name)] }
        return Kitchen(dishes: dishes, hasTable: !recipes.isEmpty, pots: Dictionary(uniqueKeysWithValues: pots.map { ($0.id, $0) }),
                       meals: Dictionary(uniqueKeysWithValues: meals.map { ($0.id, $0) }), foods: foods, table: table)
    }

    /// What the wearer leaves out says of each dish, by `key`.
    static func verdicts(_ k: Kitchen, _ e: MealExclusions, plan: DietPlan?) -> [String: MealContents.Verdict] {
        let (exclusions, contents) = e.adding(plan?.addon)
        return Dictionary(k.dishes.map { d in
            (key(d.source.rawValue, d.sourceId), exclusions.isEmpty && contents.isEmpty ? .free : MealContents.verdict(d.items, contents: contents, exclusions: exclusions, table: k.table))
        }, uniquingKeysWith: { a, _ in a })
    }
    static func key(_ source: String, _ id: String) -> String { "\(source):\(id)" }

    // MARK: Reading

    struct Desk { var kitchen: Kitchen; var verdicts: [String: MealContents.Verdict]; var allowed: [MealPlanner.Dish]; var unknown: Int; var rows: [MealPlanRow]; var history: [FoodLogEntry]; var fast: FastingWindow?; var today: String }

    static func desk(store: WhoopStore, catalog: FoodCatalog, plan: DietPlan?, now: Int, calendar: Calendar, through: String, name: (CatalogPhrase) -> String) async throws -> Desk {
        let today = MealPlanner.day(now, calendar), from = MealPlanner.day(now - 60 * 86_400, calendar)
        let history = (try? await store.foodLogEntries(from: from, to: max(today, through))) ?? []
        let rows = try await store.mealPlan(from: from, to: "9999-12-31")
        let kitchen = await kitchen(store: store, catalog: catalog, history: history, planned: Set(rows.filter { $0.source == MealPlanner.Source.favourite.rawValue }.map(\.sourceId)), calendar: calendar, name: name)
        let verdicts = verdicts(kitchen, try await exclusions(store: store), plan: plan)
        func verdict(_ d: MealPlanner.Dish) -> MealContents.Verdict { verdicts[key(d.source.rawValue, d.sourceId)] ?? .unknown }
        let favourites = Set(((try? await store.foodFavourites()) ?? []).map(\.foodId))
        // A favourite taken off the list is still planned, but not planned anew.
        let own = kitchen.dishes.filter { $0.source != .favourite || favourites.contains($0.sourceId) }
        return Desk(kitchen: kitchen, verdicts: verdicts, allowed: own.filter { verdict($0) == .free }, unknown: own.filter { verdict($0) == .unknown }.count, rows: rows, history: history,
                    fast: try? await store.runningFast(), today: today)
    }

    private static func items(_ rows: [MealPlanRow], _ d: Desk) -> [Item] {
        let logged = Set(d.history.map(\.id))
        return rows.map { r in
            let dish = d.kitchen.dishes.first { $0.source.rawValue == r.source && $0.sourceId == r.sourceId }, eaten = r.entryIds.contains(where: logged.contains)
            let verdict = dish == nil || eaten ? nil : d.verdicts[key(r.source, r.sourceId)]
            return Item(row: r, dish: dish, eaten: eaten, conflict: verdict == .free ? nil : verdict)
        }
    }

    private static func eaten(_ day: String, _ d: Desk, store: WhoopStore) async -> (totals: MealPlanner.Totals, slots: Set<FoodLog.MealKind>, meals: [FoodLog.Meal]) {
        let entries = d.history.filter { $0.day == day }, sum = NutrientAmounts.sum(entries.map { NutrientAmounts(stored: $0.totals) })
        var totals = MealPlanner.Totals(kcal: sum[.energyKcal] ?? 0, proteinG: sum[.proteinG] ?? 0, carbsG: sum[.carbsG] ?? 0, fatG: sum[.fatG] ?? 0)
        // The day's calories may stand above the food log's (a typed value, an import): then those count, as on the page.
        if let other = await FoodLog.otherIntake(store: store, day) { totals.kcal = other.kcal }
        let meals = FoodLog.meals(entries)
        // A coffee with milk is no breakfast.
        return (totals, Set(meals.filter { ($0.totals[.energyKcal] ?? 0) >= MealPlanner.leastKcal }.map(\.kind)), meals)
    }

    private static func fastSpan(_ f: FastingWindow?) -> (start: Int, end: Int?)? { f.map { ($0.startTs, $0.targetMinutes.map { m in f!.startTs + m * 60 }) } }

    /// The day as it stands: what is planned, what of it is eaten, and whether it still fits.
    static func view(_ g: DayGoal, _ d: Desk, plan: DietPlan?, store: WhoopStore, now: Int, calendar: Calendar) async -> Day {
        let rows = d.rows.filter { $0.day == g.day }, items = items(rows, d), eaten = await eaten(g.day, d, store: store)
        let planned = items.filter { !$0.eaten }.reduce(MealPlanner.Totals()) { $0 + $1.totals }
        var out = Day(day: g.day, state: .noGoal, goal: nil, eaten: eaten.totals, planned: planned, items: items, unknownDishes: d.unknown)
        guard let kcal = g.kcal, kcal.isFinite, kcal >= 0 else { return out }
        let goal = MealPlanner.Goal.day(kcal: kcal, proteinG: max(0, g.proteinG ?? 0), plan: plan)
        out.goal = goal
        out.lifted = goal.kcal > kcal + 0.5
        let total = eaten.totals + planned, open = items.contains { !$0.eaten }
        let m = MealPlanner.missing(total, goal)
        out.missingKcal = m.kcal; out.missingProteinG = m.protein
        if goal.kcal < MealPlanner.leastKcal { out.state = .fastingDay; return out }
        if total.kcal > goal.kcal * (1 + MealPlanner.tolerance) + 0.5, open { out.state = .over; return out }
        if m == (0, 0) { out.state = open ? .fits : .done; return out }
        if goal.kcal - eaten.totals.kcal < MealPlanner.leastKcal, !open { out.state = .done; return out }
        if open { out.state = .short; return out }
        out.state = .empty
        if MealPlanner.openSlots(day: g.day, now: now, calendar: calendar, eaten: []).isEmpty { out.state = .dayOver; return out }
        if MealPlanner.openSlots(day: g.day, now: now, calendar: calendar, eaten: eaten.slots).isEmpty { out.state = .mealsEaten; return out }
        if MealPlanner.openSlots(day: g.day, now: now, calendar: calendar, eaten: eaten.slots, fast: fastSpan(d.fast)).isEmpty, d.fast != nil {
            out.state = .fasting
            out.untilTs = fastSpan(d.fast)?.end
        }
        return out
    }

    public static func read(_ goals: [DayGoal], plan: DietPlan?, store: WhoopStore, catalog: FoodCatalog = .shared, now: Int, calendar: Calendar,
                            name: (CatalogPhrase) -> String) async throws -> [Day] {
        let d = try await desk(store: store, catalog: catalog, plan: plan, now: now, calendar: calendar, through: goals.map(\.day).max() ?? "", name: name)
        var out: [Day] = []
        for g in goals { out.append(await view(g, d, plan: plan, store: store, now: now, calendar: calendar)) }
        return out
    }

    // MARK: Planning

    /// Plans the open meals of each day and keeps the plan. What is eaten stays, what was planned and not eaten is
    /// replaced. `slots`: the meals the wearer wants, whatever the clock says.
    public static func make(_ goals: [DayGoal], plan: DietPlan?, store: WhoopStore, catalog: FoodCatalog = .shared, now: Int, calendar: Calendar,
                            slots: [FoodLog.MealKind]? = nil, name: (CatalogPhrase) -> String) async throws -> [Day] {
        let goals = goals.sorted { $0.day < $1.day }
        var d = try await desk(store: store, catalog: catalog, plan: plan, now: now, calendar: calendar, through: goals.last?.day ?? "", name: name)
        try await store.pruneMealPlan(before: MealPlanner.day(now - 30 * 86_400, calendar))
        var out: [Day] = []
        for g in goals where g.day >= d.today {
            let old = items(d.rows.filter { $0.day == g.day }, d).filter { !$0.eaten }.map(\.row)
            d.rows.removeAll { r in old.contains { $0.id == r.id } }
            var day = await view(g, d, plan: plan, store: store, now: now, calendar: calendar)
            // Meals the wearer picked are planned after the usual hours and beside eaten ones too, and stay picked when the
            // day is planned again.
            let late = day.state == .dayOver || day.state == .mealsEaten
            let slots = slots ?? (late && !old.isEmpty ? old.compactMap { FoodLog.MealKind(rawValue: $0.slot) } : nil)
            let picked = late && slots?.isEmpty == false
            guard day.state == .empty || picked, let goal = day.goal else {
                try await store.saveMealPlan([], removing: old.map(\.id))
                out.append(day); continue
            }
            let eaten = await eaten(g.day, d, store: store)
            let open = MealPlanner.openSlots(day: g.day, now: now, calendar: calendar, eaten: picked ? [] : eaten.slots, chosen: slots, fast: fastSpan(d.fast))
            let request = MealPlanner.Request(day: g.day, goal: goal, fixed: eaten.totals, open: open.map(\.kind), dishes: available(d, for: g.day), recent: recent(d, around: g.day, calendar: calendar))
            let found = MealPlanner.plan(request)
            let rows = found.meals.map { m in
                MealPlanRow(id: UUID().uuidString, day: g.day, slot: m.slot.rawValue, source: m.dish.source.rawValue, sourceId: m.dish.sourceId, name: m.dish.name,
                            servings: m.servings, plannedTs: open.first { $0.kind == m.slot }?.ts ?? now, createdTs: now, updatedTs: now)
            }
            try await store.saveMealPlan(rows, removing: old.map(\.id))
            d.rows += rows
            day = await view(g, d, plan: plan, store: store, now: now, calendar: calendar)
            if rows.isEmpty { day.state = d.kitchen.hasTable || !d.allowed.isEmpty ? .nothingSuits : .noFoodTable }
            out.append(day)
        }
        return out
    }

    /// The allowed dishes, a pot with what other planned days leave of it.
    private static func available(_ d: Desk, for day: String, except id: String? = nil) -> [MealPlanner.Dish] {
        let open = items(d.rows.filter { $0.day >= d.today && $0.id != id && $0.source == MealPlanner.Source.pot.rawValue }, d).filter { !$0.eaten }
        return d.allowed.map { dish in
            var dish = dish
            if let a = dish.available { dish.available = a - open.filter { $0.row.sourceId == dish.sourceId }.reduce(0) { $0 + $1.row.servings } }
            return dish
        }
    }

    /// Dishes planned within two days of `day`, and pots eaten in that time.
    private static func recent(_ d: Desk, around day: String, calendar: Calendar) -> Set<String> {
        func number(_ key: String) -> Int { WeightSeries.date(forDay: key).map { Int(($0.timeIntervalSince1970 / 86_400).rounded()) } ?? 0 }
        let n = number(day)
        return Set(d.rows.filter { abs(number($0.day) - n) <= 2 }.map { "\($0.source):\($0.sourceId)" }
            + d.history.filter { abs(number($0.day) - n) <= 2 }.compactMap(\.recipeId).map { "pot:\($0)" })
    }

    // MARK: Changing

    public enum Refusal: String, Error, Codable, CaseIterable, Sendable { case gone, eaten, otherDay, servings, notSaved }

    private static func open(_ id: String, store: WhoopStore) async throws -> MealPlanRow {
        guard let row = try await store.mealPlanItem(id: id) else { throw Refusal.gone }
        if !row.entryIds.isEmpty, !(try await store.foodLogEntries(ids: row.entryIds)).isEmpty { throw Refusal.eaten }
        return row
    }

    /// Other dishes for one planned meal, best first, with the rest of the day as it is.
    public static func alternatives(id: String, goal g: DayGoal, plan: DietPlan?, store: WhoopStore, catalog: FoodCatalog = .shared, now: Int, calendar: Calendar,
                                    limit: Int = 6, name: (CatalogPhrase) -> String) async throws -> [MealPlanner.Meal] {
        let row = try await open(id, store: store)
        guard row.day == g.day, let slot = FoodLog.MealKind(rawValue: row.slot) else { throw Refusal.gone }
        let d = try await desk(store: store, catalog: catalog, plan: plan, now: now, calendar: calendar, through: g.day, name: name)
        let mine = items(d.rows.filter { $0.day == g.day }, d), others = mine.filter { $0.id != id }
        let fixed = await eaten(g.day, d, store: store).totals + others.filter { !$0.eaten }.reduce(MealPlanner.Totals()) { $0 + $1.totals }
        let goal = MealPlanner.Goal.day(kcal: g.kcal ?? 0, proteinG: max(0, g.proteinG ?? 0), plan: plan)
        let target = mine.first { $0.id == id }?.totals.kcal ?? 0
        return MealPlanner.alternatives(.init(day: g.day, goal: goal, fixed: fixed, open: [slot], dishes: available(d, for: g.day, except: id), recent: recent(d, around: g.day, calendar: calendar)),
                                        slot: slot, without: Set(mine.map { "\($0.row.source):\($0.row.sourceId)" }), target: target, limit: limit)
    }

    /// Puts another dish in place of a planned one.
    public static func swap(id: String, to meal: MealPlanner.Meal, store: WhoopStore, now: Int) async throws {
        var row = try await open(id, store: store)
        guard meal.servings.isFinite, (0.25...10).contains(meal.servings) else { throw Refusal.servings }
        row.source = meal.dish.source.rawValue; row.sourceId = meal.dish.sourceId; row.name = meal.dish.name; row.servings = meal.servings
        row.entryIds = []; row.updatedTs = now
        try await store.saveMealPlan([row])
    }

    public static func setServings(id: String, _ servings: Double, store: WhoopStore, now: Int) async throws {
        var row = try await open(id, store: store)
        guard servings.isFinite, (0.25...10).contains(servings) else { throw Refusal.servings }
        row.servings = servings; row.updatedTs = now
        try await store.saveMealPlan([row])
    }

    public static func remove(id: String, store: WhoopStore) async throws { try await store.saveMealPlan([], removing: [id]) }

    /// The wearer ate it: logs the meal at `at` and returns the entries for the health store, as every logging does. A
    /// recipe and a pot go in as one dish with each ingredient. Taken back by deleting it from the food log. A second tap
    /// while the first is still being written is refused, and what was logged is taken back when the plan cannot say so.
    public static func eat(id: String, at: Int, store: WhoopStore, catalog: FoodCatalog = .shared, now: Int, calendar: Calendar,
                           name: (CatalogPhrase) -> String) async throws -> [FoodLogEntry] {
        guard await underWay.begin(id) else { throw Refusal.eaten }
        do {
            let entries = try await log(id: id, at: at, store: store, catalog: catalog, now: now, calendar: calendar, name: name)
            await underWay.end(id)
            return entries
        } catch {
            await underWay.end(id)
            throw error
        }
    }

    private actor UnderWay {
        private var ids: Set<String> = []
        func begin(_ id: String) -> Bool { ids.insert(id).inserted }
        func end(_ id: String) { ids.remove(id) }
    }
    private static let underWay = UnderWay()

    private static func log(id: String, at: Int, store: WhoopStore, catalog: FoodCatalog, now: Int, calendar: Calendar,
                            name: (CatalogPhrase) -> String) async throws -> [FoodLogEntry] {
        var row = try await open(id, store: store)
        let date = Date(timeIntervalSince1970: TimeInterval(at)), stamp = Date(timeIntervalSince1970: TimeInterval(now)), kind = FoodLog.MealKind(rawValue: row.slot)
        guard MealPlanner.day(at, calendar) == row.day else { throw Refusal.otherDay }
        let k = await kitchen(store: store, catalog: catalog, history: [], planned: row.source == MealPlanner.Source.favourite.rawValue ? [row.sourceId] : [], calendar: calendar, name: name)
        guard let dish = k.dishes.first(where: { $0.source.rawValue == row.source && $0.sourceId == row.sourceId }) else { throw Refusal.gone }
        var entries: [FoodLogEntry]?
        switch dish.source {
        case .recipe:
            let items = dish.items.map { FoodRecipe.Item(foodId: $0.foodId, name: $0.name, grams: $0.grams * row.servings, per100g: $0.per100g) }
            var plate = await FoodBlockImport.samePot(store: store, name: dish.name, servings: 1, items: items, hidden: true)
            if plate == nil {
                let made = FoodRecipe(id: UUID().uuidString, name: dish.name, servings: 1, items: items, createdAt: now, updatedAt: now, hidden: true)
                if (try? await store.saveFoodRecipe(made)) == true { plate = made }
            }
            if let plate { entries = await FoodPot.log(store: store, recipe: plate, servings: 1, at: date, meal: kind, now: stamp) }
        case .pot:
            guard let pot = k.pots[dish.sourceId] else { throw Refusal.gone }
            entries = await FoodPot.log(store: store, recipe: pot, servings: row.servings, at: date, meal: kind, now: stamp)
        case .meal:
            guard var meal = k.meals[dish.sourceId] else { throw Refusal.gone }
            meal.items = meal.items.map { var i = $0; i.grams *= row.servings; return i }
            let made = FoodLog.entries(of: meal, at: date, kind: kind, now: stamp)
            if await FoodLog.save(store: store, made) { entries = made }
        case .favourite:
            guard let food = k.foods[dish.sourceId] else { throw Refusal.gone }
            let made = [FoodLog.entry(for: food.item, grams: food.grams * row.servings, at: date, origin: .search, meal: kind, now: stamp)]
            if await FoodLog.save(store: store, made) { entries = made }
        }
        guard let entries, !entries.isEmpty else { throw Refusal.notSaved }
        row.entryIds = entries.map(\.id); row.updatedTs = now
        do { try await store.saveMealPlan([row]) } catch {
            _ = try? await store.deleteFoodLogEntries(ids: row.entryIds)
            throw Refusal.notSaved
        }
        return entries
    }

    // MARK: Shopping

    public struct Need: Equatable, Sendable, Identifiable {
        /// The food's id, or its name for a food without one.
        public var id: String
        public var name: String
        public var grams: Double
        public var unit: MealRecipes.Unit
        public var motif: FoodGroupMotif?
        public var ticked: Bool
    }

    /// What the planned meals that are not eaten need, by kind of food. A pot is cooked already and salt is in the house,
    /// so both are left out. A tick holds as long as the list does not need more of it than when it was ticked.
    /// `plan` for the vegetarian or vegan choice of the diet plan. What the wearer leaves out by now is not on the list.
    public static func shopping(from: String, through: String, plan: DietPlan?, store: WhoopStore, catalog: FoodCatalog = .shared, now: Int, calendar: Calendar,
                                name: (CatalogPhrase) -> String) async throws -> [Need] {
        let d = try await desk(store: store, catalog: catalog, plan: plan, now: now, calendar: calendar, through: through, name: name)
        let ticks = Dictionary(((try? await store.mealPlanTicks()) ?? []).map { ($0.foodId, $0) }, uniquingKeysWith: { a, _ in a })
        var needs: [String: Need] = [:]
        for item in items(d.rows.filter { $0.day >= max(from, d.today) && $0.day <= through }, d) where !item.eaten && item.conflict == nil {
            guard let dish = item.dish, dish.source != .pot else { continue }
            for i in dish.items {
                let food = i.foodId.flatMap(MealRecipes.food(id:)), key = i.foodId ?? i.name
                guard food?.key != "salt" else { continue }
                let own = food.map { name($0.name) } ?? i.name
                needs[key, default: Need(id: key, name: own, grams: 0, unit: food?.unit ?? .grams, motif: FoodGroupMotif.forFoodId(i.foodId), ticked: false)].grams += i.grams * item.row.servings
            }
        }
        let order = Dictionary(uniqueKeysWithValues: FoodGroupMotif.allCases.enumerated().map { ($0.element, $0.offset) })
        return needs.values.map { n in
            var n = n
            if let t = ticks[n.id], t.throughDay >= d.today, n.grams <= t.grams + 1 { n.ticked = true }
            return n
        }.sorted { a, b in
            let (oa, ob) = (a.motif.flatMap { order[$0] } ?? 99, b.motif.flatMap { order[$0] } ?? 99)
            return oa != ob ? oa < ob : (a.name, a.id) < (b.name, b.id)
        }
    }

    public static func tick(_ need: Need, on: Bool, through: String, store: WhoopStore, now: Int) async throws {
        if on { try await store.setMealPlanTick(.init(foodId: need.id, grams: need.grams, throughDay: through, tickedTs: now)) }
        else { try await store.removeMealPlanTick(foodId: need.id) }
    }
}
