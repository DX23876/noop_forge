import Foundation

// MARK: - The Fitbit export of today (Google Takeout, "Fitbit" / "Google Health"): CSV files
//
// Google Takeout replaced the JSON files `FitbitExportParser` reads by CSV files in folders named `..._GoogleData`.
// Both can sit in one export, and people keep exports from before and after the change, so this reader takes either
// and merges them. Analysis migration required: no (a new import, no derived value changes).
//
// What each fact rests on. Nothing here was checked against a real person's export; see docs/fork/handoff/imports.md.
//
//  [A] the Google Health reader of a fork by @gdorgian and its test, read for facts, no code taken (public
//      source): file names, headers and units of the time series (`timestamp,<value>,data source`, UTC with `Z`), of
//      the `daily_*.csv` files (the date in `timestamp` is already the wearer's day) and of `UserSleeps_*`,
//      `UserSleepStages_*`, `UserSleepScores_*`, `UserExercises_*`; exercises of a few seconds are accidental starts.
//  [B] wearableconverter.com, guides to the Google Takeout export: every timestamp is UTC, heart rate comes as one
//      file per day, steps and calories as one per month with a row per minute, the folder is
//      `Physical Activity_GoogleData`, and the account's time zone is in `User Profile_GoogleData/user_profile.csv`.
//  [C] FME tutorial on Fitbit data from Takeout (support.safe.com): `/Physical Activity_GoogleData/steps_*.csv`
//      beside the older `Global Export Data` folder of JSON files.
//  [D] takeoutreader.com: the daily resting heart rate, HRV (RMSSD) and breathing rate files of the new folders.
//  [E] Google Health API, data types (developers.google.com/health): RMSSD in milliseconds, oxygen saturation in
//      percent 0 to 100, breaths per minute, distance in millimetres for an exercise, stages AWAKE/LIGHT/DEEP/REM.
//  [F] community.fitbit.com: a `UserSleepStages` CSV beside the old sleep JSON, and the two can disagree.
//
//  Not proven by any source, accepted because it costs nothing when absent: the older column names `rmssd`,
//  `daily_respiratory_rate` and `average_value`, `;` or tab as delimiter, and a header in another language. No
//  source shows a localized export; every one shows English names. A renamed file is recognised by its columns, and a
//  three-column time series whose value column has an unknown name is read by position.
struct FitbitCSVExport {
    /// The wearer's time zone where the export names none.
    let timeZone: TimeZone
    var now = Date()

    // MARK: Files

    enum Kind: Equatable {
        case steps, distance, activeEnergy, totalEnergy, heartRate
        case dailyRestingHr, dailyHrv, dailySpo2, dailyRespiration, dailyTemperature, dailyReadiness
        case sleeps, sleepStages, sleepScores, exercises, profile

        var isDaily: Bool {
            switch self {
            case .dailyRestingHr, .dailyHrv, .dailySpo2, .dailyRespiration, .dailyTemperature, .dailyReadiness: return true
            default: return false
            }
        }
    }

    /// The kind a file name states: its name without the dates and numbers behind it. nil for a name not known.
    static func kind(ofFile path: String) -> Kind? {
        let name = (path as NSString).lastPathComponent.lowercased()
        guard name.hasSuffix(".csv") else { return nil }
        var words = name.dropLast(4).split { " _-()".contains($0) }.map(String.init)
        while let last = words.last, last == "to" || last.allSatisfy(\.isNumber) { words.removeLast() }
        switch words.joined(separator: "_") {
        case "steps": return .steps
        case "distance": return .distance
        case "active_energy_burned": return .activeEnergy
        case "calories": return .totalEnergy
        case "heart_rate": return .heartRate
        case "daily_resting_heart_rate": return .dailyRestingHr
        case "daily_heart_rate_variability", "daily_heart_rate_variability_summary": return .dailyHrv
        case "daily_oxygen_saturation", "daily_spo2": return .dailySpo2
        case "daily_respiratory_rate", "daily_respiratory_rate_summary": return .dailyRespiration
        case "daily_sleep_temperature_derivations": return .dailyTemperature
        case "daily_readiness": return .dailyReadiness
        case "usersleeps": return .sleeps
        case "usersleepstages": return .sleepStages
        case "usersleepscores": return .sleepScores
        case "userexercises": return .exercises
        case "user_profile": return .profile
        default: return nil
        }
    }

    /// The kind the columns of a file with an unknown name state. The names of the record files' columns and of the
    /// daily files' values occur nowhere else in the export.
    static func kind(ofHeader header: [String]) -> Kind? {
        let columns = Set(header)
        if columns.isSuperset(of: ["sleep_id", "sleep_stage_type", "sleep_stage_start"]) { return .sleepStages }
        if columns.isSuperset(of: ["sleep_id", "sleep_start", "sleep_end"]) { return .sleeps }
        if columns.isSuperset(of: ["sleep_id", "overall_score"]) { return .sleepScores }
        if columns.isSuperset(of: ["exercise_start", "exercise_end"]) { return .exercises }
        guard columns.contains("timestamp") else { return nil }
        if columns.contains("average_heart_rate_variability_milliseconds") { return .dailyHrv }
        if columns.contains("nightly_temperature_celsius") { return .dailyTemperature }
        guard header.count <= 3 else { return nil }
        if columns.contains("steps") { return .steps }
        // The log and the daily resting value share their columns: the rows tell them apart (`Reading.begin`).
        if columns.contains("beats_per_minute") { return .heartRate }
        return nil
    }

    /// Whether these file names are a Fitbit export of either layout. Garmin's names are asked first, as before.
    static func recognises(_ paths: [String]) -> Bool {
        paths.contains { path in
            let name = (path as NSString).lastPathComponent
            if name.hasPrefix("sleep-") || name.hasPrefix("resting_heart_rate-") || name.hasPrefix("steps-") { return true }
            if path.contains("fitbit") || path.contains("_googledata/") { return true }
            guard let kind = kind(ofFile: path) else { return false }
            // `steps.csv`, `calories.csv` or `heart_rate.csv` alone could be anybody's; with a date behind it, or as one
            // of the names only this export has, it is this one.
            switch kind {
            case .steps, .distance, .activeEnergy, .totalEnergy, .heartRate:
                return name.contains { $0.isNumber }
            case .profile: return false
            default: return true
            }
        }
    }

    // MARK: Reading

    func read(_ export: ExportEntries) throws -> WearableImportResult {
        let fold = FitbitExportFold(fallbackZone: timeZone, now: now)
        var budget = ExportEntries.maxTotalBytes
        func spend(_ count: Int) throws {
            budget -= count
            if budget < 0 { throw ImportError.tooLarge("the export unpacks to more than \(ExportEntries.maxTotalBytes) bytes") }
        }

        // The zone comes first: which day a step belongs to depends on it.
        if let profile = export.entries.first(where: { Self.kind(ofFile: $0.path) == .profile }),
           let data = try ExportEntries.data(profile, limit: 1 << 20) {
            fold.zoneFromProfile(CSVTable(data: data))
        }

        for entry in export.entries where entry.name.hasSuffix(".csv") {
            let named = Self.kind(ofFile: entry.path)
            if named == .profile { continue }
            let reading = Reading(named: named)
            let stream = CSVByteStream { record in
                guard reading.columns != nil else { return reading.begin(record) }
                reading.row(record, into: fold)
            }
            try ExportEntries.read(entry) { chunk in
                try spend(chunk.count)
                try stream.feed(chunk)
                return !reading.unknown
            }
            if !reading.unknown { try stream.finish() }
            fold.rejected += stream.droppedRecords
            fold.endFile()
        }

        for entry in export.entries where entry.name.hasSuffix(".json") && FitbitExportParser.reads(entry.name) {
            guard let data = try ExportEntries.data(entry, limit: WearableExportImporter.maxEntryBytes) else { continue }
            try spend(data.count)
            fold.addOldLayout(FitbitExportParser.parse([entry.path: data], timeZone: fold.zone), file: entry.name)
        }

        let result = fold.result()
        if result.days.isEmpty, result.sleeps.isEmpty, result.workouts.isEmpty, result.heartRate.isEmpty {
            throw ImportError.emptyExport("\(WearableBrand.fitbit.displayName) export held no sleep or daily wellness data")
        }
        return result
    }

    /// One CSV file on its way through: what it is, where its columns are, and its rows handed to the fold.
    private final class Reading {
        private(set) var kind: Kind?
        private let named: Bool
        private(set) var columns: [String: Int]?
        private(set) var unknown = false
        private var valueColumn: Int?
        private var sourceColumn: Int?
        private var undecidedHeartRate = false

        init(named kind: Kind?) { self.kind = kind; named = kind != nil }

        func begin(_ header: CSVByteStream) {
            let names = (0..<header.fieldCount).map { HeaderNorm.normalize(header.text($0)) }
            var columns: [String: Int] = [:]
            for (index, name) in names.enumerated() where columns[name] == nil { columns[name] = index }
            self.columns = columns
            if kind == nil {
                kind = FitbitCSVExport.kind(ofHeader: names)
                undecidedHeartRate = kind == .heartRate
            }
            guard let kind else { unknown = true; return }
            sourceColumn = columns["data_source"]
            valueColumn = FitbitCSVExport.valueNames(kind).lazy.compactMap { columns[$0] }.first
            // `timestamp,<value>,data source` with a value name not known (a translated header): the middle one.
            if valueColumn == nil, names.count == 2 || names.count == 3, FitbitCSVExport.isPlainSeries(kind) {
                valueColumn = 1
                sourceColumn = names.count == 3 ? 2 : nil
            }
            if valueColumn == nil, !FitbitCSVExport.valueNames(kind).isEmpty { unknown = true }
        }

        private func at(_ record: CSVByteStream, _ names: String...) -> Int? {
            names.lazy.compactMap { self.columns?[$0] }.first { $0 < record.fieldCount }
        }
        private func number(_ record: CSVByteStream, _ names: String...) -> Double? {
            for name in names { if let index = columns?[name], let value = record.number(index) { return value } }
            return nil
        }
        private func epoch(_ record: CSVByteStream, _ name: String) -> Int? {
            at(record, name).flatMap { ByteFields.epoch(record.field($0)) }
        }
        private func text(_ record: CSVByteStream, _ name: String) -> String {
            at(record, name).map { record.text($0) } ?? ""
        }

        func row(_ record: CSVByteStream, into fold: FitbitExportFold) {
            guard let kind, !unknown else { return }
            switch kind {
            case .sleeps:
                fold.addNight(id: text(record, "sleep_id"), start: epoch(record, "sleep_start"), end: epoch(record, "sleep_end"),
                              asleep: number(record, "minutes_asleep"), awake: number(record, "minutes_awake"))
            case .sleepStages:
                fold.addStage(id: text(record, "sleep_id"), type: text(record, "sleep_stage_type"),
                              start: epoch(record, "sleep_stage_start"), end: epoch(record, "sleep_stage_end"))
            case .sleepScores:
                fold.addScore(id: text(record, "sleep_id"), score: number(record, "overall_score"))
            case .exercises:
                fold.addExercise(start: epoch(record, "exercise_start"), end: epoch(record, "exercise_end"),
                                 name: text(record, "activity_name"),
                                 kcal: number(record, "tracker_total_calories", "summary_calories_kcal"),
                                 avgHr: number(record, "tracker_avg_heart_rate", "summary_avg_heart_rate"),
                                 maxHr: number(record, "tracker_peak_heart_rate"),
                                 distanceMm: number(record, "tracker_total_distance_mm"),
                                 steps: number(record, "tracker_total_steps"))
            case .profile:
                return
            default:
                let stampField = record.field(columns?["timestamp"] ?? 0)
                guard let stamp = ByteFields.epoch(stampField) else { fold.rejected += 1; return }
                if undecidedHeartRate {
                    undecidedHeartRate = false
                    // A log starting to the second at midnight is the daily value: one row per day, at its midnight.
                    if stamp % 86_400 == 0 { self.kind = .dailyRestingHr }
                }
                guard let valueColumn, let value = record.number(valueColumn) else {
                    // An empty or `NaN` value is a day the export says nothing about, not a broken row.
                    return
                }
                if self.kind?.isDaily == true {
                    let day = String(decoding: ByteFields.trimmed(stampField).prefix(10), as: UTF8.self)
                    fold.addDaily(self.kind!, day: day, stamp: stamp, value: value,
                                  baseline: number(record, "baseline_temperature_celsius"))
                } else {
                    fold.addPoint(kind, at: stamp, value: value,
                                  source: sourceColumn.map { FitbitExportFold.tag(record.field($0)) } ?? 0)
                }
            }
        }
    }

    /// The value column's names per kind, the documented one first. Empty for the record files, which have several.
    static func valueNames(_ kind: Kind) -> [String] {
        switch kind {
        case .steps: return ["steps"]
        case .distance: return ["distance"]
        case .activeEnergy: return ["active_energy_burned", "calories", "kilocalories", "energy"]
        case .totalEnergy: return ["calories", "kilocalories", "energy"]
        case .heartRate, .dailyRestingHr: return ["beats_per_minute"]
        case .dailyHrv: return ["average_heart_rate_variability_milliseconds", "rmssd"]
        case .dailySpo2: return ["average_percentage", "average_value"]
        case .dailyRespiration: return ["breaths_per_minute", "daily_respiratory_rate"]
        case .dailyTemperature: return ["nightly_temperature_celsius"]
        case .dailyReadiness: return ["score"]
        case .sleeps, .sleepStages, .sleepScores, .exercises, .profile: return []
        }
    }

    static func isPlainSeries(_ kind: Kind) -> Bool {
        switch kind {
        case .steps, .distance, .activeEnergy, .totalEnergy, .heartRate, .dailyRestingHr, .dailyRespiration: return true
        default: return false
        }
    }
}
