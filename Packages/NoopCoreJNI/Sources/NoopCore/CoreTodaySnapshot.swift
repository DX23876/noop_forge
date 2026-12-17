import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// `today.snapshot`: Charge, Rest and Effort as Today's rings show them, from the block the iPhone's Today page, home
/// screen widget and watch read (`TodaySnapshot`), over the reads the iPhone gives it: the daily rows its repository
/// holds (`Repository.refresh`, 120 days), the day's imported Rest, the stored Rest traits and the 30-day Rest series.
/// Android's Today and both of its widget producers read their rings from here, so the two phones cannot show
/// different rings for one day. It reads and writes nothing else. Effort's live figure stays its own op
/// (`read.liveEffort`, floored at `storedEffort`): it is the heaviest read and the widget producers refresh it every
/// minute, while this snapshot only changes with the store.
enum CoreTodaySnapshot {
    /// The window of days the iPhone's repository holds (`Repository.refresh(days:)`).
    static let windowDays = 120
    /// The Rest series Today carries from (`TodaySnapshot.restSeriesDays` in the app).
    static let restSeriesDays = 30

    struct Out: Encodable, Equatable {
        /// The day the rings describe, and whether it is today (the live Effort applies only then).
        var day: String
        var isToday: Bool
        /// The number the Charge ring draws, nil for an empty ring.
        var charge: Double?
        /// scored, carried, calibrating or noData.
        var chargeState: String
        /// For a carried Charge, the night it comes from and whether that night is past the freshness cap.
        var carriedDay: String?
        var carriedStale: Bool?
        /// While the baseline is learning, how many nights of its seed it has.
        var calibratingNights: Int?
        var rest: Double?
        /// The stored Effort the ring floors at, and the ring's figure without the live score.
        var storedEffort: Double?
        var effort: Double?
    }

    /// The snapshot for `day` (nil is today), as `TodaySnapshot` builds it.
    static func snapshot(reader: StoreReader, day: String?, hrvEpoch: Double, recoveryEpoch: Double,
                         suppressedWakeDays: Set<String> = [], now: Date = Date()) async -> TodaySnapshot {
        let logicalKey = LogicalDay.key(now)
        let localKey = StoreReader.localDayKey(now)
        let shown = day ?? logicalKey
        // A day paged back past the window still reads its own row and series point.
        let from = min(StoreReader.localDayKey(now.addingTimeInterval(-Double(windowDays) * 86_400)), shown)
        let seriesFrom = min(StoreReader.localDayKey(now.addingTimeInterval(-Double(restSeriesDays) * 86_400)), shown)
        let to = StoreReader.localDayKey(now.addingTimeInterval(86_400))
        let days = await CoreRead.dailyRows(from: from, to: to, reader: reader)
        let importedRest = await reader.unionMetricSeries(key: "sleep_performance", from: shown, to: shown)
            .last(where: { $0.day == shown })?.value
        let restTraits = await reader.restTraits(from: from, to: to)
        let series = await reader.exploreSeries(key: "sleep_performance", source: MetricResolver.whoopSource,
                                                from: seriesFrom, to: to, dailyRows: days,
                                                suppressedSleepWakeDays: suppressedWakeDays)
        return TodaySnapshot(days: days, logicalKey: logicalKey, localKey: localKey, importedRest: importedRest,
                             restTraits: restTraits, restSeries: series, hrvEpoch: hrvEpoch,
                             recoveryEpoch: recoveryEpoch, dayKey: shown)
    }

    static func out(_ s: TodaySnapshot) -> Out {
        var out = Out(day: s.dayKey, isToday: s.isToday, charge: s.charge.pct, chargeState: "noData",
                      rest: s.rest, storedEffort: s.storedEffort, effort: s.effort(live: nil))
        switch s.charge {
        case .scored: out.chargeState = "scored"
        case .carried(_, let day, _):
            out.chargeState = "carried"
            out.carriedDay = day
            out.carriedStale = s.charge.carriedIsStale
        case .calibrating(let nights):
            out.chargeState = "calibrating"
            out.calibratingNights = nights
        case .noData: out.chargeState = "noData"
        }
        return out
    }
}
