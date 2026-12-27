import Foundation
import WhoopStore

// FoodPlan.swift — food entered for a day before it is eaten (2026-12-27).
//
// A plan is no meal: it lives in its own table and joins the log only when the wearer says it was eaten, through
// the same sequence as any other cart (`FoodCartLog`). Until then the day's energy, the score, the journal and the
// health platforms do not know of it. The page shows what the day would come to with it.
//
// Analysis migration required: no. Wearer input.

public enum FoodPlan {
    /// How far ahead a day can be planned.
    public static let daysAhead = 14
    /// A plan nobody confirmed is forgotten this long after its day.
    static let keptDays = 14

    public struct Meal: Equatable, Sendable, Identifiable {
        public var kind: FoodLog.MealKind
        public var items: [FoodPlanItem]
        public var totals: NutrientAmounts { .sum(items.map(FoodPlan.totals)) }
        public var id: String { kind.rawValue }
    }

    /// One later day with something planned.
    public struct Ahead: Equatable, Sendable, Codable, Identifiable {
        public var day: String
        public var foods: Int
        public var kcal: Double
        public var id: String { day }
    }

    public struct Day: Equatable, Sendable {
        public var meals: [Meal]
        /// Days after this one with something planned, for the page of today.
        public var ahead: [Ahead]
        public var kcal: Double { meals.reduce(0) { $0 + ($1.totals[.energyKcal] ?? 0) } }
    }

    public static func totals(_ item: FoodPlanItem) -> NutrientAmounts {
        NutrientAmounts(stored: item.per100g).scaled(toGrams: item.grams)
    }

    // MARK: Reading

    public static func day(store: WhoopStore, catalog: FoodCatalog = .shared, _ day: String) async -> Day {
        let all = (try? await store.foodPlan(from: day, to: shifted(day, by: 60) ?? day)) ?? []
        var here = all.filter { $0.day == day }
        // Under the catalogue's name in the app language, as the day's meals.
        for index in here.indices {
            guard let id = here[index].foodId, id.hasPrefix("bls:"), let name = await catalog.name(id: id) else { continue }
            here[index].name = name
        }
        let meals = FoodLog.MealKind.allCases.compactMap { kind -> Meal? in
            let items = here.filter { $0.meal == kind.rawValue }
            return items.isEmpty ? nil : Meal(kind: kind, items: items)
        }
        let ahead = Dictionary(grouping: all.filter { $0.day > day }, by: \.day).map { later, items in
            Ahead(day: later, foods: items.count, kcal: items.reduce(0) { $0 + (totals($1)[.energyKcal] ?? 0) })
        }.sorted { $0.day < $1.day }
        return Day(meals: meals, ahead: ahead)
    }

    private static func shifted(_ day: String, by days: Int) -> String? {
        WeightSeries.date(forDay: day).flatMap { Calendar.current.date(byAdding: .day, value: days, to: $0) }.map(StoreReader.localDayKey)
    }

    // MARK: Planning

    /// Plans a cart for a meal of `day`. A food found online is kept as the wearer's own, as logging it would, so the
    /// plan can be eaten offline.
    @discardableResult
    public static func plan(store: WhoopStore, _ lines: [FoodCartLog.Line], day: String, meal: FoodLog.MealKind,
                            now: Date = Date()) async -> Bool {
        var items: [FoodPlanItem] = []
        for line in lines {
            var food = line.item
            if food.source == .online {
                if let kept = await FoodLibrary.keptVersion(store: store, of: food.id) { food = kept }
                else if let kept = await FoodLibrary.saveOwn(store: store, food, origin: .online, now: now) { food = kept }
            }
            items.append(FoodPlanItem(id: UUID().uuidString, day: day, meal: meal.rawValue, foodId: food.id, name: food.name, brand: food.brand,
                                      grams: line.grams, portionLabel: line.portionLabel, per100g: food.per100g.stored,
                                      estimatedKeys: food.estimatedKeys ?? [], createdAt: Int(now.timeIntervalSince1970)))
        }
        return await save(store: store, items, now: now)
    }

    /// Plans logged foods again for another day. A calorie figure without a food has no amount to plan and is left out.
    @discardableResult
    public static func plan(store: WhoopStore, entries: [FoodLogEntry], day: String, meal: FoodLog.MealKind,
                            now: Date = Date()) async -> Bool {
        await save(store: store, entries.compactMap { entry in
            guard let grams = entry.grams, let per100g = entry.per100g else { return nil }
            return FoodPlanItem(id: UUID().uuidString, day: day, meal: meal.rawValue, foodId: entry.foodId, name: entry.name, brand: entry.brand,
                                grams: grams, portionLabel: entry.portionLabel, per100g: per100g,
                                estimatedKeys: FoodEstimate.markingAmount(entry.estimatedKeys, estimated: false),
                                createdAt: Int(now.timeIntervalSince1970))
        }, now: now)
    }

    /// Plans a kept meal, each food with its own values.
    @discardableResult
    public static func plan(store: WhoopStore, saved: FoodSavedMeal, day: String, meal: FoodLog.MealKind, now: Date = Date()) async -> Bool {
        await plan(store: store, entries: FoodLog.entries(of: saved, at: now, kind: meal), day: day, meal: meal, now: now)
    }

    /// Whether anything of `entries` can be planned again.
    public static func canPlan(_ entries: [FoodLogEntry]) -> Bool { entries.contains { $0.grams != nil && $0.per100g != nil } }

    private static func save(store: WhoopStore, _ items: [FoodPlanItem], now: Date) async -> Bool {
        if let oldest = shifted(LogicalDay.key(now), by: -keptDays) { try? await store.deleteFoodPlan(before: oldest) }
        return (try? await store.saveFoodPlan(items)) == true
    }

    /// Another amount for a planned food. The portion's name goes with the old amount, as in the log.
    @discardableResult
    public static func change(store: WhoopStore, id: String, day: String, grams: Double) async -> Bool {
        guard var item = ((try? await store.foodPlan(from: day, to: day)) ?? []).first(where: { $0.id == id }) else { return false }
        if abs(item.grams - grams) >= 0.01 {
            item.portionLabel = item.portionLabel.map(FoodLog.isMillilitres) == true ? "\(FoodLog.amountText(grams)) ml" : nil
        }
        item.grams = grams
        return (try? await store.saveFoodPlan([item])) == true
    }

    // MARK: Eating

    /// Whether a plan for `day` can be confirmed already: tomorrow's breakfast has not been eaten.
    public static func canEat(_ day: String, now: Date = Date()) -> Bool { day <= LogicalDay.key(now) }

    /// Logs planned foods of one meal as eaten and removes their plan: with that meal when it is logged already, else
    /// now or at its usual hour (`FoodAddSlot`). Nil, and the plan stays, when nothing was stored.
    public static func eat(store: WhoopStore, ids: [String], coach: FoodCartLog.Coach? = nil, now: Date = Date()) async -> FoodCartLog.Logged? {
        let items = (try? await store.takeFoodPlan(ids: ids)) ?? []
        guard let first = items.first else { return nil }
        guard let kind = FoodLog.MealKind(rawValue: first.meal), canEat(first.day, now: now),
              items.allSatisfy({ $0.day == first.day && $0.meal == first.meal }) else {
            _ = try? await store.saveFoodPlan(items)
            return nil
        }
        let logged = FoodLog.meals((try? await store.foodLogEntries(from: first.day, to: first.day)) ?? [])
        let slot = logged.last { $0.kind == kind }.map(FoodAddSlot.joining) ?? .empty(kind, day: first.day, now: now)
        let lines = items.map { FoodCartLog.Line(item: food(for: $0), grams: $0.grams, portionLabel: $0.portionLabel) }
        // A food without an id is no product the coach could keep anything about.
        let done = await FoodCartLog.log(lines, at: slot.at, meal: slot.mark, store: store,
                                         coach: items.contains { $0.foodId == nil } ? nil : coach, now: now)
        if done == nil { _ = try? await store.saveFoodPlan(items) }
        return done
    }

    static func food(for item: FoodPlanItem) -> FoodItem {
        let id = item.foodId ?? ""
        return FoodItem(id: id, source: FoodPot.source(of: id), name: item.name, brand: item.brand,
                        per100g: NutrientAmounts(stored: item.per100g), estimatedKeys: item.estimatedKeys.isEmpty ? nil : item.estimatedKeys)
    }
}
