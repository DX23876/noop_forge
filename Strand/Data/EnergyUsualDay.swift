import Foundation
import StrandAnalytics

/// A usual day's burn, shared by the iPhone and the Android core: the median total of the finished days given, from
/// five of them on. The Energy page's ring fills to it, its history draws it as a dashed line, and Today's Energy card
/// compares against it, so the three cannot disagree. Display only; nothing is stored. Analysis migration
/// required: no.
enum EnergyUsualDay {
    /// `totals` are (day, total burned) pairs; `today` is left out, since its total is still running.
    static func total(_ totals: [(day: String, total: Double?)], today: String) -> Double? {
        // Days before today only: with today the LOGICAL day (04:00 roll), the calendar row after midnight is
        // younger still and must not count as a finished day.
        let sorted = totals.filter { $0.day < today }.compactMap(\.total).filter { $0 > 0 }.sorted()
        guard sorted.count >= 5 else { return nil }
        let mid = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}

/// The energy measures day by day, shared by the iPhone and the Android core.
enum EnergySeries {
    /// `series` with every day it lacks filled from the energy summaries: the day's total for `energy_kcal`, its active
    /// part for `active_kcal`. An existing point wins its day.
    static func filling(_ series: [(day: String, value: Double)], key: String,
                        summaries: [DailyEnergySummary]) -> [(day: String, value: Double)] {
        var byDay = Dictionary(series.map { ($0.day, $0.value) }, uniquingKeysWith: { first, _ in first })
        for summary in summaries where byDay[summary.day] == nil {
            let value = key == "active_kcal" ? summary.activeBurnedSoFar : summary.totalBurnedSoFar
            if let value, value.isFinite, value >= 0 { byDay[summary.day] = value }
        }
        return byDay.keys.sorted().map { (day: $0, value: byDay[$0]!) }
    }
}
