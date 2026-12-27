import Foundation
import WhoopStore

/// The wearer's food log over a stretch of days as one printable report, for a doctor or a dietitian (2026-12-26).
/// Computed once here; each phone only sets it on paper. It states what was logged and how complete that is, sets the
/// averages beside the same references as the nutrient page and gives no advice.
public enum FoodReport {
    public static let spans = [7, 14, 30, 90]

    public struct Energy: Equatable, Sendable, Codable {
        public var kcal: Double
        public var proteinG: Double?
        public var carbsG: Double?
        public var fatG: Double?
        /// Shares of the energy these three bring (4, 4 and 9 kcal per gram), in percent; nil unless all are known.
        public var proteinPercent: Double?
        public var carbsPercent: Double?
        public var fatPercent: Double?
        /// The lowest and highest logged day.
        public var lowKcal: Double
        public var highKcal: Double
    }
    public struct Weight: Equatable, Sendable, Codable {
        public var firstDay: String
        public var firstKg: Double
        public var lastDay: String
        public var lastKg: Double
    }
    public struct Food: Equatable, Sendable, Codable, Identifiable {
        public var name: String
        /// On how many days it was logged.
        public var days: Int
        /// Share of all logged energy (0 to 1).
        public var energyShare: Double
        public var id: String { name }
    }

    public struct Content: Equatable, Sendable, Codable {
        public var from: String
        public var to: String
        public var days: Int
        public var loggedDays: Int
        /// Of these, the days the wearer marked as completely logged.
        public var completeDays: Int
        public var energy: Energy?
        /// The nutrient page's own report over the whole stretch, ratios and net carbohydrate included.
        public var nutrients: FoodNutrientReport.Report
        public var foods: [Food]
        public var weight: Weight?
        /// Share of the logged energy from entries whose amount or values were estimated by the coach (0 to 1).
        public var estimatedShare: Double
    }

    /// The report over `days` days. It ends the day before `today`, because a day still being eaten would pull every
    /// average down, unless the wearer already marked today as complete.
    public static func read(reader: StoreReader, days: Int, today: String,
                            references: [FoodNutrient: FoodReference.Value]) async -> Content {
        let span = spans.contains(days) ? days : 30
        let finished = ((try? await reader.store.foodCompleteDays(from: today, to: today)) ?? []).contains(today)
        let now = WeightSeries.date(forDay: today) ?? Date()
        let end = finished ? now : Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
        let to = StoreReader.localDayKey(end)
        let from = StoreReader.localDayKey(Calendar.current.date(byAdding: .day, value: -(span - 1), to: end) ?? end)
        let entries = (try? await reader.store.foodLogEntries(from: from, to: to)) ?? []
        let complete = (try? await reader.store.foodCompleteDays(from: from, to: to)) ?? []
        let weights = await WeightSeries.series(reader: reader, from: from, to: to).map { (day: $0.day, kg: $0.value) }
        return content(entries: entries, supplements: await FoodSupplements.entries(store: reader.store, from: from, to: to),
                       completeDays: complete, weights: weights, from: from, to: to, days: span, references: references)
    }

    static func content(entries: [FoodLogEntry], supplements: [FoodLogEntry] = [], completeDays: Set<String>, weights: [(day: String, kg: Double)], from: String,
                        to: String, days: Int, references: [FoodNutrient: FoodReference.Value]) -> Content {
        let logged = Set(entries.map(\.day))
        let count = Double(max(1, logged.count))
        func total(_ list: [FoodLogEntry], _ key: FoodNutrient) -> Double { list.reduce(0) { $0 + ($1.totals[key.rawValue] ?? 0) } }
        func average(_ key: FoodNutrient) -> Double? {
            entries.contains { $0.totals[key.rawValue] != nil } ? total(entries, key) / count : nil
        }
        let kcal = total(entries, .energyKcal)
        var energy: Energy?
        if kcal > 0 {
            let perDay = Dictionary(grouping: entries, by: \.day).values.map { total($0, .energyKcal) }
            let protein = average(.proteinG), carbs = average(.carbsG), fat = average(.fatG)
            var made = Energy(kcal: kcal / count, proteinG: protein, carbsG: carbs, fatG: fat, lowKcal: perDay.min() ?? 0, highKcal: perDay.max() ?? 0)
            if let protein, let carbs, let fat {
                let sum = protein * 4 + carbs * 4 + fat * 9
                if sum > 0 {
                    made.proteinPercent = protein * 400 / sum; made.carbsPercent = carbs * 400 / sum; made.fatPercent = fat * 900 / sum
                }
            }
            energy = made
        }
        var foods: [Food] = []
        for (name, list) in Dictionary(grouping: entries, by: \.name) {
            let days = Set(list.map(\.day)).count
            foods.append(Food(name: name, days: days, energyShare: kcal > 0 ? total(list, .energyKcal) / kcal : 0))
        }
        foods.sort { a, b in
            if a.days != b.days { return a.days > b.days }
            return a.energyShare != b.energyShare ? a.energyShare > b.energyShare : a.name < b.name
        }
        let estimated = entries.filter { entry in
            FoodEstimate.isAmountEstimated(entry.estimatedKeys) || entry.estimatedKeys.contains(FoodEstimate.aiPrefix + "energy_kcal")
        }
        var weight: Weight?
        if let first = weights.first, let last = weights.last, first.day != last.day {
            weight = Weight(firstDay: first.day, firstKg: first.kg, lastDay: last.day, lastKg: last.kg)
        }
        return Content(from: from, to: to, days: days, loggedDays: logged.count, completeDays: completeDays.intersection(logged).count,
                       energy: energy,
                       nutrients: FoodNutrientReport.report(entries: entries, supplements: supplements, from: from, to: to, references: references),
                       foods: Array(foods.prefix(15)), weight: weight,
                       estimatedShare: kcal > 0 ? total(estimated, .energyKcal) / kcal : 0)
    }
}
