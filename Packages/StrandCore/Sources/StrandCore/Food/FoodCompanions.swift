import Foundation
import WhoopStore

/// "Had this too?" (2026-12-26): what the wearer usually eats together with what they are adding. Read from their own
/// meals only, and only from a real habit, so a coffee brings up its milk and not a guess.
public enum FoodCompanions {
    public struct Suggestion: Equatable, Sendable, Codable, Identifiable {
        public var item: FoodItem
        /// The amount eaten the last time it came along.
        public var grams: Double
        /// In how many of the past meals with the added food it was there, of how many.
        public var together: Int
        public var meals: Int
        public var id: String { item.id }
    }

    struct Candidate: Equatable { var foodId: String, grams: Double, together: Int, meals: Int }

    public static let windowDays = 90
    /// At least so many shared meals, and at least this share of the meals with the food.
    static let minimumTogether = 3
    static let minimumShare = 0.4

    /// The foods that joined any of `added` in past meals, most dependable first. `present` is what the meal already
    /// holds: the cart and what is logged in it.
    static func candidates(history: [FoodLogEntry], added: Set<String>, present: Set<String>,
                           calendar: Calendar = .current) -> [Candidate] {
        guard !added.isEmpty else { return [] }
        // Every past meal as its foods with the grams of each, oldest first, so the last amount wins.
        var past: [(at: Int, foods: [String: Double])] = []
        for entries in Dictionary(grouping: history, by: \.day).values {
            for meal in FoodLog.meals(entries, calendar: calendar) {
                var foods: [String: Double] = [:]
                // A pot's portion is stored as its ingredients, and nobody adds a pot's onion beside the bread.
                for entry in meal.entries where entry.portionId == nil { if let id = entry.foodId, let grams = entry.grams, grams > 0 { foods[id] = grams } }
                // A food eaten alone counts too: it is a meal the others did not join.
                if !foods.isEmpty { past.append((meal.entries.map(\.loggedAt).max() ?? 0, foods)) }
            }
        }
        past.sort { $0.at < $1.at }
        var best: [String: Candidate] = [:]
        for food in added {
            let with = past.filter { $0.foods[food] != nil }
            guard with.count >= minimumTogether else { continue }
            var count: [String: Int] = [:], last: [String: Double] = [:]
            for meal in with {
                for (id, grams) in meal.foods where !added.contains(id) && !present.contains(id) {
                    count[id, default: 0] += 1; last[id] = grams
                }
            }
            for (id, times) in count where times >= minimumTogether && Double(times) >= minimumShare * Double(with.count) {
                let next = Candidate(foodId: id, grams: last[id] ?? 0, together: times, meals: with.count)
                if let known = best[id], Double(known.together) / Double(known.meals) >= Double(times) / Double(with.count) { continue }
                best[id] = next
            }
        }
        return best.values.sorted {
            let a = Double($0.together) / Double($0.meals), b = Double($1.together) / Double($1.meals)
            return a != b ? a > b : $0.together != $1.together ? $0.together > $1.together : $0.foodId < $1.foodId
        }
    }

    /// What to offer beside the foods in the cart, for a meal on `day`. A food no longer found is left out.
    public static func suggest(store: WhoopStore, catalog: FoodCatalog = .shared, cart: [String], day: String,
                               meal: FoodLog.MealKind?, limit: Int = 3) async -> [Suggestion] {
        guard !cart.isEmpty, let end = WeightSeries.date(forDay: day),
              let start = Calendar.current.date(byAdding: .day, value: -windowDays, to: end) else { return [] }
        let all = (try? await store.foodLogEntries(from: StoreReader.localDayKey(start), to: day)) ?? []
        let today = all.filter { $0.day == day }
        let here = FoodLog.meals(today).filter { meal == nil || $0.kind == meal }.flatMap(\.entries).compactMap(\.foodId)
        let found = candidates(history: all.filter { $0.day != day }, added: Set(cart), present: Set(cart + here))
        var out: [Suggestion] = []
        for candidate in found where out.count < limit {
            guard let item = await FoodLibrary.item(store: store, catalog: catalog, id: candidate.foodId) else { continue }
            out.append(Suggestion(item: item, grams: candidate.grams, together: candidate.together, meals: candidate.meals))
        }
        return out
    }
}
