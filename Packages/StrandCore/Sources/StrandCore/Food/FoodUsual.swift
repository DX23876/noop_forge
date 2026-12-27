import Foundation
import WhoopStore

/// "Usually at this meal" (2026-12-27): the foods the wearer eats at one meal again and again, for the top of the add
/// sheet. "Recent" lists last night's soup first in the morning; this lists the oats. Read from their own log only.
public enum FoodUsual {
    public struct Food: Equatable, Sendable, Codable, Identifiable {
        public var item: FoodItem
        /// The amount eaten most often at this meal, the newer one when two are equally frequent.
        public var grams: Double
        /// On how many days of the window it was eaten at this meal.
        public var days: Int
        public var id: String { item.id }
    }

    struct Candidate: Equatable { var foodId: String, grams: Double, days: Int }

    public static let windowDays = 60
    /// Eaten on fewer days it is a coincidence, not a habit.
    static let minimumDays = 3
    /// A day this long ago counts half, so what the wearer changed to overtakes what they used to eat.
    static let halfLifeDays = 21.0

    /// The foods of the days before `day` at meals of `kind`, the firmest habit first. A pot's ingredients are left out:
    /// nobody adds a pot's onion by itself.
    static func candidates(history: [FoodLogEntry], kind: FoodLog.MealKind, day: String, present: Set<String> = [],
                           calendar: Calendar = .current) -> [Candidate] {
        guard let end = WeightSeries.date(forDay: day) else { return [] }
        var byFood: [String: [String: (at: Int, grams: Double)]] = [:]
        for (past, entries) in Dictionary(grouping: history.filter { $0.day < day }, by: \.day) {
            for meal in FoodLog.meals(entries, calendar: calendar) where meal.kind == kind {
                for entry in meal.entries where entry.portionId == nil {
                    guard let id = entry.foodId, !present.contains(id), let grams = entry.grams, grams > 0 else { continue }
                    byFood[id, default: [:]][past] = (entry.loggedAt, grams)
                }
            }
        }
        var ranked: [(candidate: Candidate, weight: Double, last: Int)] = []
        for (id, days) in byFood where days.count >= minimumDays {
            var weight = 0.0, amounts: [Double: (count: Int, last: Int)] = [:]
            for (past, eaten) in days {
                let age = WeightSeries.date(forDay: past).map { end.timeIntervalSince($0) / 86_400 } ?? Double(windowDays)
                weight += pow(0.5, max(0, age) / halfLifeDays)
                let known = amounts[eaten.grams] ?? (0, 0)
                amounts[eaten.grams] = (known.count + 1, max(known.last, eaten.at))
            }
            let usual = amounts.max { ($0.value.count, $0.value.last) < ($1.value.count, $1.value.last) }?.key ?? 0
            ranked.append((Candidate(foodId: id, grams: usual, days: days.count), weight, days.values.map(\.at).max() ?? 0))
        }
        return ranked.sorted { ($1.weight, $1.last, $0.candidate.foodId) < ($0.weight, $0.last, $1.candidate.foodId) }.map(\.candidate)
    }

    /// What to list for a meal of `kind` on `day`: nothing already logged at it, and nothing the catalogue no longer has.
    public static func foods(store: WhoopStore, catalog: FoodCatalog = .shared, day: String, kind: FoodLog.MealKind,
                             limit: Int = 5) async -> [Food] {
        guard let end = WeightSeries.date(forDay: day),
              let start = Calendar.current.date(byAdding: .day, value: -windowDays, to: end) else { return [] }
        let all = (try? await store.foodLogEntries(from: StoreReader.localDayKey(start), to: day)) ?? []
        let here = FoodLog.meals(all.filter { $0.day == day }).filter { $0.kind == kind }.flatMap(\.entries).compactMap(\.foodId)
        var out: [Food] = []
        for candidate in candidates(history: all, kind: kind, day: day, present: Set(here)) where out.count < limit {
            guard let item = await FoodLibrary.item(store: store, catalog: catalog, id: candidate.foodId) else { continue }
            // A product kept since stands for its old id too, so it can come up twice.
            guard !out.contains(where: { $0.item.id == item.id }), !here.contains(item.id) else { continue }
            out.append(Food(item: item, grams: candidate.grams, days: candidate.days))
        }
        return out
    }
}
