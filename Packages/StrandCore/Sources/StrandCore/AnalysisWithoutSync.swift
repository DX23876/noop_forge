import Foundation

/// When the idle tick should run the full day analysis (nights found, days closed, Charge scored) although
/// no history sync has completed.
///
/// The full analysis normally follows a completed strap offload, because that is when a night's data
/// arrives. A strap that holds its history back (firmware 50.43 and later, see `HelloLockState`) never
/// completes one, yet it still streams live heart rate the app banks itself, so nights and days can be
/// found from that. Without this rule such a strap never had a night found or a day closed: the idle tick
/// only refreshed today's activity, and the day stayed open until the 40-hour limit closed it.
///
/// Pure, so both platforms and the tests read one rule.
public enum AnalysisWithoutSync {
    /// A completed sync older than this no longer stands for the nights since.
    public static let staleSync: TimeInterval = 12 * 3600
    /// The least time between two such passes; the pass itself reuses every day whose inputs did not move.
    public static let minimumGap: TimeInterval = 2 * 3600

    /// - Parameters:
    ///   - historyEmpty: the strap answered offloads but banked nothing, twice in a row (5/MG).
    ///   - lastSyncedAt: unix seconds of the last completed offload, nil when none is known.
    ///   - lastPassAt: unix seconds of the last pass this rule started, nil when none.
    public static func isDue(now: TimeInterval, historyEmpty: Bool, lastSyncedAt: TimeInterval?,
                             lastPassAt: TimeInterval?) -> Bool {
        if let last = lastPassAt, now - last < minimumGap, now >= last { return false }
        if historyEmpty { return true }
        guard let synced = lastSyncedAt else { return false }
        return now - synced >= staleSync
    }
}
