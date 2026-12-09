import Foundation
import GRDB

extension WhoopStore {
    /// Store a health platform's nights for `[from, to)` as the platform now reports them.
    ///
    /// A watch can revise a night after the fact (a late sync moves its first sample), which changes the
    /// night's start and so its key. A plain upsert would then keep both versions, and the analysis would
    /// see two overlapping nights. So every night this device holds in the window that the platform no
    /// longer reports is removed first, unless the wearer corrected it by hand.
    @discardableResult
    public func replaceHealthPlatformSleepSessions(_ sessions: [CachedSleepSession], deviceId: String,
                                                   from: Int, to: Int) async throws -> Int {
        let keep = Set(sessions.map(\.startTs))
        try syncWrite { db in
            let stale = try Int.fetchAll(db, sql: """
                SELECT startTs FROM sleepSession
                WHERE deviceId = ? AND startTs >= ? AND startTs < ? AND userEdited = 0
                """, arguments: [deviceId, from, to]).filter { !keep.contains($0) }
            for ts in stale {
                try db.execute(sql: "DELETE FROM sleepSession WHERE deviceId = ? AND startTs = ?",
                               arguments: [deviceId, ts])
            }
        }
        return try await upsertSleepSessions(sessions, deviceId: deviceId)
    }
}
