import Foundation
import WhoopStore

// The foods with the most of one nutrient (2026-12-26). A plain list sorted by a number of the German Nutrient
// Database: it recommends nothing, it is not tied to what the wearer is short of, and no screen puts it next to a
// missed target. Per 100 g it is led by dried herbs and concentrates, so the list can also be read per 100 kcal or per
// household portion.

public enum FoodRichestBasis: String, CaseIterable, Sendable, Codable { case portion, per100g, per100kcal }

public struct FoodRichRow: Equatable, Sendable, Codable, Identifiable {
    public var item: FoodItem
    /// The nutrient in the basis's amount of the food.
    public var amount: Double
    /// The grams the amount is about: 100, the household portion, or what holds 100 kcal.
    public var grams: Double
    /// The portion's own words ("1 Stück (60 g)"), only per portion.
    public var portionLabel: String?
    public var id: String { item.id }
}

extension FoodCatalog {
    /// Foods with fewer calories than this per 100 g are left out per 100 kcal: a litre of tea "per 100 kcal" would
    /// lead every list with an amount nobody drinks.
    static let richestMinimumKcal = 5.0

    /// The BLS foods with the most `nutrient`, largest first. One food in several preparations is listed once, with
    /// its largest amount. `matching` narrows the list to names holding every word of it.
    public func richest(in nutrient: FoodNutrient, per basis: FoodRichestBasis, matching text: String = "",
                        limit: Int = 60) -> [FoodRichRow] {
        guard limit > 0 else { return [] }
        let words = FoodSearchText.tokens(text).map { [$0] + FoodSearchText.variants($0) }
        let language = Self.nameLanguage
        var best: [String: FoodRichRow] = [:]
        for item in allBLS() {
            guard let value = item.per100g.amount(nutrient), value > 0 else { continue }
            var grams = 100.0, label: String?
            switch basis {
            case .per100g: break
            case .per100kcal:
                guard let kcal = item.per100g[.energyKcal], kcal >= Self.richestMinimumKcal else { continue }
                grams = 10_000 / kcal
            case .portion:
                guard let portion = FoodEveryday.portions(foodId: item.id).first else { continue }
                grams = portion.grams
                label = FoodPortions.householdLabel(portion.label(language: language), count: 1, grams: grams)
            }
            if !words.isEmpty {
                let name = FoodSearchText.normalised(item.name), english = FoodSearchText.normalised(item.nameEn ?? "")
                // The word forms are German: only the word as typed is looked for in the English name, or "Linse"
                // would find linseed.
                guard words.allSatisfy({ forms in
                    forms.contains { name.contains($0) } || forms.max { $0.count < $1.count }.map(english.contains) == true
                }) else { continue }
            }
            let row = FoodRichRow(item: item, amount: value * grams / 100, grams: grams, portionLabel: label)
            let key = Self.sameFoodKey(item)
            if let known = best[key], known.amount > row.amount || (known.amount == row.amount && known.id < row.id) { continue }
            best[key] = row
        }
        return best.values.sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.item.id < $1.item.id }
            .prefix(limit).map { $0 }
    }

    /// One key for a food raw, frozen, boiled and fried: the BLS code's first four characters name the food, the rest
    /// its preparation. Some codes hold a whole shelf ("G620"), so the name's first word has to agree too.
    static func sameFoodKey(_ item: FoodItem) -> String {
        guard item.source == .bls else { return item.id }
        return String(item.id.dropFirst(4).prefix(4)) + (FoodSearchText.tokens(item.name).first ?? "")
    }
}

extension NutrientAmounts {
    /// The amount as the nutrient rows count it: the EPA row is EPA plus DHA together, everything else is itself.
    public func amount(_ nutrient: FoodNutrient) -> Double? {
        guard nutrient == .epaG else { return self[nutrient] }
        guard self[.epaG] != nil || self[.dhaG] != nil else { return nil }
        return (self[.epaG] ?? 0) + (self[.dhaG] ?? 0)
    }
}
