import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The Energy detail screen on Android (parity plan 2.3), after Apple's `EnergyDetailView`: the last 30 days'
/// summaries, one day's burn-rate curve with its training bands and the split of active energy, and a comparison
/// curve (the day before, or the median of the 7 or 30 days before). The day rate and the reference curve are read
/// as `Repository.energyDayRate` and `Repository.energyReferenceRate` read them; every figure and label arrives
/// resolved, so the Kotlin screen only draws it.
enum CoreEnergyDetail {
    static let historyDays = 30

    struct Output: Encodable {
        var today: String
        var day: String
        var summaries: [Summary]
        var selected: Summary?
        var points: [Point]
        var bands: [Band]
        var trainingKcal: Double?
        var movementKcal: Double?
        var comparison: String
        var comparisonPoints: [Point]
        var comparisonCaption: String?
        var comparisonUnavailable: String?
        /// Eaten per day in the window, from every source in precedence order (`NutritionReads.nutritionByDay`).
        var intake: [String: Double] = [:]
        /// A usual day's burn (`EnergyUsualDay`), nil before five finished days.
        var usualTotal: Double?
        /// What the shown day's figure rests on, in one sentence (`EnergyQualityNote`); nil on a solidly measured day.
        var note: String?
        /// "How this was calculated" for the shown day (`EnergyCalculationRows`), and the long-horizon estimate from
        /// food and weigh-ins beside it, with how certain that one is.
        var calculation: [EnergyCalculationRows.Item] = []
        var adaptive: [EnergyCalculationRows.Item] = []
        var adaptiveConfidence: String?
        /// The burn as the Today tile states it (`tile`), from these summaries: the page's days and the tile's are one.
        var tile: CoreTileReading?
    }
    struct Summary: Encodable {
        var day: String
        var total: Double?, active: Double?, basal: Double?, bmr24h: Double?
        /// A usual day's burn for the Today card's bar; set by `today` alone, the page carries its own.
        var usualTotal: Double?
        /// Everyday burn (awake still time above lying basal), a strap day only; inside `total`, not `active`.
        var everyday: Double?
        var projectedLow: Double?, projectedHigh: Double?, projected: Double?
        var source: String, sourceLabel: String
        var confidence: String, confidenceLabel: String
        var compactLine: String?
        /// The part of `everyday` digestion cost (`Digestion`), and whether it came from a fully logged day's food.
        var digestion: Double?
        var digestionFromLog: Bool = false
        /// A finished day's likely range (`EnergyRange.likely`), narrowed once the scale corrects the strap.
        var likelyLow: Double?, likelyHigh: Double?
        var likelyByScale: Bool = false
        /// The share of the day so far that was measured (`EnergyCoverage.overall`, 0 to 1), for the Lumen energy card.
        var coverageOverall: Double?
    }

    /// The day's whole burn as the Today tile states it, from the summaries the page draws.
    static func tile(_ summaries: [Summary], today: String) -> CoreTileReading {
        let points = summaries.compactMap { s in s.total.map { (day: s.day, value: $0) } }.sorted { $0.day < $1.day }
        return CoreTileReading(TileHistory(points), key: "energy_kcal", todayKey: today)
    }

    /// Active energy day by day as its tile and its page state it, `Repository.tileHistory`'s reading: the health store's
    /// own days, the others from the energy model. Without a profile the model has nothing to add.
    @MainActor
    static func activeHistory(reader: StoreReader, settings: CoreGoals.Settings, from: String, today: String,
                              now: Date = Date()) async -> CoreTileReading {
        let key = "active_kcal"
        let rows = await CoreRead.dailyRows(from: from, to: today, reader: reader)
        let stored = await reader.tileHistory(key: key, from: from, to: today, dailyRows: rows, suppressedSleepWakeDays: [])
        guard let profile = settings.energyProfile else { return CoreTileReading(stored, key: key, todayKey: today) }
        let span = WeightSeries.date(forDay: from).map { Int(now.timeIntervalSince($0) / 86_400) + 1 } ?? longestHistoryDays
        let prior = await NutritionReads.adaptiveEstimate(reader: reader, asOf: now)?.estimatedDailyKcal
        let summaries = await CoreEnergyPlan.summaries(reader: reader, settings: settings, profile: profile,
                                                       days: min(max(span, 1), longestHistoryDays), now: now, adaptivePrior: prior)
            .filter { $0.day >= from && $0.day <= today }
        let filled = EnergySeries.filling(zip(stored.days, stored.values).map { (day: $0, value: $1) }, key: key,
                                          summaries: summaries)
        return CoreTileReading(TileHistory(filled, filled: stored.filled), key: key, todayKey: today)
    }

    /// The whole history as the iPhone's page reads it (`Repository.exploreSeries`).
    static let longestHistoryDays = 4_000

    /// `run` counts the stretches of measured time: a line is drawn within one and never across the gap to the next.
    struct Point: Encodable { var start: Double, duration: Double, kcalPerMinute: Double, run: Int }
    struct Band: Encodable { var start: Double, end: Double, sport: String }

    @MainActor
    static func read(reader: StoreReader, settings: CoreGoals.Settings, day requested: String?, comparison: String,
                     strapPaired: Bool = false, now: Date = Date()) async -> Output {
        // The LOGICAL day (04:00 roll), as Today and iOS's Energy page: at 01:00 the page opens on the evening before,
        // not on an hour-old calendar day (review 2026-12-17).
        let today = LogicalDay.key(now)
        let day = requested.flatMap { $0.isEmpty ? nil : $0 } ?? today
        let mode = ["previousDay", "sevenDay", "thirtyDay"].contains(comparison) ? comparison : "sevenDay"
        guard let profile = settings.energyProfile else {
            return Output(today: today, day: day, summaries: [], points: [], bands: [], comparison: mode, comparisonPoints: [])
        }
        // The adaptive estimate is the summaries' prior, as `energySummaries` reads it on Apple.
        let adaptive = await NutritionReads.adaptiveEstimate(reader: reader, asOf: now)
        let days = await CoreEnergyPlan.summaries(reader: reader, settings: settings, profile: profile, days: historyDays,
                                                  now: now, adaptivePrior: adaptive?.estimatedDailyKcal)
        let summaries = days.map(summary)
        let shown = days.last { $0.day == day }
        let rate = await dayRate(reader: reader, settings: settings, day: day)
        let selected = summaries.last { $0.day == day }
        var training: Double?, movement: Double?
        if let fraction = rate.fraction, let active = selected?.active {
            training = active * fraction
            movement = active - active * fraction
        }
        var compare: [EnergyBurnRate.Point] = []
        var caption: String?, unavailable: String?
        if mode == "previousDay" {
            if let previous = previousDay(day) {
                compare = await dayRate(reader: reader, settings: settings, day: previous).points
                if compare.isEmpty { unavailable = String(localized: "The day before has no minute-by-minute record.") }
            }
        } else {
            let window = mode == "sevenDay" ? 7 : 30
            if let reference = await referenceRate(reader: reader, profile: profile, before: day, windowDays: window) {
                compare = reference.points
                caption = String(localized: "Median of \(reference.sampleDays) of the last \(reference.windowDays) days")
            } else {
                unavailable = String(localized: "Not enough fully measured days yet to show a \(window)-day average.")
            }
        }
        func points(_ p: [EnergyBurnRate.Point]) -> [Point] {
            EnergyBurnRate.runs(p).enumerated().flatMap { run, points in
                points.map { Point(start: $0.startSeconds, duration: $0.durationSeconds, kcalPerMinute: $0.kcalPerMinute, run: run) }
            }
        }
        let oldest = summaries.map(\.day).min() ?? today
        let intake = await NutritionReads.nutritionByDay(store: reader.store, from: oldest, to: today).compactMapValues(\.calories)
        var calculation: [EnergyCalculationRows.Item] = []
        if let shown {
            let model = ((try? await reader.store.whoopDailyEnergy(deviceId: reader.activeDeviceId, from: day, to: day)) ?? [])
                .first { $0.modelVersion == WhoopDailyEnergyEstimate.modelVersion }
            calculation = EnergyCalculationRows.provenance(shown, model: model, heightCm: profile.heightCm,
                                                           bodyUnits: UnitPrefs.bodySystem)
        }
        return Output(today: today, day: day, summaries: summaries, selected: selected, points: points(rate.points),
                      bands: rate.bands, trainingKcal: training, movementKcal: movement, comparison: mode,
                      comparisonPoints: points(compare), comparisonCaption: caption, comparisonUnavailable: unavailable,
                      intake: intake, usualTotal: EnergyUsualDay.total(summaries.map { (day: $0.day, total: $0.total) }, today: today),
                      note: shown.flatMap { EnergyQualityNote.text($0, strapPaired: strapPaired, lastStrapSync: settings.lastSync, now: now) },
                      calculation: calculation,
                      adaptive: adaptive.map { EnergyCalculationRows.adaptive($0, scaleApplies: shown?.scaleCorrectionFactor != nil) } ?? [],
                      adaptiveConfidence: adaptive.map { EnergyCalculationRows.adaptiveConfidence($0.confidence) },
                      tile: tile(summaries, today: today))
    }

    /// Today's summary alone, for the Today card (`EnergyCard`): the same 30-day read, without the day's curve.
    @MainActor
    static func today(reader: StoreReader, settings: CoreGoals.Settings, now: Date = Date()) async -> Summary? {
        guard let profile = settings.energyProfile else { return nil }
        let prior = await NutritionReads.adaptiveEstimate(reader: reader, asOf: now)?.estimatedDailyKcal
        let today = StoreReader.localDayKey(now)
        let all = await CoreEnergyPlan.summaries(reader: reader, settings: settings, profile: profile, days: historyDays,
                                                 now: now, adaptivePrior: prior).map(summary)
        var out = all.last { $0.day == today }
        out?.usualTotal = EnergyUsualDay.total(all.map { (day: $0.day, total: $0.total) }, today: today)
        return out
    }

    static func summary(_ s: DailyEnergySummary) -> Summary {
        var out = plainSummary(s)
        // The engine's own today (a forecast status only today carries), not a second reading of the clock.
        let likely = EnergyRange.likely(s, isToday: s.forecastStatus != .unavailable)
        out.likelyLow = likely?.low
        out.likelyHigh = likely?.high
        out.likelyByScale = likely?.narrowedByScale ?? false
        out.coverageOverall = s.coverage.overall
        return out
    }

    private static func plainSummary(_ s: DailyEnergySummary) -> Summary {
        Summary(day: s.day, total: s.totalBurnedSoFar, active: s.activeBurnedSoFar, basal: s.basalBurnedSoFar,
                bmr24h: s.estimatedBMR24h, everyday: s.everydayBurnedSoFar, projectedLow: s.projectedRangeKcal?.lowerBound,
                projectedHigh: s.projectedRangeKcal?.upperBound, projected: s.projectedTotalBurn, source: s.source.rawValue, sourceLabel: EnergyProvenance.sourceLabel(s.source),
                confidence: "\(s.confidence)", confidenceLabel: EnergyProvenance.confidenceLabel(s.confidence),
                compactLine: EnergyProvenance.compactLine(s),
                digestion: s.digestionBurnedSoFar, digestionFromLog: s.digestionFromLog)
    }

    static func previousDay(_ day: String) -> String? {
        guard let date = WeightSeries.date(forDay: day),
              let previous = Calendar.current.date(byAdding: .day, value: -1, to: date) else { return nil }
        return StoreReader.localDayKey(previous)
    }

    /// `Repository.energyDayRate`: the stored five-minute buckets (active scaled by an active Watch calibration),
    /// the sessions inside the day (cross-source twins once) and the share of active energy inside them.
    static func dayRate(reader: StoreReader, settings: CoreGoals.Settings, day: String)
        async -> (points: [EnergyBurnRate.Point], bands: [Band], fraction: Double?) {
        let store = reader.store
        guard let noon = WeightSeries.date(forDay: day) else { return ([], [], nil) }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: noon)
        let startTs = Int(start.timeIntervalSince1970)
        let endTs = Int((calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)).timeIntervalSince1970)
        let rows = (try? await store.whoopEnergyBuckets(deviceId: reader.activeDeviceId, day: day)) ?? []
        let activeFactor = await calibrationFactor(store: store, deviceId: reader.activeDeviceId,
                                                   optedIn: settings.energyCalibrationEnabled)
        let slices = rows.map {
            EnergyBurnRate.Slice(startSeconds: Double($0.bucketStart - startTs), durationSeconds: Double($0.durationSeconds),
                                 basalKcal: $0.basalKcal, activeKcal: $0.activeKcal * activeFactor)
        }
        let sessions = WorkoutSource.dedupCrossSource(
            await reader.rawWorkoutRows(from: startTs - 2 * 86_400, to: endTs,
                                        dismissedDetectedSpans: settings.dismissedWorkoutSpans))
            .filter { $0.endTs > startTs && $0.startTs < endTs }
            .sorted { $0.startTs < $1.startTs }
        let bands = sessions.map { Band(start: Double(max($0.startTs, startTs) - startTs),
                                        end: Double(min($0.endTs, endTs) - startTs), sport: $0.sport) }
        let split = EnergyBurnRate.activeSplit(slices: slices,
                                               training: bands.map { .init(startSeconds: $0.start, endSeconds: $0.end) })
        let total = split.training + split.movement
        return (EnergyBurnRate.measured(slices: slices), bands, total > 0 ? split.training / total : nil)
    }

    /// The Watch reference multiplier on active energy, applied only while it is active (`energyCalibrationState`).
    static func calibrationFactor(store: WhoopStore, deviceId: String, optedIn: Bool) async -> Double {
        guard optedIn, let row = try? await store.energyCalibrationModel(deviceId: deviceId),
              row.enabled, row.modelVersion == EnergyCalibrationFit.modelVersion else { return 1 }
        return row.factor
    }

    /// `Repository.energyReferenceRate`: the median hourly curve over the `windowDays` days before `day`, from the
    /// days of this model generation that were measured enough to qualify.
    static func referenceRate(reader: StoreReader, profile: UserProfile, before day: String, windowDays: Int)
        async -> EnergyBurnRate.Reference? {
        let store = reader.store
        guard let noon = WeightSeries.date(forDay: day),
              let previous = Calendar.current.date(byAdding: .day, value: -1, to: noon),
              let first = Calendar.current.date(byAdding: .day, value: -windowDays, to: noon) else { return nil }
        let from = StoreReader.localDayKey(first), to = StoreReader.localDayKey(previous)
        let hours = (try? await store.whoopEnergyHours(deviceId: reader.activeDeviceId, from: from, to: to)) ?? []
        let daily = (try? await store.whoopDailyEnergy(deviceId: reader.activeDeviceId, from: from, to: to)) ?? []
        let eligible = Set(daily.filter {
            EnergyBurnRate.dayQualifies(modelVersion: $0.modelVersion, representedSeconds: $0.representedSeconds)
        }.map(\.day))
        guard !eligible.isEmpty else { return nil }
        var byDay: [String: [Double]] = [:]
        for row in hours where eligible.contains(row.day) && (0...23).contains(row.hour) {
            byDay[row.day, default: [Double](repeating: 0, count: 24)][row.hour] += row.activeKcal
        }
        // `bodyFatResolver`: the day's body fat for a formula that needs it, none otherwise.
        var dayProfile = profile
        dayProfile.bodyFatPercent = nil
        if profile.basalFormula.needsBodyFat {
            let metrics = await BodyMetricsReader.read(reader: reader, activeDeviceId: reader.activeDeviceId, days: 4_000)
            dayProfile.bodyFatPercent = metrics.asOf("body_fat", day: day)?.value
        }
        return EnergyBurnRate.reference(
            days: byDay.sorted { $0.key < $1.key }.map { .init(day: $0.key, activeKcalByHour: $0.value) },
            windowDays: windowDays, basalKcalPerDay: Calories.bmrKcalPerDay(profile: dayProfile))
    }
}
