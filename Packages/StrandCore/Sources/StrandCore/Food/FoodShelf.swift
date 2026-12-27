import Foundation
import WhoopStore

/// The wearer's own foods and habits, read from the store once and then used for every word of a typed meal or a pasted
/// recipe. Reading them again for each ingredient was most of the time such a reading took (measured 2026-12-27).
public struct FoodShelf: Sendable {
    /// Where a food was chosen for a word. A plate means cooked rice and a recipe the dry one, so a choice made in one
    /// place holds in the other only for a product, which is the same thing in both.
    public enum Place: String, Sendable { case meal, recipe }

    /// An own food or recipe with its searchable words, worked out once.
    struct Own: Sendable {
        var item: FoodItem
        var tokens: [String]
        var text: String

        init(_ item: FoodItem) {
            let name = item.name + " " + (item.brand ?? "")
            self.item = item
            tokens = FoodSearchText.tokens(name) + FoodSearchText.joinedPairs(name)
            text = FoodSearchText.normalised(name)
        }
    }

    var own: [Own]
    /// How often each food was logged, and how much of it the last time.
    var times: [String: Int]
    var lastGrams: [String: Double]
    /// The newest own food per catalogue row it was kept from.
    var kept: [String: FoodItem]
    /// The food chosen per place and word (`key`).
    var choices: [String: String]

    static func load(store: WhoopStore) async -> FoodShelf {
        let recent = (try? await store.recentFoods(limit: 500)) ?? []
        let customs = (try? await store.customFoods()) ?? []
        let recipes = ((try? await store.foodRecipes()) ?? []).compactMap(FoodLog.item(for:))
        let choices = (try? await store.foodChoices()) ?? []
        return FoodShelf(
            own: (recipes + customs.map(FoodLibrary.item(for:))).map(Own.init),
            times: Dictionary(recent.map { ($0.foodId, $0.timesLogged) }, uniquingKeysWith: max),
            lastGrams: Dictionary(recent.compactMap { food in food.per100g == nil ? nil : food.grams.map { (food.foodId, $0) } },
                                  uniquingKeysWith: { first, _ in first }),
            kept: FoodLibrary.keptBySource(customs).mapValues(FoodLibrary.item(for:)),
            choices: Dictionary(choices.map { (key($0.word, $0.place), $0.foodId) }, uniquingKeysWith: { first, _ in first }))
    }

    private static func key(_ word: String, _ place: String) -> String { place + "|" + word }

    /// The word as it is remembered: "Butter" and " butter " are one, "Butter weich" is another.
    static func word(_ text: String) -> String { FoodSearchText.normalised(text).split(separator: " ").joined(separator: " ") }

    /// The food the wearer chose for this word, nil without a choice or when that food is gone.
    func chosen(_ query: String, place: Place, catalog: FoodCatalog) async -> FoodItem? {
        let word = Self.word(query)
        func food(_ id: String) async -> FoodItem? {
            if let kept = kept[id] { return kept }
            if let mine = own.first(where: { $0.item.id == id }) { return mine.item }
            return await catalog.item(id: id)
        }
        if let id = choices[Self.key(word, place.rawValue)], let found = await food(id) { return found }
        let other: Place = place == .meal ? .recipe : .meal
        if let id = choices[Self.key(word, other.rawValue)], !id.hasPrefix("bls:"), let found = await food(id) { return found }
        return nil
    }

    /// Remembers that the wearer means `foodId` when they write `word`. The latest choice stands, the first food
    /// included when they swap back to it.
    @discardableResult
    public static func remember(store: WhoopStore, word text: String, foodId: String, place: Place, now: Date = Date()) async -> Bool {
        let word = word(text)
        guard !word.isEmpty, word.count <= 80, !foodId.isEmpty, !foodId.hasSuffix(":new") else { return false }
        return (try? await store.setFoodChoice(.init(place: place.rawValue, word: word, foodId: foodId,
                                                     chosenAt: Int(now.timeIntervalSince1970)))) != nil
    }
}
