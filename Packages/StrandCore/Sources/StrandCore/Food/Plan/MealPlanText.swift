// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-everyday-strings.md until the catalogue has them)
import Foundation

/// The words of the meal plan. The recipes carry their own (`MealRecipes`), the amounts theirs (`MealAmount`).
public enum MealPlanText {
    public static let title = CatalogPhrase("mealPlan.title", "Meals for the rest of today")
    public static let shopping = CatalogPhrase("mealPlan.shopping", "Shopping list")
    public static let shoppingNote = CatalogPhrase("mealPlan.shoppingNote", "Salt and pots you have already cooked are not on the list.")
    public static let estimate = CatalogPhrase("mealPlan.estimate", "The values come from a food table and can differ from what is on your plate.")
    public static let allergy = CatalogPhrase("mealPlan.allergy", "If you have an allergy, read the packages. Traces and changed products are not known here.")

    /// What the day says in one line. `until`: the end of the fast as the phone writes a time.
    public static func state(_ d: MealPlanBook.Day, until: String?) -> CatalogPhrase {
        switch d.state {
        case .fits: return CatalogPhrase("mealPlan.fits", "With these meals the day meets your goal.")
        case .short: return missing(d) ?? CatalogPhrase("mealPlan.short", "This is the closest plan. It does not quite meet your goal.")
        case .over: return CatalogPhrase("mealPlan.over", "With these meals the day comes out above your goal. You can keep them, change a portion or plan again.")
        case .empty: return CatalogPhrase("mealPlan.empty", "Nothing is planned yet.")
        case .done: return CatalogPhrase("mealPlan.done", "You have eaten what your goal asks for today.")
        case .fasting:
            return until.map { CatalogPhrase("mealPlan.fastingUntil", "You are fasting until %@. No meal is planned before that.", [.text($0)]) }
                ?? CatalogPhrase("mealPlan.fasting", "You are fasting. Meals can be planned when the fast is over.")
        case .fastingDay: return CatalogPhrase("mealPlan.fastingDay", "This is a fasting day in your plan. No meal is planned.")
        case .dayOver: return CatalogPhrase("mealPlan.dayOver", "The usual meal times of today are over. You can still pick a meal to plan, or plan tomorrow.")
        case .mealsEaten: return CatalogPhrase("mealPlan.mealsEaten", "All meals of the day are eaten. About %lld kcal are still missing. You can pick a meal to plan one more.", [.int(Int((d.missingKcal / 10).rounded()) * 10)])
        case .nothingSuits: return CatalogPhrase("mealPlan.nothingSuits", "No dish suits what is left of the day and what you leave out. A dish of your own or fewer exclusions would help.")
        case .noGoal: return CatalogPhrase("mealPlan.noGoal", "A plan needs a calorie goal. Set one on the food page.")
        case .noFoodTable: return CatalogPhrase("mealPlan.noFoodTable", "The food table could not be read. Try again later.")
        }
    }

    /// Under a day whose goal the plan lifted: no plan is made for less.
    public static func lifted(_ d: MealPlanBook.Day) -> CatalogPhrase? {
        guard d.lifted, let goal = d.goal else { return nil }
        return CatalogPhrase("mealPlan.lifted", "Your own goal is lower. No plan is made for less than %lld kcal a day.", [.int(Int(goal.kcal.rounded()))])
    }

    /// Said after planning again when the same dishes came out.
    public static let same = CatalogPhrase("mealPlan.same", "This is still the closest plan. Another dish or a dish of your own can change it.")

    /// What a day is short of, in tens of calories and whole grams.
    static func missing(_ d: MealPlanBook.Day) -> CatalogPhrase? {
        let kcal = Int((d.missingKcal / 10).rounded()) * 10, protein = Int(d.missingProteinG.rounded())
        switch (kcal > 0, protein > 0) {
        case (true, true): return CatalogPhrase("mealPlan.missingBoth", "This is the closest plan. About %lld kcal and %lld g of protein are still missing.", [.int(kcal), .int(protein)])
        case (true, false): return CatalogPhrase("mealPlan.missingKcal", "This is the closest plan. About %lld kcal are still missing.", [.int(kcal)])
        case (false, true): return CatalogPhrase("mealPlan.missingProtein", "This is the closest plan. About %lld g of protein are still missing.", [.int(protein)])
        default: return nil
        }
    }

    public static func unknown(_ n: Int) -> CatalogPhrase? {
        n <= 0 ? nil : n == 1 ? CatalogPhrase("mealPlan.unknownOne", "One of your own dishes is left out because it is not known what is in it.")
            : CatalogPhrase("mealPlan.unknown", "%lld of your own dishes are left out because it is not known what is in them.", [.int(n)])
    }

    /// Under a meal that was planned before the wearer left something out.
    public static func conflict(_ v: MealContents.Verdict) -> CatalogPhrase? {
        switch v {
        case .free: return nil
        case .holds: return CatalogPhrase("mealPlan.conflict.holds", "This holds something you leave out. Pick another dish.")
        case .unknown: return CatalogPhrase("mealPlan.conflict.unknown", "It is not known whether this holds something you leave out.")
        }
    }
    /// Under a typed word that matches nothing.
    public static func unmatched(_ word: String) -> CatalogPhrase {
        CatalogPhrase("mealPlan.unmatched", "No food is known by “%@”, so nothing is left out for it. Try another word.", [.text(word)])
    }

    public static func diet(_ d: MealExclusions.Diet) -> CatalogPhrase {
        switch d {
        case .vegetarian: return CatalogPhrase("mealPlan.diet.vegetarian", "Vegetarian")
        case .vegan: return CatalogPhrase("mealPlan.diet.vegan", "Vegan")
        case .gluten: return CatalogPhrase("mealPlan.diet.gluten", "No gluten")
        case .milk: return CatalogPhrase("mealPlan.diet.milk", "No milk")
        case .nuts: return CatalogPhrase("mealPlan.diet.nuts", "No nuts")
        case .pork: return CatalogPhrase("mealPlan.diet.pork", "No pork")
        case .fish: return CatalogPhrase("mealPlan.diet.fish", "No fish")
        }
    }

    /// The way of eating of the diet plan leaves out by itself what it does not eat.
    public static func fromPlan(_ a: DietAddon?) -> CatalogPhrase? {
        switch a {
        case .vegetarian: return CatalogPhrase("mealPlan.fromPlan.vegetarian", "Your diet plan is vegetarian. That counts here too.")
        case .vegan: return CatalogPhrase("mealPlan.fromPlan.vegan", "Your diet plan is vegan. That counts here too.")
        case .pescatarian: return CatalogPhrase("mealPlan.fromPlan.pescatarian", "Your diet plan has fish but no meat. That counts here too.")
        case nil: return nil
        }
    }

    public static func source(_ s: MealPlanner.Source) -> CatalogPhrase {
        switch s {
        case .meal: return CatalogPhrase("mealPlan.source.meal", "Your meal")
        case .pot: return CatalogPhrase("mealPlan.source.pot", "Your pot")
        case .favourite: return CatalogPhrase("mealPlan.source.favourite", "Your favourite")
        case .recipe: return CatalogPhrase("mealPlan.source.recipe", "Recipe")
        }
    }

    public static func servings(_ n: Double) -> CatalogPhrase {
        n == 1 ? CatalogPhrase("mealPlan.portion", "1 portion") : CatalogPhrase("mealPlan.portions", "%@ portions", [.text(FoodLog.amountText(n))])
    }
    public static func minutes(_ n: Int) -> CatalogPhrase { CatalogPhrase("mealPlan.minutes", "%lld min", [.int(n)]) }

    public static func refusal(_ r: MealPlanBook.Refusal) -> CatalogPhrase {
        switch r {
        case .gone: return CatalogPhrase("mealPlan.refusal.gone", "This dish does not exist any more. Pick another one.")
        case .eaten: return CatalogPhrase("mealPlan.refusal.eaten", "This meal is already in your food log.")
        case .otherDay: return CatalogPhrase("mealPlan.refusal.otherDay", "This meal is planned for another day.")
        case .servings: return CatalogPhrase("mealPlan.refusal.servings", "Pick between a quarter of a portion and ten portions.")
        case .notSaved: return CatalogPhrase("mealPlan.refusal.notSaved", "This could not be saved. Try again.")
        }
    }
}
