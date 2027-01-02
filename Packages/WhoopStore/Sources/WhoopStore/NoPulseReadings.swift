import Foundation
import GRDB

extension WhoopStore {
    private static let noPulseRepairCursor = "workoutFile:noPulseRepair"

    /// Takes "no pulse" out of imported workout files. A FIT file writes 255 for it, and until 13.3.1 the import took that as a
    /// heart rate (issue 211): every gap in contact stood as 255 bpm and as the workout's maximum.
    ///
    /// The readings go, and average and maximum of the workouts they lay in are worked out again from what is left; without
    /// any reading the 255 goes and nothing takes its place. Other workouts keep the values their file gave them. Once per
    /// store: the cursor is written in the same transaction. Answers how many workouts changed.
    @discardableResult
    public func repairNoPulseReadings(deviceId: String = "activity-file") async throws -> Int {
        try syncWrite { db in
            guard try Int.fetchOne(db, sql: "SELECT value FROM cursors WHERE name = ?", arguments: [Self.noPulseRepairCursor]) == nil else { return 0 }
            let touched = try Row.fetchAll(db, sql: """
                SELECT rowid AS id, startTs, endTs, avgHr, maxHr FROM workout
                WHERE deviceId = ? AND (maxHr = 255 OR avgHr = 255 OR EXISTS (
                    SELECT 1 FROM hrSample h WHERE h.deviceId = workout.deviceId AND h.ts BETWEEN workout.startTs AND workout.endTs AND h.bpm = 255))
                """, arguments: [deviceId])
            // The days they lay in count as changed, or a day scored with a pulse of 255 would pass for up to date.
            let removed = try Int.fetchAll(db, sql: "SELECT ts FROM hrSample WHERE deviceId = ? AND bpm = 255", arguments: [deviceId])
            try db.execute(sql: "DELETE FROM hrSample WHERE deviceId = ? AND bpm = 255", arguments: [deviceId])
            try Self.markAnalysisInputsChanged(db, deviceId: deviceId, timestamps: removed)
            for w in touched {
                let start: Int = w["startTs"], end: Int = w["endTs"], average: Int? = w["avgHr"], highest: Int? = w["maxHr"]
                let left = try Row.fetchOne(db, sql: "SELECT CAST(ROUND(AVG(bpm)) AS INTEGER) AS average, MAX(bpm) AS highest FROM hrSample WHERE deviceId = ? AND ts BETWEEN ? AND ?",
                                            arguments: [deviceId, start, end])
                let leftAverage: Int? = left?["average"], leftHighest: Int? = left?["highest"]
                let newAverage: Int? = leftAverage ?? (average == 255 ? nil : average)
                let newHighest: Int? = leftHighest ?? (highest == 255 ? nil : highest)
                try db.execute(sql: "UPDATE workout SET avgHr = ?, maxHr = ? WHERE rowid = ?", arguments: [newAverage, newHighest, w["id"] as Int64])
            }
            try db.execute(sql: "INSERT INTO cursors (name, value) VALUES (?, 1) ON CONFLICT(name) DO UPDATE SET value = 1", arguments: [Self.noPulseRepairCursor])
            return touched.count
        }
    }
}
