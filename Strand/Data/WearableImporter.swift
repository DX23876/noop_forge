import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore
import StrandImport
import WhoopProtocol

/// Maps a parsed Oura / Fitbit / Garmin own-data export into the on-device WhoopStore tables the UI
/// reads — `dailyMetric`, `sleepSession`, and the generic `metricSeries` — under a per-brand Data
/// Source id ("oura-import" / "fitbit-import" / "garmin-import"), so importing lights up the history
/// immediately as its own source distinct from WHOOP.
///
/// HONEST DATA: only fields the export carried are written. The brand's OWN scores (Oura readiness,
/// any sleep score) are stored under REFERENCE metric keys only — never as NOOP's Charge/Effort/Rest.
/// NOOP recomputes its own scores downstream from the imported raw RHR / HRV / sleep, exactly as it
/// does for every other imported source. Fully offline — the parse never touches the network.
enum WearableImporter {

    /// The Oura/Fitbit/Garmin export mapping revision, stamped into the Import test-mode parser line.
    static let importerVersion = 2

    @discardableResult
    static func importExport(url: URL, into store: WhoopStore,
                             trace: (@Sendable ([String]) -> Void)? = nil) async throws -> WearableImportResult {
        let result = try ImportCoordinator().importWearableExport(from: url)
        return try await write(result, into: store, trace: trace)
    }

    /// Writes a parsed export. A large export comes in several parts (Google splits its archives) and may be
    /// imported again later, so a day keeps what this file does not carry, a day's running totals never shrink, and
    /// a night already stored is not written a second time.
    @discardableResult
    static func write(_ result: WearableImportResult, into store: WhoopStore,
                      trace: (@Sendable ([String]) -> Void)? = nil) async throws -> WearableImportResult {
        let deviceId = result.brand.sourceId
        var storedDays: [String: DailyMetric] = [:]
        if let first = result.days.map(\.day).min(), let last = result.days.map(\.day).max() {
            for row in try await store.dailyMetrics(deviceId: deviceId, from: first, to: last) { storedDays[row.day] = row }
        }

        // Day rollups → DailyMetric. HRV/recovery/respiration that the export lacks stay nil; NOOP
        // derives what it can locally. A brand's reference scores never populate `recovery`/`strain`.
        var metrics: [DailyMetric] = []
        let nights = try await nightChoices(result, stored: storedDays, store: store, deviceId: deviceId)
        for d in result.days {
            let had = storedDays[d.day]
            // The night's figures belong together: they come from this file as a whole or stay as they are.
            let night = nights[d.day] != .stored
            metrics.append(DailyMetric(
                day: d.day,
                totalSleepMin: night ? d.totalSleepMin : had?.totalSleepMin,
                efficiency: night ? d.efficiencyPct ?? sleepEfficiency(total: d.totalSleepMin, awake: d.awakeMin) : had?.efficiency,
                deepMin: night ? d.deepMin : had?.deepMin,
                remMin: night ? d.remMin : had?.remMin,
                lightMin: night ? d.lightMin : had?.lightMin,
                disturbances: nil,
                restingHr: d.restingHr ?? had?.restingHr,
                avgHrv: d.avgHrvMs ?? had?.avgHrv,
                recovery: nil,                 // NEVER the brand's readiness score
                strain: nil,
                exerciseCount: nil,
                spo2Pct: d.spo2Pct ?? had?.spo2Pct,
                skinTempDevC: d.skinTempDevC ?? had?.skinTempDevC,
                respRateBpm: d.respRateBpm ?? had?.respRateBpm))   // imported night resp now reaches the day rollup (#17)
        }
        // Capture the rows the store actually wrote (summed SQLite changes) for the Import test mode.
        let metricsWritten = try await store.upsertDailyMetrics(metrics, deviceId: deviceId)

        // Sleep sessions → CachedSleepSession. Oura/Garmin give duration breakdowns without a per-segment
        // hypnogram, so those sessions carry no stage JSON (we never synthesize a fake one); Fitbit's
        // optional `levels.data` hypnogram is mapped when present.
        var sessions: [CachedSleepSession] = []
        for s in result.sleeps {
            let startTs = Int(s.start.timeIntervalSince1970)
            let endTs = Int(s.end.timeIntervalSince1970)
            let segs: [[String: Any]] = s.stages.map {
                ["start": Int($0.start.timeIntervalSince1970),
                 "end": Int($0.end.timeIntervalSince1970),
                 "stage": $0.stage]
            }
            let json = segs.isEmpty ? nil : (try? JSONSerialization.data(withJSONObject: segs))
                .flatMap { String(data: $0, encoding: .utf8) }
            sessions.append(CachedSleepSession(
                startTs: startTs,
                endTs: endTs,
                efficiency: s.efficiencyPct ?? efficiency(segs: segs, start: startTs, end: endTs),
                restingHr: s.lowestHr ?? s.avgHr,   // sleeping-min HR ≈ resting; falls back to avg
                avgHrv: s.avgHrvMs,
                stagesJSON: json))
        }
        sessions = try await nightsToWrite(sessions, store: store, deviceId: deviceId)
        let sessionsWritten = try await store.upsertSleepSessions(sessions, deviceId: deviceId)
        let workoutsWritten = try await write(workouts: result.workouts, heartRate: result.heartRate,
                                              source: deviceId, into: store)
        for start in stride(from: 0, to: result.heartRate.count, by: heartRateBatch) {
            let batch = result.heartRate[start..<min(result.heartRate.count, start + heartRateBatch)]
            try await store.insert(Streams(hr: batch.map { HRSample(ts: $0.ts, bpm: $0.bpm) }), deviceId: deviceId)
        }

        // Generic metric series — every scalar keyed for the Metric Explorer + correlations. The brand's
        // own scores go under clearly-labelled reference keys (e.g. "ref_readiness_score"), so they're
        // browseable but never mistaken for a NOOP score.
        var points: [MetricPoint] = []
        func add(_ day: String, _ key: String, _ v: Double?) {
            if let v { points.append(MetricPoint(day: day, key: key, value: v)) }
        }
        // The day an export was made on is cut short in it, so an older export must not take steps back.
        let totals = try await storedTotals(result.days.map(\.day), store: store, deviceId: deviceId)
        func addTotal(_ day: String, _ key: String, _ v: Double?) {
            add(day, key, v.map { max($0, totals[key]?[day] ?? 0) })
        }
        for d in result.days {
            addTotal(d.day, "steps", d.steps.map(Double.init))
            addTotal(d.day, "distance_m", d.distanceM)
            addTotal(d.day, "energy_kcal", d.activeKcal)
            addTotal(d.day, "total_kcal", d.totalKcal)
            add(d.day, "avg_hr", d.avgHr.map(Double.init))
            add(d.day, "max_hr", d.maxHr.map(Double.init))
            add(d.day, "min_hr", d.minHr.map(Double.init))
            add(d.day, "rhr", d.restingHr.map(Double.init))
            add(d.day, "hrv", d.avgHrvMs)
            add(d.day, "skin_temp_dev_c", d.skinTempDevC)
            add(d.day, "spo2", d.spo2Pct)
            add(d.day, "vo2max", d.vo2max)
            add(d.day, "stress", d.avgStress.map(Double.init))
            // The same night as the day's row, or the two would say different things about it.
            if nights[d.day] != .stored {
                add(d.day, "sleep_total_min", d.totalSleepMin)
                add(d.day, "sleep_deep_min", d.deepMin)
                add(d.day, "sleep_light_min", d.lightMin)
                add(d.day, "sleep_rem_min", d.remMin)
            }
            // Reference-only: the brand's own scores, never a NOOP Charge/Effort/Rest input.
            add(d.day, "ref_readiness_score", d.readinessScore.map(Double.init))
            if nights[d.day] != .stored { add(d.day, "ref_sleep_score", d.sleepScore.map(Double.init)) }
        }
        try await store.upsertMetricSeries(points, deviceId: deviceId)

        // Import & Data Ingest test mode: emit the per-stage / reject / day-delta trace iff the mode is on.
        // The numbers are the import's own parsed + persisted counts, so emission changes nothing saved.
        if let trace {
            let daysMapped = Set(result.days.map { $0.day }).count
            let lines: [String] = [
                ImportTrace.parserVersionLine(sourceKind: result.brand.dataSourceKind, importerVersion: importerVersion),
                ImportTrace.stageLine(category: "days", rowsIn: result.days.count, rowsOut: metricsWritten),
                ImportTrace.stageLine(category: "sleeps", rowsIn: sessions.count, rowsOut: sessionsWritten),
                ImportTrace.stageLine(category: "workouts", rowsIn: result.workouts.count, rowsOut: workoutsWritten),
                // The Oura/Fitbit/Garmin parser drops unusable rows upstream in StrandImport; the app map
                // keeps every day/sleep, so the reject signal at this seam is the day-delta below.
                ImportTrace.rejectLine(droppedRows: 0, skippedSpans: result.summary.skippedSpans),
                ImportTrace.dayDeltaLine(category: "days", daysMapped: daysMapped, daysPersisted: metricsWritten),
            ]
            trace(lines)
        }

        return result
    }

    private static let heartRateBatch = 20_000

    enum NightChoice { case stored, file }

    /// Whose night a day shows after the import: the one it has or the one of this file.
    ///
    /// Google hands out a large export in parts, and the times of a night can come in another part than its stages. So
    /// a night without stages never takes the place of the same night with them, and of two different sleeps on one
    /// day the longer is the night, whichever file came first. `sameSleep` is nil when their times are not known.
    static func nightChoice(stored: DailyMetric, file: WearableDailyRow, sameSleep: Bool?) -> NightChoice {
        guard let new = file.totalSleepMin else { return .stored }
        guard let had = stored.totalSleepMin else { return .file }
        if sameSleep == false { return new > had ? .file : .stored }
        let hadStages = stored.deepMin != nil || stored.remMin != nil
        let newStages = file.deepMin != nil || file.remMin != nil
        if hadStages != newStages, sameSleep == true || hadStages { return hadStages ? .stored : .file }
        // Far shorter: a nap, or a night the export was made in the middle of.
        return new < had / 2 ? .stored : .file
    }

    private static func nightChoices(_ result: WearableImportResult, stored days: [String: DailyMetric], store: WhoopStore,
                                     deviceId: String) async throws -> [String: NightChoice] {
        let open = result.days.filter { $0.totalSleepMin != nil && days[$0.day]?.totalSleepMin != nil }
        var choices: [String: NightChoice] = [:]
        for d in result.days { if let had = days[d.day] { choices[d.day] = nightChoice(stored: had, file: d, sameSleep: nil) } }
        guard !open.isEmpty, let first = result.sleeps.map(\.start).min(), let last = result.sleeps.map(\.end).max() else { return choices }

        // A day's night is the longest sleep that ends on it.
        typealias Span = (start: Int, end: Int)
        func longest(_ spans: [Span]) -> [String: Span] {
            var out: [String: Span] = [:]
            for span in spans {
                let day = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(span.end)))
                if let known = out[day], known.end - known.start >= span.end - span.start { continue }
                out[day] = span
            }
            return out
        }
        let from = Int(first.timeIntervalSince1970) - 2 * 86_400, to = Int(last.timeIntervalSince1970) + 2 * 86_400
        let had = longest(try await store.sleepSessions(deviceId: deviceId, from: from, to: to, limit: .max)
            .map { ($0.effectiveStartTs, $0.endTs) })
        let new = longest(result.sleeps.map { (Int($0.start.timeIntervalSince1970), Int($0.end.timeIntervalSince1970)) })
        for d in open {
            guard let stored = days[d.day], let a = had[d.day], let b = new[d.day] else { continue }
            choices[d.day] = nightChoice(stored: stored, file: d, sameSleep: a.start < b.end && a.end > b.start)
        }
        return choices
    }

    private static func storedTotals(_ days: [String], store: WhoopStore,
                                     deviceId: String) async throws -> [String: [String: Double]] {
        guard let first = days.min(), let last = days.max() else { return [:] }
        var out: [String: [String: Double]] = [:]
        for key in ["steps", "distance_m", "energy_kcal", "total_kcal"] {
            let points = try await store.metricSeries(deviceId: deviceId, key: key, from: first, to: last)
            out[key] = Dictionary(points.map { ($0.day, $0.value) }, uniquingKeysWith: { _, last in last })
        }
        return out
    }

    /// Leaves out a night that is stored already with another start: the same sleep out of another layout or an earlier
    /// export. Imports from before the old JSON was read in the wearer's time zone stored its wall clock as UTC; such a
    /// night has the same length and starts off by exactly the zone's offset. What is stored stays as it is.
    private static func nightsToWrite(_ sessions: [CachedSleepSession], store: WhoopStore,
                                      deviceId: String) async throws -> [CachedSleepSession] {
        guard let first = sessions.map(\.startTs).min(), let last = sessions.map(\.endTs).max() else { return sessions }
        let day = 86_400
        let stored = try await store.sleepSessions(deviceId: deviceId, from: first - 2 * day, to: last + 2 * day, limit: .max)
        guard !stored.isEmpty else { return sessions }
        let starts = Set(stored.map(\.startTs))
        let byDay = Dictionary(grouping: stored) { $0.startTs / day }
        return sessions.filter { night in
            if starts.contains(night.startTs) { return true }
            let offset = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(night.startTs)))
            return !((night.startTs / day - 2)...(night.startTs / day + 2)).contains { near in
                (byDay[near] ?? []).contains { known in
                    (known.effectiveStartTs < night.endTs && known.endTs > night.startTs)
                        || (known.startTs == night.startTs + offset && known.endTs - known.startTs == night.endTs - night.startTs)
                }
            }
        }
    }

    /// The export's workouts go where every imported workout file goes (`activity-file`), with this export as their
    /// source, so the workout list, its duplicate check and the delete action treat them like any other. An activity
    /// that is there already from a file of its own is richer and stays. Steps stay on the workout: the export
    /// states the day's total itself.
    private static func write(workouts: [WearableWorkout], heartRate: [WearableHeartMinute], source: String,
                              into store: WhoopStore) async throws -> Int {
        guard let first = workouts.map(\.start).min(), let last = workouts.map(\.start).max() else { return 0 }
        let lane = ActivityFileImporter.sourceId
        let stored = try await store.workouts(deviceId: lane, from: Int(first.timeIntervalSince1970),
                                              to: Int(last.timeIntervalSince1970), limit: .max)
        let taken = Set(stored.filter { $0.source != source }.map { "\($0.startTs)|\($0.sport)" })
        var rows: [WorkoutRow] = []
        for w in workouts {
            let row = WorkoutRow(startTs: Int(w.start.timeIntervalSince1970), endTs: Int(w.end.timeIntervalSince1970),
                                 sport: sport(w.activity), source: source, durationS: w.end.timeIntervalSince(w.start),
                                 energyKcal: w.energyKcal, avgHr: w.avgHr, maxHr: w.maxHr,
                                 strain: nil,                  // never a fabricated cardiovascular strain
                                 distanceM: w.distanceM, zonesJSON: nil, notes: nil, steps: w.steps)
            if !taken.contains("\(row.startTs)|\(row.sport)") { rows.append(row) }
        }
        guard !rows.isEmpty else { return 0 }
        try await store.upsertDevice(id: lane, mac: nil, name: "Workout files")
        return try await store.upsertWorkouts(rows, deviceId: lane)
    }

    /// Fitbit's own names for activities that have another one here; the rest go through the names of activity files.
    static func sport(_ activity: String) -> String {
        switch activity.lowercased() {
        case "outdoor bike", "bike", "mountain bike", "spinning", "stationary bike": return "Cycling"
        case "treadmill", "outdoor run", "treadmill run": return "Running"
        case "outdoor walk", "treadmill walk": return "Walking"
        case "outdoor hike": return "Hiking"
        case "weights", "weightlifting": return "Strength Training"
        case "swim", "pool swim": return "Swimming"
        case "workout", "sport": return "Activity"
        default: return ActivityFileImporter.workoutSport(from: activity)
        }
    }

    /// Asleep fraction of in-bed time, from the daily stage minutes (when the export gave no efficiency).
    private static func sleepEfficiency(total: Double?, awake: Double?) -> Double? {
        guard let total, total > 0 else { return nil }
        let awake = awake ?? 0
        let inBed = total + awake
        return inBed > 0 ? min(100, total / inBed * 100) : nil
    }

    /// Asleep fraction from the hypnogram segments (non-wake ÷ in-bed span).
    private static func efficiency(segs: [[String: Any]], start: Int, end: Int) -> Double? {
        guard end > start, !segs.isEmpty else { return nil }
        var asleep = 0
        for seg in segs {
            guard let s = seg["start"] as? Int, let e = seg["end"] as? Int,
                  let stage = seg["stage"] as? String, !SleepStageVocabulary.isWake(stage) else { continue }
            asleep += max(0, e - s)
        }
        return min(100, Double(asleep) / Double(end - start) * 100)
    }
}
