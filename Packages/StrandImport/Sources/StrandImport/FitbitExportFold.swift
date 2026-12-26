import Foundation

/// Collects the rows of a Fitbit export (`FitbitCSVExport`) and folds them into days, nights, workouts and minute heart
/// rate. Memory grows with the number of days, never with the number of rows.
///
/// The same reading can arrive more than once: exports overlap, a phone and a watch count the same steps, and the old
/// JSON covers the same days as the new CSV. So nothing is added up across files, sources or layouts:
///  - a minute's steps, distance and energy are summed within one file and one source, and the largest of those sums
///    counts;
///  - a day known from both layouts keeps the larger total and, for a measured value, the CSV's;
///  - of nights that overlap one stays: with stages before without, CSV before JSON, then the longer.
final class FitbitExportFold {
    private(set) var zone: TimeZone
    /// Rows that could not be used: no readable time, an impossible value, an unknown stage.
    var rejected = 0

    private let earliest: Int
    private let latest: Int

    init(fallbackZone: TimeZone, now: Date) {
        zone = fallbackZone
        // Fitbit exists since 2007; two days ahead covers a clock that is a zone off. A row outside is a broken row, and
        // the bound keeps a hostile file from opening a block of memory per invented day.
        earliest = 1_167_609_600
        latest = Int(now.timeIntervalSince1970) + 2 * 86_400
    }

    /// The account's zone from `user_profile.csv`, when the file names one the system knows.
    func zoneFromProfile(_ table: CSVTable) {
        guard let row = table.rows.first else { return }
        for (key, value) in row where key.contains("timezone") || key.contains("time_zone") {
            let name = value.trimmingCharacters(in: .whitespaces)
            if name.contains("/") || name == "UTC", let named = TimeZone(identifier: name) { zone = named; return }
        }
    }

    // MARK: Time series

    /// One value per UTC minute, in blocks of a day.
    private struct MinuteTotals {
        private var blocks: [Int: [Float]] = [:]
        private var open: (day: Int, values: [Float])?
        /// What each source has added in the minute being read of the current file.
        private var minute = -1
        private var pending: [(source: UInt64, sum: Float)] = []

        mutating func add(_ value: Double, minute at: Int, source: UInt64) {
            if at != minute { settle(); minute = at }
            if let index = pending.firstIndex(where: { $0.source == source }) { pending[index].sum += Float(value) }
            else if pending.count < 16 { pending.append((source, Float(value))) }
        }

        mutating func settle() {
            guard minute >= 0, let largest = pending.map(\.sum).max() else { return }
            pending.removeAll(keepingCapacity: true)
            let day = minute / 1440
            if open?.day != day {
                close()
                open = (day, blocks.removeValue(forKey: day) ?? [Float](repeating: 0, count: 1440))
            }
            open!.values[minute % 1440] = max(open!.values[minute % 1440], largest)
            minute = -1
        }

        private mutating func close() {
            if let open { blocks[open.day] = open.values }
            open = nil
        }

        /// The totals of the wearer's local days.
        mutating func localDays(_ clock: LocalClock) -> [Int: Double] {
            settle()
            close()
            var out: [Int: Double] = [:]
            for (day, values) in blocks {
                for quarter in 0..<96 {
                    var sum: Float = 0
                    for index in (quarter * 15)..<(quarter * 15 + 15) { sum += values[index] }
                    if sum > 0 { out[clock.day(day * 86_400 + quarter * 900), default: 0] += Double(sum) }
                }
            }
            return out
        }
    }

    private struct HeartBlock {
        var sum = [Float](repeating: 0, count: 1440)
        var count = [UInt16](repeating: 0, count: 1440)
    }

    /// Local calendar days from unix seconds, by the zone's rules on that date (daylight saving included). The offset is
    /// asked once per quarter of an hour: no zone changes its clock in between.
    final class LocalClock {
        private let zone: TimeZone
        private var quarter = Int.min
        private var offset = 0
        init(_ zone: TimeZone) { self.zone = zone }

        /// Days since 1970-01-01 of the local date at `ts`.
        func day(_ ts: Int) -> Int {
            let at = ts / 900
            if at != quarter {
                quarter = at
                offset = zone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts)))
            }
            return Int((Double(ts + offset) / 86_400).rounded(.down))
        }
        func key(_ ts: Int) -> String { Self.key(day: day(ts)) }
        static func key(day: Int) -> String {
            WearableExportImporter.dayString(Date(timeIntervalSince1970: TimeInterval(day) * 86_400))
        }
    }

    private var steps = MinuteTotals(), distance = MinuteTotals()
    private var activeEnergy = MinuteTotals(), totalEnergy = MinuteTotals()
    private var heart: [Int: HeartBlock] = [:]
    private var openHeart: (day: Int, block: HeartBlock)?

    private func plausible(_ ts: Int) -> Bool { ts >= earliest && ts <= latest }

    /// A short number for a source's name, equal for equal names within one run.
    static func tag(_ field: ArraySlice<UInt8>) -> UInt64 {
        field.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }

    func addPoint(_ kind: FitbitCSVExport.Kind, at ts: Int, value: Double, source: UInt64) {
        guard plausible(ts), value >= 0, value < 1_000_000 else { rejected += 1; return }
        switch kind {
        case .steps: steps.add(value, minute: ts / 60, source: source)
        case .distance: distance.add(value, minute: ts / 60, source: source)
        case .activeEnergy: activeEnergy.add(value, minute: ts / 60, source: source)
        case .totalEnergy: totalEnergy.add(value, minute: ts / 60, source: source)
        case .heartRate:
            guard value >= 25, value <= 250 else { rejected += 1; return }
            let day = ts / 86_400
            if openHeart?.day != day {
                if let openHeart { heart[openHeart.day] = openHeart.block }
                openHeart = nil
                openHeart = (day, heart.removeValue(forKey: day) ?? HeartBlock())
            }
            let minute = (ts % 86_400) / 60
            guard openHeart!.block.count[minute] < .max else { return }
            openHeart!.block.sum[minute] += Float(value)
            openHeart!.block.count[minute] += 1
        default: break
        }
    }

    /// Between two files: what the next one holds of the same minute is another account of it, not more of it.
    func endFile() {
        steps.settle(); distance.settle(); activeEnergy.settle(); totalEnergy.settle()
    }

    // MARK: Daily values

    private var daily: [String: WearableDailyRow] = [:]

    func addDaily(_ kind: FitbitCSVExport.Kind, day: String, stamp: Int, value: Double, baseline: Double?) {
        guard plausible(stamp) else { rejected += 1; return }
        var row = daily[day] ?? WearableDailyRow(day: day)
        switch kind {
        case .dailyRestingHr where (25...220).contains(value): row.restingHr = Int(value.rounded())
        case .dailyHrv where value > 0 && value <= 400: row.avgHrvMs = value
        case .dailySpo2 where (50...100).contains(value): row.spo2Pct = value
        case .dailyRespiration where (4...60).contains(value): row.respRateBpm = value
        case .dailyReadiness where (1...100).contains(value): row.readinessScore = Int(value.rounded())
        case .dailyTemperature:
            // Without a baseline (`NaN` in the first weeks) the night's temperature says nothing about a deviation.
            guard let baseline else { return }
            guard abs(value - baseline) <= 10 else { rejected += 1; return }
            row.skinTempDevC = value - baseline
        default: rejected += 1; return
        }
        daily[day] = row
    }

    // MARK: Nights

    private struct Night { var start: Int, end: Int, asleep: Double?, awake: Double? }
    private struct Stage { let start: Int, end: Int, name: String }
    private var nights: [String: Night] = [:]
    private var stages: [String: [Stage]] = [:]
    private var scores: [String: Int] = [:]
    private var stageCount = 0

    func addNight(id: String, start: Int?, end: Int?, asleep: Double?, awake: Double?) {
        guard let start, let end, plausible(start), plausible(end), end > start, end - start <= 36 * 3600,
              nights.count < WearableExportImporter.maxRows else { rejected += 1; return }
        let key = id.isEmpty ? "at-\(start)" : id
        // The same night of two overlapping exports: the longer copy, since the earlier export may have cut it.
        if let known = nights[key], known.end - known.start >= end - start { return }
        nights[key] = Night(start: start, end: end, asleep: asleep.flatMap { $0 >= 0 ? $0 : nil },
                            awake: awake.flatMap { $0 >= 0 ? $0 : nil })
    }

    func addStage(id: String, type: String, start: Int?, end: Int?) {
        guard let start, let end, plausible(start), plausible(end), end > start, end - start <= 36 * 3600, !id.isEmpty,
              let name = Self.stageName(type), stageCount < WearableExportImporter.maxRows else { rejected += 1; return }
        stageCount += 1
        stages[id, default: []].append(Stage(start: start, end: end, name: name))
    }

    func addScore(id: String, score: Double?) {
        guard !id.isEmpty, let score, score > 0, score <= 100 else { return }
        scores[id] = Int(score.rounded())
    }

    /// The stage names of the export, and those of its older devices without stages (asleep, restless, awake).
    static func stageName(_ raw: String) -> String? {
        switch raw.uppercased() {
        case "DEEP": return "deep"
        case "REM": return "rem"
        case "LIGHT", "ASLEEP": return "light"
        case "AWAKE", "WAKE", "RESTLESS": return "wake"
        default: return nil
        }
    }

    // MARK: Workouts

    private var exercises: [Int: WearableWorkout] = [:]

    func addExercise(start: Int?, end: Int?, name: String, kcal: Double?, avgHr: Double?, maxHr: Double?,
                     distanceMm: Double?, steps: Double?) {
        guard let start, let end, plausible(start), plausible(end), end > start, end - start <= 48 * 3600,
              exercises.count < WearableExportImporter.maxRows else { rejected += 1; return }
        // An activity of a few seconds is one the watch started by itself, not a workout.
        guard end - start >= 60 else { return }
        if let known = exercises[start], known.end.timeIntervalSince1970 >= Double(end) { return }
        func positive(_ value: Double?, below limit: Double) -> Double? { value.flatMap { $0 > 0 && $0 < limit ? $0 : nil } }
        func rate(_ value: Double?) -> Int? { value.flatMap { (25...250).contains($0) ? Int($0.rounded()) : nil } }
        exercises[start] = WearableWorkout(
            start: Date(timeIntervalSince1970: TimeInterval(start)), end: Date(timeIntervalSince1970: TimeInterval(end)),
            activity: name, energyKcal: positive(kcal, below: 100_000), avgHr: rate(avgHr), maxHr: rate(maxHr),
            distanceM: positive(distanceMm, below: 1e10).map { $0 / 1000 }, steps: positive(steps, below: 1e6).map { Int($0) })
    }

    // MARK: The old JSON

    private var oldDays: [String: WearableDailyRow] = [:]
    private var oldNights: [WearableSleepSession] = []
    /// A day's steps in the old layout, by the name of the file they came from.
    private var oldSteps: [String: [String: Int]] = [:]

    /// One file of the old layout. A month's steps can be split over two files, so files add up. The same name twice
    /// is the same file out of two exports in one folder; of those the larger count is taken.
    func addOldLayout(_ parsed: (days: [WearableDailyRow], sleeps: [WearableSleepSession]), file: String) {
        for var row in parsed.days {
            if let steps = row.steps {
                oldSteps[row.day, default: [:]][file] = max(steps, oldSteps[row.day]?[file] ?? 0)
                row.steps = oldSteps[row.day]?.values.reduce(0, +)
            }
            guard var known = oldDays[row.day] else { oldDays[row.day] = row; continue }
            known.steps = row.steps ?? known.steps
            known.restingHr = row.restingHr ?? known.restingHr
            if known.totalSleepMin == nil { Self.copySleep(from: row, to: &known) }
            oldDays[row.day] = known
        }
        oldNights += parsed.sleeps
    }

    // MARK: Result

    func result() -> WearableImportResult {
        let clock = LocalClock(zone)
        var days = daily
        func edit(_ day: String, _ change: (inout WearableDailyRow) -> Void) {
            var row = days[day] ?? WearableDailyRow(day: day)
            change(&row)
            days[day] = row
        }

        for (day, value) in steps.localDays(clock) { edit(LocalClock.key(day: day)) { $0.steps = Int(value.rounded()) } }
        for (day, value) in distance.localDays(clock) { edit(LocalClock.key(day: day)) { $0.distanceM = value } }
        for (day, value) in activeEnergy.localDays(clock) { edit(LocalClock.key(day: day)) { $0.activeKcal = value } }
        for (day, value) in totalEnergy.localDays(clock) { edit(LocalClock.key(day: day)) { $0.totalKcal = value } }

        let minutes = heartMinutes()
        var rates: [Int: (sum: Int, count: Int, low: Int, high: Int)] = [:]
        for minute in minutes {
            let day = clock.day(minute.ts), bpm = minute.bpm
            var rate = rates[day] ?? (0, 0, bpm, bpm)
            rate = (rate.sum + bpm, rate.count + 1, min(rate.low, bpm), max(rate.high, bpm))
            rates[day] = rate
        }
        for (day, rate) in rates {
            edit(LocalClock.key(day: day)) {
                $0.avgHr = Int((Double(rate.sum) / Double(rate.count)).rounded())
                $0.minHr = rate.low
                $0.maxHr = rate.high
            }
        }

        for (day, old) in oldDays {
            edit(day) {
                if let steps = old.steps { $0.steps = max($0.steps ?? 0, steps) }
                $0.restingHr = $0.restingHr ?? old.restingHr
                Self.copySleep(from: old, to: &$0)
            }
        }

        var sleeps = keptNights(minutes)
        // The longest sleep that ends on a day is the day's night; a nap beside it stays a session of its own.
        var main: [String: Int] = [:]
        for (index, night) in sleeps.enumerated() {
            let day = clock.key(Int(night.end.timeIntervalSince1970))
            if let known = main[day], Self.length(sleeps[known]) >= Self.length(night) { continue }
            main[day] = index
        }
        for (day, index) in main {
            edit(day) {
                let night = sleeps[index]
                $0.totalSleepMin = night.totalSleepMin
                $0.deepMin = night.deepMin
                $0.lightMin = night.lightMin
                $0.remMin = night.remMin
                $0.awakeMin = night.awakeMin
                $0.efficiencyPct = night.efficiencyPct
                $0.sleepScore = night.sleepScore
                // The daily HRV and breathing rate are measured in that night.
                sleeps[index].avgHrvMs = night.avgHrvMs ?? $0.avgHrvMs
                sleeps[index].respRateBpm = night.respRateBpm ?? $0.respRateBpm
            }
        }

        let sortedDays = days.values.sorted { $0.day < $1.day }
        let workouts = exercises.values.sorted { $0.start < $1.start }.map { filled($0, from: minutes) }
        var summary = WearableExportImporter.summarize(brand: .fitbit, days: sortedDays, sleeps: sleeps)
        summary.recordCount += workouts.count
        if !workouts.isEmpty { summary.countsByCategory["workouts"] = workouts.count }
        if !minutes.isEmpty { summary.countsByCategory["heartRateMinutes"] = minutes.count }
        summary.skippedSpans = rejected
        return WearableImportResult(brand: .fitbit, days: sortedDays, sleeps: sleeps, workouts: workouts,
                                    heartRate: minutes, summary: summary)
    }

    private func heartMinutes() -> [WearableHeartMinute] {
        if let openHeart { heart[openHeart.day] = openHeart.block }
        openHeart = nil
        var out: [WearableHeartMinute] = []
        for day in heart.keys.sorted() {
            guard let block = heart.removeValue(forKey: day) else { continue }
            for minute in 0..<1440 where block.count[minute] > 0 {
                out.append(WearableHeartMinute(ts: day * 86_400 + minute * 60,
                                               bpm: Int((block.sum[minute] / Float(block.count[minute])).rounded())))
            }
        }
        return out
    }

    /// The export's nights and the old layout's, without a second copy of any.
    private func keptNights(_ minutes: [WearableHeartMinute]) -> [WearableSleepSession] {
        // Stages of a night whose own row is missing still are a night, from the first to the last of them.
        for (id, segments) in stages where nights[id] == nil {
            guard let start = segments.map(\.start).min(), let end = segments.map(\.end).max(),
                  end - start <= 36 * 3600 else { continue }
            nights[id] = Night(start: start, end: end, asleep: nil, awake: nil)
        }
        var candidates = nights.map { (night: session(id: $0.key, $0.value), isCSV: true) }
        candidates += oldNights.map { (night: $0, isCSV: false) }
        candidates.sort { a, b in
            if a.night.stages.isEmpty != b.night.stages.isEmpty { return b.night.stages.isEmpty }
            if a.isCSV != b.isCSV { return a.isCSV }
            if Self.length(a.night) != Self.length(b.night) { return Self.length(a.night) > Self.length(b.night) }
            return a.night.start < b.night.start
        }
        // Kept nights by the UTC day they start in: one that overlaps starts within 36 hours.
        var kept: [Int: [WearableSleepSession]] = [:]
        for (night, _) in candidates {
            let day = Int(night.start.timeIntervalSince1970) / 86_400
            let clash = ((day - 2)...(day + 2)).contains { near in
                kept[near, default: []].contains { $0.start < night.end && $0.end > night.start }
            }
            if !clash { kept[day, default: []].append(night) }
        }
        return kept.values.flatMap { $0 }.sorted { $0.start < $1.start }.map { night in
            var night = night
            let rates = Self.slice(minutes, from: night.start, to: night.end)
            if !rates.isEmpty {
                night.avgHr = night.avgHr ?? Int((Double(rates.reduce(0) { $0 + $1.bpm }) / Double(rates.count)).rounded())
                night.lowestHr = night.lowestHr ?? rates.map(\.bpm).min()
            }
            return night
        }
    }

    private func session(id: String, _ night: Night) -> WearableSleepSession {
        // In order, without the copies an overlapping file brought, and none reaching into the one before.
        var segments: [Stage] = []
        for stage in (stages[id] ?? []).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
            let from = max(stage.start, segments.last?.end ?? night.start), to = min(stage.end, night.end)
            if to > from { segments.append(Stage(start: from, end: to, name: stage.name)) }
        }
        func total(_ name: String) -> Double {
            Double(segments.filter { $0.name == name }.reduce(0) { $0 + $1.end - $1.start }) / 60
        }
        let staged = segments.contains { $0.name == "deep" || $0.name == "rem" }
        let asleep = night.asleep ?? (segments.isEmpty ? nil : total("deep") + total("light") + total("rem"))
        let awake = night.awake ?? (segments.isEmpty ? nil : total("wake"))
        let efficiency = asleep.flatMap { asleep -> Double? in
            let inBed = asleep + (awake ?? 0)
            return awake != nil && inBed > 0 ? min(100, asleep / inBed * 100) : nil
        }
        return WearableSleepSession(
            start: Date(timeIntervalSince1970: TimeInterval(night.start)), end: Date(timeIntervalSince1970: TimeInterval(night.end)),
            deepMin: staged ? total("deep") : nil, lightMin: staged ? total("light") : nil, remMin: staged ? total("rem") : nil,
            awakeMin: awake, totalSleepMin: asleep, efficiencyPct: efficiency, sleepScore: scores[id],
            stages: segments.map {
                WearableSleepStageInterval(stage: $0.name, start: Date(timeIntervalSince1970: TimeInterval($0.start)),
                                           end: Date(timeIntervalSince1970: TimeInterval($0.end)))
            })
    }

    private func filled(_ workout: WearableWorkout, from minutes: [WearableHeartMinute]) -> WearableWorkout {
        guard workout.avgHr == nil || workout.maxHr == nil else { return workout }
        let rates = Self.slice(minutes, from: workout.start, to: workout.end)
        guard !rates.isEmpty else { return workout }
        var workout = workout
        workout.avgHr = workout.avgHr ?? Int((Double(rates.reduce(0) { $0 + $1.bpm }) / Double(rates.count)).rounded())
        workout.maxHr = workout.maxHr ?? rates.map(\.bpm).max()
        return workout
    }

    private static func slice(_ minutes: [WearableHeartMinute], from: Date, to: Date) -> ArraySlice<WearableHeartMinute> {
        func firstIndex(at ts: Int) -> Int {
            var low = 0, high = minutes.count
            while low < high {
                let middle = (low + high) / 2
                if minutes[middle].ts < ts { low = middle + 1 } else { high = middle }
            }
            return low
        }
        let start = firstIndex(at: Int(from.timeIntervalSince1970))
        return minutes[start..<max(start, firstIndex(at: Int(to.timeIntervalSince1970)))]
    }

    private static func length(_ night: WearableSleepSession) -> Double {
        night.totalSleepMin ?? night.end.timeIntervalSince(night.start) / 60
    }

    private static func copySleep(from old: WearableDailyRow, to row: inout WearableDailyRow) {
        row.totalSleepMin = old.totalSleepMin
        row.deepMin = old.deepMin
        row.lightMin = old.lightMin
        row.remMin = old.remMin
        row.awakeMin = old.awakeMin
        row.efficiencyPct = old.efficiencyPct
    }
}
