import Foundation
import StrandAnalytics
import WhoopStore

/// A chart the wearer put together (2026-12-26): one nutrient per day and, beside it on its own axis, another nutrient or
/// a measure such as weight. The saved list is one string under `FoodTargets.Keys.charts`,
/// "salt_g|weight|90,energy_kcal||30".
public struct FoodChart: Equatable, Hashable, Sendable, Codable, Identifiable {
    /// What a nutrient can stand beside, by the key Explore reads it under.
    public enum Measure: String, CaseIterable, Sendable, Codable {
        case weight, recovery, hrv, rhr, sleep = "sleep_total_min", strain, steps
    }
    public enum Beside: Equatable, Hashable, Sendable {
        case measure(Measure)
        case nutrient(FoodNutrient)

        public init?(key: String) {
            if let measure = Measure(rawValue: key) { self = .measure(measure) }
            else if let nutrient = FoodNutrient(rawValue: key) { self = .nutrient(nutrient) } else { return nil }
        }
        public var key: String {
            switch self {
            case .measure(let m): return m.rawValue
            case .nutrient(let n): return n.rawValue
            }
        }
    }

    public static let spans = [30, 90, 180, 365]
    public static let maxSaved = 12
    /// From this span on a point is a week's mean: a year of single days is a band of noise.
    static let weeklyFrom = 180
    /// The nutrients a chart can show, the four main ones first.
    public static let nutrients: [FoodNutrient] = FoodNutrient.macros
        + FoodNutrientReport.groups.flatMap(\.nutrients).filter { !FoodNutrient.macros.contains($0) } + [.alcoholG, .caffeineMg]

    public var nutrient: FoodNutrient
    /// The second line's key; nil for the nutrient alone.
    public var beside: String?
    public var days: Int
    public var id: String { "\(nutrient.rawValue)|\(beside ?? "")|\(days)" }

    public init(nutrient: FoodNutrient, beside: Beside?, days: Int) {
        self.nutrient = nutrient; self.beside = beside?.key; self.days = Self.spans.contains(days) ? days : 90
    }

    public static func saved(_ stored: String?) -> [FoodChart] {
        var out: [FoodChart] = []
        for part in (stored ?? "").split(separator: ",") {
            let fields = part.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 3, let nutrient = FoodNutrient(rawValue: fields[0]), let days = Int(fields[2]) else { continue }
            // A second measure this build does not know leaves the first line standing.
            let chart = FoodChart(nutrient: nutrient, beside: Beside(key: fields[1]), days: days)
            if !out.contains(chart), out.count < maxSaved { out.append(chart) }
        }
        return out
    }
    public static func stored(_ charts: [FoodChart]) -> String { charts.prefix(maxSaved).map(\.id).joined(separator: ",") }

    // MARK: The lines

    public struct Point: Equatable, Sendable, Codable, Identifiable {
        /// The day, or the first day of the week the mean is of.
        public var day: String
        public var value: Double
        public var id: String { day }
    }

    public struct Content: Equatable, Sendable, Codable {
        public var from: String
        public var to: String
        public var weekly: Bool
        public var first: [Point]
        public var second: [Point]
        public var firstMean: Double?
        public var secondMean: Double?
        /// Logged days left out because too little of their food states the nutrient.
        public var incompleteDays: Int
    }

    private static let resolvedKeys: [FoodNutrient: String] = [
        .energyKcal: NutritionReads.caloriesKey, .proteinG: NutritionReads.proteinKey, .carbsG: NutritionReads.carbsKey,
        .fatG: NutritionReads.fatKey,
    ]

    /// The chart up to the day before `today`: a day still being eaten would end every line in a drop.
    public static func content(_ chart: FoodChart, reader: StoreReader, dailyRows: [DailyMetric], today: String) async -> Content {
        let calendar = Calendar(identifier: .gregorian)
        let end = WeightSeries.date(forDay: today).flatMap { calendar.date(byAdding: .day, value: -1, to: $0) } ?? Date()
        let from = StoreReader.localDayKey(calendar.date(byAdding: .day, value: -(chart.days - 1), to: end) ?? end)
        let to = StoreReader.localDayKey(end)
        let entries = (try? await reader.store.foodLogEntries(from: from, to: to)) ?? []
        let supplements = await FoodSupplements.entries(store: reader.store, from: from, to: to)
        func nutrientDays(_ nutrient: FoodNutrient) async -> (days: [Point], incomplete: Int) {
            // Energy and the main nutrients have one answer per day for the whole app (`NutritionReads`).
            if let key = resolvedKeys[nutrient] {
                let series = await reader.exploreSeries(key: key, source: MetricResolver.whoopSource, from: from, to: to,
                                                        dailyRows: dailyRows, suppressedSleepWakeDays: [])
                return (series.map { Point(day: $0.day, value: $0.value) }, 0)
            }
            return perDay(nutrient, entries: entries, supplements: supplements)
        }
        // A reader may hand back more days than asked for; the chart, its means and its weeks hold only its own.
        func inside(_ points: [Point]) -> [Point] { points.filter { $0.day >= from && $0.day <= to } }
        var first = await nutrientDays(chart.nutrient)
        first.days = inside(first.days)
        var second: [Point] = []
        switch chart.beside.flatMap(Beside.init(key:)) {
        case .nutrient(let nutrient)?: second = await nutrientDays(nutrient).days
        case .measure(.weight)?:
            second = await WeightSeries.series(reader: reader, from: from, to: to).map { Point(day: $0.day, value: $0.value) }
        case .measure(let measure)?:
            second = await reader.exploreSeries(key: measure.rawValue, source: MetricResolver.whoopSource, from: from, to: to,
                                                dailyRows: dailyRows, suppressedSleepWakeDays: []).map { Point(day: $0.day, value: $0.value) }
        case nil: break
        }
        second = inside(second)
        func mean(_ points: [Point]) -> Double? { points.isEmpty ? nil : points.reduce(0) { $0 + $1.value } / Double(points.count) }
        let weekly = chart.days >= weeklyFrom
        return Content(from: from, to: to, weekly: weekly, first: weekly ? weeks(first.days, from: from) : first.days,
                       second: weekly ? weeks(second, from: from) : second, firstMean: mean(first.days), secondMean: mean(second),
                       incompleteDays: first.incomplete)
    }

    /// A nutrient's day totals. A day counts only when enough of its food states the nutrient: a lunch of unlabelled
    /// products is not a day without vitamin C.
    /// What a supplement brought joins its day, as in the nutrient report.
    static func perDay(_ nutrient: FoodNutrient, entries: [FoodLogEntry], supplements: [FoodLogEntry] = []) -> (days: [Point], incomplete: Int) {
        let taken = Dictionary(grouping: supplements, by: \.day)
        var out: [Point] = [], incomplete = 0
        for (day, list) in Dictionary(grouping: entries, by: \.day).sorted(by: { $0.key < $1.key }) {
            var total = 0.0, known = 0.0, energy = 0.0, stated = false
            for entry in list {
                let kcal = entry.totals["energy_kcal"] ?? 0
                energy += kcal
                guard let value = NutrientAmounts(stored: entry.totals).amount(nutrient) else { continue }
                stated = true; total += value; known += kcal
            }
            // Caffeine comes with drinks that hold hardly any energy, so the share of the energy says nothing about it.
            guard stated, nutrient == .caffeineMg || energy <= 0 || known / energy >= FoodNutrientReport.minimumCoverage else { incomplete += 1; continue }
            out.append(Point(day: day, value: total + (taken[day] ?? []).reduce(0) { $0 + ($1.totals[nutrient.rawValue] ?? 0) }))
        }
        return (out, incomplete)
    }

    /// Means of seven days each, counted from `from` so both lines share their weeks.
    static func weeks(_ points: [Point], from: String) -> [Point] {
        let calendar = Calendar(identifier: .gregorian)
        guard let start = WeightSeries.date(forDay: from) else { return points }
        var sums: [Int: (total: Double, count: Double)] = [:]
        for point in points {
            guard let date = WeightSeries.date(forDay: point.day),
                  let days = calendar.dateComponents([.day], from: start, to: date).day, days >= 0 else { continue }
            let known = sums[days / 7] ?? (0, 0)
            sums[days / 7] = (known.total + point.value, known.count + 1)
        }
        return sums.sorted { $0.key < $1.key }.compactMap { week, sum in
            calendar.date(byAdding: .day, value: week * 7, to: start).map { Point(day: StoreReader.localDayKey($0), value: sum.total / sum.count) }
        }
    }
}
