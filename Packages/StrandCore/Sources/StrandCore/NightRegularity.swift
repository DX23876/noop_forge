import Foundation
import StrandAnalytics
import WhoopStore

// Analysis migration required: no. Reads what the import and the daily pass stored; nothing is stored or rescored.

/// How regular the bedtimes were up to one night, in percent: the one figure every page names "Regularity" (the Sleep tab,
/// the Rest page, a past day's Rest and both phones). The night's own stored figure wins, the import's before the one its
/// Rest was scored with; a night with neither is read from its last fourteen bedtimes.
public struct NightRegularity: Equatable, Sendable {
    public let value: Double?
    /// The mean over the window, oldest night to this one.
    public let usual: Double?
    public let series: [Double]

    public static let windowNights = 120
    static let bedtimeNights = 14

    /// - Parameters:
    ///   - wakeDay: the day the night ended on.
    ///   - imported: percent per day from an import.
    ///   - computed: percent per day from the daily pass (`RestTraitLookup.consistencyPctByDay`).
    ///   - onsets: when the main nights up to this one began (unix seconds), oldest first.
    public static func read(wakeDay: String, imported: [String: Double], computed: [String: Double], onsets: [Int],
                            timeZone: TimeZone = .current) -> NightRegularity {
        let series: [Double]
        if imported[wakeDay] ?? computed[wakeDay] != nil {
            let from = HealthspanWindow.dayKey(wakeDay, plus: -(windowNights - 1))
            series = computed.merging(imported) { _, imported in imported }
                .filter { $0.key >= from && $0.key <= wakeDay }.sorted { $0.key < $1.key }.map(\.value)
        } else {
            series = fromBedtimes(minutes(onsets.suffix(windowNights), timeZone))
        }
        return NightRegularity(value: series.last, usual: series.isEmpty ? nil : series.reduce(0, +) / Double(series.count),
                               series: series)
    }

    /// `read(...).value` without the nights before it, for a card that shows one figure.
    public static func value(wakeDay: String, imported: Double?, computed: Double?, onsets: [Int],
                             timeZone: TimeZone = .current) -> Double? {
        imported ?? computed ?? fromBedtimes(minutes(onsets.suffix(bedtimeNights), timeZone)).last
    }

    private static func minutes(_ onsets: ArraySlice<Int>, _ timeZone: TimeZone) -> [Int] {
        onsets.map { ts in
            let offset = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts)))
            return ((ts + offset) % 86_400 + 86_400) % 86_400 / 60
        }
    }

    /// 100 less the spread over two hours, over the fourteen bedtimes up to each; none before the third.
    /// - Parameter minutes: bedtimes as local minutes after midnight, oldest first.
    static func fromBedtimes(_ minutes: [Int]) -> [Double] {
        let clock = minutes.map { Double($0 < 720 ? $0 + 1_440 : $0) }
        return clock.indices.compactMap { i in
            let window = clock[max(0, i - bedtimeNights + 1)...i]
            guard window.count >= 3 else { return nil }
            let mean = window.reduce(0, +) / Double(window.count)
            let variance = window.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(window.count)
            return max(0, min(100, 100 * (1 - variance.squareRoot() / 120)))
        }
    }
}

extension StoreReader {
    /// The regularity up to the night that ended on `day`, from the store.
    public func nightRegularity(day: String, timeZone: TimeZone = .current) async -> NightRegularity? {
        guard let midnight = StoreReader.localDay(fromKey: day) else { return nil }
        let from = HealthspanWindow.dayKey(day, plus: -(NightRegularity.windowNights - 1))
        let start = Int(midnight.timeIntervalSince1970)
        func ended(_ ts: Int) -> String {
            AnalyticsEngine.dayString(ts, offsetSec: timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts))))
        }
        let imported = Dictionary(await unionMetricSeries(key: RestTraitLookup.consistencyKey, from: from, to: day)
            .map { ($0.day, $0.value) }, uniquingKeysWith: { first, _ in first })
        let nights = BedtimeRegularity.mainNights(
            sessions: await allSleepSessions(from: start - NightRegularity.windowNights * 86_400, to: start + 26 * 3_600)
                .map { SleepTimingConsistency.Interval(start: $0.effectiveStartTs, end: $0.endTs) },
            offsetSec: timeZone.secondsFromGMT(for: midnight), dayOf: ended)
        return NightRegularity.read(wakeDay: day, imported: imported,
                                    computed: await restTraits(from: from, to: day).consistencyPctByDay,
                                    onsets: nights.filter { $0.day <= day }.map(\.onsetTs), timeZone: timeZone)
    }
}
