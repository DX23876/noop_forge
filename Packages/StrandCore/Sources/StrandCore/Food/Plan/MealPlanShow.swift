import Foundation
import WhoopStore

/// What the two phones draw of a meal plan that is not a word of `MealPlanText`: the picture and the ingredients of a dish,
/// which meals can be picked by hand, whether planning again can change anything, and the card on the Nutrition page. One
/// place, so the iPhone and Android cannot show two different plans.
///
/// Analysis migration required: no.
public enum MealPlanShow {
    // MARK: A dish

    public struct Ingredient: Equatable, Sendable {
        public var name: String
        public var grams: Double
        public var amount: CatalogPhrase
    }

    /// What `servings` portions of the dish take. Only a recipe of the app names its foods as a cook does; the wearer's
    /// dishes keep the names they gave.
    public static func ingredients(_ d: MealPlanner.Dish, servings: Double, imperial: Bool, name: (CatalogPhrase) -> String) -> [Ingredient] {
        d.items.map { i in
            let food = d.source == .recipe ? i.foodId.flatMap(MealRecipes.food(id:)) : nil, grams = i.grams * servings
            return Ingredient(name: food.map { name($0.name) } ?? i.name, grams: grams, amount: MealAmount.phrase(grams, unit: food?.unit ?? .grams, imperial: imperial))
        }
    }

    /// The picture of the food that brings the most calories.
    public static func motif(_ d: MealPlanner.Dish) -> FoodGroupMotif? {
        var kcal: [FoodGroupMotif: Double] = [:]
        for i in d.items { if let m = FoodGroupMotif.forFoodId(i.foodId) { kcal[m, default: 0] += (i.per100g["energy_kcal"] ?? 0) * i.grams } }
        return FoodGroupMotif.allCases.filter { kcal[$0] != nil }.max { kcal[$0]! < kcal[$1]! }
    }

    // MARK: A day

    /// The meals to pick by hand when no usual meal of the day is left; empty while the day plans itself.
    public static func pickable(_ state: MealPlanBook.State) -> [FoodLog.MealKind] {
        state == .dayOver || state == .mealsEaten ? [.dinner, .snack] : []
    }

    /// Whether planning the open meals again can end in another plan: something is missing, a day comes out above its goal,
    /// a dish is gone or holds something left out. A plan that fits is only changed dish by dish.
    public static func replans(_ d: MealPlanBook.Day) -> Bool {
        let open = d.items.filter { !$0.eaten }
        return !open.isEmpty && (d.state == .short || d.state == .over || open.contains { $0.dish == nil || $0.conflict != nil })
    }

    /// Two plans with the same dishes and portions, so a page can say that nothing better was found.
    public static func same(_ a: MealPlanBook.Day, _ b: MealPlanBook.Day) -> Bool {
        func dishes(_ d: MealPlanBook.Day) -> [String] {
            d.items.filter { !$0.eaten }.map { "\($0.row.slot)|\($0.row.source)|\($0.row.sourceId)|\($0.row.servings)" }.sorted()
        }
        return dishes(a) == dishes(b)
    }

    // MARK: The card on the Nutrition page

    /// "The rest of today": what is planned and not eaten, and whether there is still room to plan.
    public struct Card: Equatable, Sendable {
        public var planned: [MealPlanRow]
        public var roomToPlan: Bool
        public var shown: Bool { roomToPlan || !planned.isEmpty }
    }

    /// Reads the plan alone, no dish and no food table: the page asks on every visit. Nothing stands there without a goal,
    /// once the goal is eaten or when the plan cannot be read; the page of the plan says why.
    public static func card(day: String, goalKcal: Double?, eatenKcal: Double, store: WhoopStore) async -> Card {
        guard let goal = goalKcal, goal.isFinite, goal >= MealPlanner.leastKcal, let rows = try? await store.mealPlan(from: day, to: day) else {
            return Card(planned: [], roomToPlan: false)
        }
        let logged = Set(((try? await store.foodLogEntries(ids: rows.flatMap(\.entryIds))) ?? []).map(\.id))
        return Card(planned: rows.filter { !$0.entryIds.contains(where: logged.contains) }, roomToPlan: goal - eatenKcal >= MealPlanner.leastKcal)
    }
}
