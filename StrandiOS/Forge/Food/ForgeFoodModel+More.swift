#if os(iOS)
import Foundation
import StrandCore
import WhoopStore

/// The additions of 2026-12-26 on the Food page's model: own nutrient targets, the pasted recipe, a pot portion by its
/// weight, saved charts and the report. Every rule is the core's.
extension ForgeFoodModel {
    var nutrientTargets: FoodNutrientTargets {
        _ = targetRevision
        return FoodNutrientTargets(stored: UserDefaults.standard.string(forKey: FoodTargets.Keys.nutrients))
    }

    /// Sets the wearer's own target for a nutrient, or takes it back with nil, and works the page out again.
    func setTarget(_ nutrient: FoodNutrient, to target: FoodNutrientTargets.Target?, repo: Repository) async {
        var targets = nutrientTargets
        targets.set(nutrient, to: target)
        UserDefaults.standard.set(targets.stored, forKey: FoodTargets.Keys.nutrients)
        applyTargets()
        guard let store = await repo.storeHandle() else { return }
        await reload(store: store)
    }

    /// A pasted recipe read on the phone (`FoodRecipeText`); nothing is written.
    func readRecipe(_ text: String, repo: Repository) async -> FoodRecipeText.Reading? {
        guard let store = await repo.storeHandle() else { return nil }
        return await FoodRecipeText.read(store: store, text)
    }

    /// The food the wearer means by a word of a recipe leads the next time that word is read.
    func rememberChoice(word: String, foodId: String, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        await FoodShelf.remember(store: store, word: word, foodId: foodId, place: .recipe)
    }

    /// Keeps the checked recipe as a pot.
    func saveRecipe(name: String, servings: Double, lines: [(item: FoodItem, grams: Double)], cookedGrams: Double?,
                    repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(),
              await FoodPot.save(store: store, name: name, servings: servings, items: FoodRecipeText.items(lines),
                                 cookedGrams: cookedGrams) != nil else { return false }
        await loadPots(store: store)
        return true
    }

    func report(days: Int, repo: Repository) async -> FoodReport.Content? {
        guard let store = await repo.storeHandle() else { return nil }
        return await FoodReport.read(reader: repo.storeReader(store), days: days, today: Repository.logicalDayKey(.now), references: references)
    }
}

/// The wearer's saved charts, kept under `FoodTargets.Keys.charts`.
enum FoodChartPrefs {
    static var saved: [FoodChart] { FoodChart.saved(UserDefaults.standard.string(forKey: FoodTargets.Keys.charts)) }
    static func save(_ charts: [FoodChart]) { UserDefaults.standard.set(FoodChart.stored(charts), forKey: FoodTargets.Keys.charts) }
}
#endif
