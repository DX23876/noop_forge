import Foundation
import GRDB

/// Imported workouts the wearer removed from NOOP (DX23876/noop#73). The session stays in Apple Health or Health
/// Connect; NOOP keeps its source and exact start, and the database turns away every later import of it.
extension WhoopStore {
    /// The import namespaces a wearer may remove a session from. Every other import stays read-only.
    ///
    /// `activity-file` (an imported GPX, TCX or FIT) joined the two health stores: a file imported by mistake, or under
    /// the wrong sport, was otherwise stuck in the list for good. The trigger keeps it away if the same file is
    /// imported again; the file itself is never touched.
    public static let removableImportSources: Set<String> = ["apple-health", "health-connect", "activity-file"]

    /// Removes the session starting at `startTs` from `deviceId`'s imports and everything derived from it, and marks
    /// it so no import brings it back, whatever sport or end a later import gives it. Sessions with another start, and
    /// every other source, are untouched. False when the source is not an import or nothing was stored there.
    @discardableResult
    public func removeImportedWorkout(deviceId: String, startTs: Int) async throws -> Bool {
        guard Self.removableImportSources.contains(deviceId) else { return false }
        return try syncWrite { db in
            guard try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM workout WHERE deviceId = ? AND startTs = ?",
                                   arguments: [deviceId, startTs]) ?? 0 > 0 else { return false }
            // The mark and the removal are one transaction, so a crash leaves neither without the other.
            try db.execute(sql: "INSERT OR IGNORE INTO removedImport (deviceId, startTs) VALUES (?, ?)",
                           arguments: [deviceId, startTs])
            for table in ["workout", "workoutHeartRateFill", "workoutElevation"] {
                try db.execute(sql: "DELETE FROM \(table) WHERE deviceId = ? AND startTs = ?",
                               arguments: [deviceId, startTs])
            }
            try db.execute(sql: "DELETE FROM trainingSessionLoad WHERE startTs = ?", arguments: [startTs])
            try Self.markHostWrite(db)
            return true
        }
    }

    static func isRemovedImport(deviceId: DatabaseValue, startTs: DatabaseValue, in db: Database) throws -> Bool {
        try Int.fetchOne(db, sql: "SELECT 1 FROM removedImport WHERE deviceId = ? AND startTs = ?",
                         arguments: [deviceId, startTs]) != nil
    }
}
