import Foundation

// MARK: - Nutrition CSV import (source "nutrition-csv")
//
// Daily nutrition totals — calories in, protein, carbs, fat (+ optional body weight) — parsed
// from a nutrition tracker's CSV export and projected into the long-format metric-series store
// under the dedicated source id `nutrition-csv`. Header shapes recognised:
//   • Cronometer daily summary:  "Day"|"Date", "Energy (kcal)", "Protein (g)", "Carbs (g)", "Fat (g)"
//   • MacroFactor:               Date, Calories, Protein, Carbs, Fat
//   • MyFitnessPal:              one row for each meal, so the rows of a day add up
//   • Generic fallback (case-insensitive): date|day, energy|calories|kcal, protein, carb*, fat, weight
// Dates are `yyyy-MM-dd` or `yyyy/M/d` (a trailing time is tolerated), or with slashes and the year last: month first,
// unless a date in the file can only be day first. With dots the day is first. A weight column in pounds becomes
// kilograms. Malformed rows are skipped and counted, never fatal — mirroring the tolerant ethos of the WHOOP/Apple importers.

/// One parsed day of nutrition totals. `day` is canonical `yyyy-MM-dd`.
public struct NutritionDayRow: Sendable, Equatable {
    public var day: String
    public var caloriesIn: Double?
    public var proteinG: Double?
    public var carbsG: Double?
    public var fatG: Double?
    /// Optional body weight in kilograms.
    public var weight: Double?

    public init(
        day: String,
        caloriesIn: Double? = nil,
        proteinG: Double? = nil,
        carbsG: Double? = nil,
        fatG: Double? = nil,
        weight: Double? = nil
    ) {
        self.day = day
        self.caloriesIn = caloriesIn
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.weight = weight
    }

    /// True when at least one nutrition value is present.
    public var hasAnyValue: Bool {
        caloriesIn != nil || proteinG != nil || carbsG != nil || fatG != nil || weight != nil
    }
}

/// A long-format (day, key, value) projection of a nutrition row, shaped for the
/// metric-series store. Kept as a plain value type here so StrandImport stays
/// store-agnostic; the app layer maps these 1:1 onto `MetricPoint`.
public struct NutritionMetricPoint: Sendable, Equatable {
    public let day: String
    public let key: String
    public let value: Double
    public init(day: String, key: String, value: Double) {
        self.day = day; self.key = key; self.value = value
    }
}

/// Result of parsing a nutrition CSV: one row per day (what was eaten adds up over the rows
/// of a day, the last weight of the day counts), plus imported/skipped counts and the day span.
public struct NutritionImportResult: Sendable, Equatable {
    /// Parsed days, oldest first.
    public var rows: [NutritionDayRow]
    /// Data rows dropped: unparseable/missing date, or no usable numeric value.
    public var skippedRows: Int
    public var earliestDay: String?
    public var latestDay: String?

    public init(rows: [NutritionDayRow], skippedRows: Int, earliestDay: String?, latestDay: String?) {
        self.rows = rows
        self.skippedRows = skippedRows
        self.earliestDay = earliestDay
        self.latestDay = latestDay
    }

    /// Number of distinct days imported.
    public var importedDays: Int { rows.count }

    /// Long-format projection for `upsertMetricSeries`.
    public var metricPoints: [NutritionMetricPoint] {
        var pts: [NutritionMetricPoint] = []
        pts.reserveCapacity(rows.count * 5)
        for r in rows {
            if let v = r.caloriesIn { pts.append(.init(day: r.day, key: NutritionCsvImporter.Keys.caloriesIn, value: v)) }
            if let v = r.proteinG { pts.append(.init(day: r.day, key: NutritionCsvImporter.Keys.proteinG, value: v)) }
            if let v = r.carbsG { pts.append(.init(day: r.day, key: NutritionCsvImporter.Keys.carbsG, value: v)) }
            if let v = r.fatG { pts.append(.init(day: r.day, key: NutritionCsvImporter.Keys.fatG, value: v)) }
            if let v = r.weight { pts.append(.init(day: r.day, key: NutritionCsvImporter.Keys.weight, value: v)) }
        }
        return pts
    }
}

public enum NutritionCsvImporter {

    /// Provenance/source id the app uses as the metric-series `deviceId`.
    public static let sourceId = "nutrition-csv"

    /// Metric-series keys this importer emits.
    public enum Keys {
        public static let caloriesIn = "calories_in"
        public static let proteinG = "protein_g"
        public static let carbsG = "carbs_g"
        public static let fatG = "fat_g"
        public static let weight = "weight"
    }

    /// Parse raw CSV bytes (UTF-8, BOM-tolerant, latin-1 fallback — same as `CSVTable`).
    public static func parse(data: Data) -> NutritionImportResult {
        parseTable(CSVTable(data: data))
    }

    /// Parse CSV text.
    public static func parse(text: String) -> NutritionImportResult {
        parseTable(CSVTable(text: text))
    }

    // MARK: - Core

    private static func parseTable(_ table: CSVTable) -> NutritionImportResult {
        let headers = table.normalizedHeaders

        // Resolve which normalized column feeds each field. Exact matches first (the named
        // Cronometer/MacroFactor shapes), then a case-insensitive substring fallback so unknown
        // trackers still import. `HeaderNorm.normalize` already lowercases, so "DAY"/"Calories"
        // and friends are covered for free.
        let dateCol = resolve(headers, exact: ["day", "date", "log_date", "entry_date", "logged_date"],
                              contains: ["date", "timestamp"]) ?? (headers.contains("time") ? "time" : nil)
        let energyCol = resolve(headers,
                                exact: ["calories_in", "energy_kcal", "calories", "energy", "kcal", "calories_kcal",
                                        "calories_consumed"],
                                contains: ["energy", "calorie", "kcal"],
                                excluding: ["burn", "goal"])   // never confuse intake with burned energy or a target
        let proteinCol = resolve(headers, exact: ["protein_g", "protein"], contains: ["protein"], excluding: ["goal"])
        let carbsCol = resolve(headers,
                               exact: ["carbs_g", "carbs", "carbohydrates_g", "carbohydrates", "net_carbs_g", "net_carbs"],
                               contains: ["carb"],
                               excluding: ["goal"])
        let fatCol = resolve(headers,
                             exact: ["fat_g", "fat", "total_fat_g", "fats_g"],
                             contains: ["fat"],
                             excluding: ["saturated", "trans", "mono", "poly", "body", "goal"])
        let weightCol = resolve(headers,
                                exact: ["weight_kg", "weight", "body_weight_kg", "body_weight", "bodyweight",
                                        "body_mass_kg", "body_mass"],
                                contains: ["weight"],
                                excluding: ["goal"])
        let kilograms = weightCol.map(isPounds) == true ? kilogramsPerPound : 1

        var byDay: [String: NutritionDayRow] = [:]
        var skipped = 0
        // One row that can only be day first settles the order for the whole file, so that a month does not fall apart.
        let dayFirst = dateCol.map { column in table.rows.contains { row in row.cell(column).map(isDayFirst) == true } } ?? false
        // And one number the decimal comma: the writer's language has one.
        let numbers = [energyCol, proteinCol, carbsCol, fatCol, weightCol].compactMap { $0 }
        let comma = LabMarkerCsvImport.usesDecimalComma(table.rows.lazy.flatMap { row in numbers.compactMap { row.cell($0) } })

        for row in table.rows {
            guard let dateCol,
                  let rawDay = row.cell(dateCol),
                  let day = canonicalDay(rawDay, dayFirst: dayFirst)
            else { skipped += 1; continue }

            var parsed = NutritionDayRow(day: day)
            if let c = energyCol { parsed.caloriesIn = eaten(row.double(c, decimalComma: comma)) }
            if let c = proteinCol { parsed.proteinG = eaten(row.double(c, decimalComma: comma)) }
            if let c = carbsCol { parsed.carbsG = eaten(row.double(c, decimalComma: comma)) }
            if let c = fatCol { parsed.fatG = eaten(row.double(c, decimalComma: comma)) }
            if let c = weightCol, let weight = row.double(c, decimalComma: comma), weight > 0 { parsed.weight = weight * kilograms }

            guard parsed.hasAnyValue else { skipped += 1; continue }

            // A day with several rows is a day of meals: what was eaten adds up, the last weight counts.
            if var existing = byDay[day] {
                if let v = parsed.caloriesIn { existing.caloriesIn = (existing.caloriesIn ?? 0) + v }
                if let v = parsed.proteinG { existing.proteinG = (existing.proteinG ?? 0) + v }
                if let v = parsed.carbsG { existing.carbsG = (existing.carbsG ?? 0) + v }
                if let v = parsed.fatG { existing.fatG = (existing.fatG ?? 0) + v }
                if let v = parsed.weight { existing.weight = v }
                byDay[day] = existing
            } else {
                byDay[day] = parsed
            }
        }

        // yyyy-MM-dd sorts correctly lexicographically.
        let days = byDay.keys.sorted()
        return NutritionImportResult(
            rows: days.compactMap { byDay[$0] },
            skippedRows: skipped,
            earliestDay: days.first,
            latestDay: days.last
        )
    }

    /// The exact pound.
    static let kilogramsPerPound = 0.45359237

    private static func isPounds(_ header: String) -> Bool {
        header.hasSuffix("_lb") || header.hasSuffix("_lbs") || header.contains("_lb_") || header.contains("pound")
    }

    /// A negative amount eaten is no amount.
    private static func eaten(_ value: Double?) -> Double? { value.flatMap { $0 >= 0 ? $0 : nil } }

    // MARK: - Column resolution

    /// First exact normalized-header match wins; otherwise the first header containing any of
    /// `contains` (skipping any containing an `excluding` term); nil if nothing matches.
    private static func resolve(
        _ headers: [String],
        exact: [String],
        contains: [String],
        excluding: [String] = []
    ) -> String? {
        for e in exact where headers.contains(e) { return e }
        for h in headers {
            if excluding.contains(where: { h.contains($0) }) { continue }
            if contains.contains(where: { h.contains($0) }) { return h }
        }
        return nil
    }

    // MARK: - Date handling

    /// A cell as `yyyy-MM-dd`, or nil where it names no day of the calendar. The year first (`2024-01-15`, `2024/1/5`),
    /// or last (`06/02/2026`): then the month comes first, unless `dayFirst` or `isDayFirst` says otherwise. A time may follow.
    static func canonicalDay(_ raw: String, dayFirst: Bool = false) -> String? {
        let parts = datePart(raw).split(omittingEmptySubsequences: false) { $0 == "-" || $0 == "/" || $0 == "." }
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == 3 else { return nil }
        let year: Int, month: Int, dayOfMonth: Int
        if parts[0].count == 4, parts[1].count <= 2, parts[2].count <= 2 {
            (year, month, dayOfMonth) = (numbers[0], numbers[1], numbers[2])
        } else if parts[2].count == 4, parts[0].count <= 2, parts[1].count <= 2 {
            let dayLeads = dayFirst || isDayFirst(raw)
            (year, month, dayOfMonth) = (numbers[2], dayLeads ? numbers[1] : numbers[0], dayLeads ? numbers[0] : numbers[1])
        } else {
            return nil
        }
        let candidate = String(format: "%04d-%02d-%02d", year, month, dayOfMonth)
        // Real-calendar check (rejects 2024-13-40).
        guard dayFormatter.date(from: candidate) != nil else { return nil }
        return candidate
    }

    /// Whether a date with the year last can only have the day first: written with dots, or its first number is above twelve.
    private static func isDayFirst(_ raw: String) -> Bool {
        let date = datePart(raw)
        let parts = date.split { $0 == "-" || $0 == "/" || $0 == "." }
        guard parts.count == 3, parts[2].count == 4, let first = Int(parts[0]) else { return false }
        return date.contains(".") || first > 12
    }

    /// The cell without a time behind the date.
    private static func datePart(_ raw: String) -> Substring {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.prefix { $0 != " " && $0 != "T" }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        return f
    }()
}
