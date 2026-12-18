import Foundation
import WhoopStore

/// The same day total for hydration cards and goals: manual and imported water are separate
/// inputs, summed only on read. Missing days remain zero in the complete requested day window.
///
/// Days are LOGICAL days (`LogicalDay`, rolling at 04:00): a drink logged at 01:30 is stored under the evening
/// before (`day(of:)`), and the window ends on the logical today, so the bars, the Today card and the hydration
/// page name the same day Today does.
public enum HydrationRead {
    public static let sourceId = "hydration"
    public static let manualKey = "hydration"
    public static let importedKey = "hydrationImported"

    /// The day a drink logged at `loggedAt` counts to: its logical day. The one rule both the hand log and the
    /// readers use, so a drink is written to the day it is shown on.
    public static func day(of loggedAt: Date) -> String { LogicalDay.key(loggedAt) }

    public static func history(store: WhoopStore?, days: Int, now: Date) async -> [(day: String, value: Double)] {
        let n = max(1, days)
        let today = LogicalDay.date(now)
        let from = today.addingTimeInterval(-Double(n - 1) * 86_400)
        let fromKey = StoreReader.localDayKey(from), toKey = StoreReader.localDayKey(today)
        var byDay: [String: Double] = [:]
        if let store {
            for key in [manualKey, importedKey] {
                let points = (try? await store.metricSeries(deviceId: sourceId, key: key, from: fromKey, to: toKey)) ?? []
                for point in points { byDay[point.day, default: 0] += point.value }
            }
        }
        return (0..<n).map { index in
            let key = StoreReader.localDayKey(today.addingTimeInterval(-Double(n - 1 - index) * 86_400))
            return (key, byDay[key] ?? 0)
        }
    }
}
