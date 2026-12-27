import Foundation
import StrandAnalytics
import WhoopStore

/// The week's figures for every page that shows them (Trends "Week by week", the weekly report, the Mac's review), so
/// the same week cannot read 93 on one page and 87 on another.
///
/// Analysis migration required: no. Only stored daily values are averaged; nothing is scored again.
public enum WeekInReview {
    /// The digest of the week that holds `anchorDay`. A night's Rest is the one every other page shows
    /// (`TodaySnapshot.restValue`): an imported figure first, else the composite of the night's own row.
    public static func digest(days: [DailyMetric], importedRest: [String: Double], restTraits: RestTraitLookup, anchorDay: String,
                              effortDisplayFactor: Double = 1, firstWeekday: Int = 2) -> WeeklyDigest {
        var byMetric: [WeeklyMetric: [String: Double]] = [:]
        for d in days {
            byMetric[.charge, default: [:]][d.day] = d.recovery
            byMetric[.effort, default: [:]][d.day] = d.strain
            byMetric[.rest, default: [:]][d.day] = TodaySnapshot.restValue(of: d, importedPct: importedRest[d.day], restTraits: restTraits)
            byMetric[.rhr, default: [:]][d.day] = d.restingHr.map(Double.init)
            byMetric[.hrv, default: [:]][d.day] = d.avgHrv
        }
        return WeeklyDigestEngine.build(byMetric: byMetric, anchorDay: anchorDay, effortDisplayFactor: effortDisplayFactor,
                                        firstWeekday: firstWeekday)
    }

    /// How a figure moved, already rounded as it is printed: `amount` is never negative and `direction` is the way of
    /// that rounded amount. So an arrow never stands beside a 0, and up never beside a figure that went down.
    public struct Change: Equatable, Sendable {
        public let amount: Double
        /// 1 up, -1 down, 0 as before.
        public let direction: Int
    }

    public static func change(_ value: Double, from previous: Double, decimals: Int = 0) -> Change {
        let unit = pow(10, Double(decimals))
        let steps = ((value - previous) * unit).rounded()
        return Change(amount: abs(steps) / unit, direction: steps > 0 ? 1 : steps < 0 ? -1 : 0)
    }
}
