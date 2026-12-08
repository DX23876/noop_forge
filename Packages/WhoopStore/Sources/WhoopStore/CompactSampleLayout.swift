import Foundation
import GRDB

/// The compact storage layout for the per-second raw streams that no reader addresses by rowid.
///
/// Every raw stream table is keyed `(deviceId, ts)`. Declared as an ordinary rowid table, SQLite stores
/// that key twice: once in the table (beside a hidden rowid) and once more in the `sqlite_autoindex_…`
/// it builds to enforce the PRIMARY KEY. On a 5.3 GB store from a WHOOP MG (2026-11-28) each of those
/// autoindexes was 264 to 422 MB, about 2 GB in all, and raw strap history is never pruned. A
/// `WITHOUT ROWID` table is stored in the order of its PRIMARY KEY, so the key index IS the table: the
/// autoindex and the rowid go away, `ON CONFLICT(deviceId, ts) DO NOTHING` / `INSERT OR IGNORE` dedupe
/// exactly as before (same key, same conflict target) and a range read over `(deviceId, ts)` is one
/// B-tree walk instead of an index walk plus a table lookup per row.
///
/// Only the tables listed here are converted. `hrSample`, `rrInterval`, `gravitySample`,
/// `skinTempSample`, `respSample`, `spo2Sample`, `event` and `battery` stay rowid tables on purpose:
/// Android's self-hosted push (#1314) pages them by `rowid` and sends that rowid to the receiver as its
/// cursor, and a `WITHOUT ROWID` table has no rowid. Converting them is a push protocol change first.
///
/// What a rowid used to answer for the converted tables — "were rows inserted since I last looked"
/// (`analysisFingerprint`) and "about how many rows" (`storageRowEstimates`) — is answered by
/// `rawStreamCounter`: one row per converted table, seeded with the table's old highest rowid in the
/// same transaction that converts it (so the persisted fingerprint does not move across the
/// migration), and raised by an `AFTER INSERT` trigger. A trigger rather than the writers: Swift's
/// `StreamStore`, Android's generated `CoreWhoopDao` (SQL through `CoreSql`), Room adoption and the
/// importers all insert here, and a counter the schema keeps cannot be forgotten by a new writer. An
/// ignored duplicate inserts no row, so it fires nothing, exactly as it never raised `MAX(rowid)`.
/// Storage layout only: no stored or derived value changes. Analysis migration required: no.
enum CompactSampleLayout {
    /// The converted tables, in the order their migrations run: smallest first, so the pages each one
    /// frees are there for the next one to reuse and the file grows by as little as possible.
    static let tables = ["ppgHrSample", "v18AuxSample", "sleepStateSample", "stepSample"]

    /// The insert counter table. Its own `WITHOUT ROWID` so it is one tiny B-tree.
    static let counterTable = "rawStreamCounter"

    /// Name of the counting trigger on `table`.
    static func triggerName(_ table: String) -> String { "\(counterTable)_\(table)" }

    /// SQL for the monotonic insert frontier of `table`: the counter for a converted table, the highest
    /// rowid for any other. The one place both `analysisFingerprint` and the storage estimates read it.
    static func frontierSQL(_ table: String) -> String {
        if tables.contains(table) {
            return "(SELECT COALESCE(MAX(inserted), 0) FROM \(counterTable) WHERE tableName = '\(table)')"
        }
        return "(SELECT COALESCE(MAX(rowid), 0) FROM \(table))"
    }

    /// Whether `table` is declared `WITHOUT ROWID`, read from its stored DDL (works on every SQLite the
    /// core links, unlike `PRAGMA table_list`, which needs 3.37).
    static func isWithoutRowid(_ db: Database, table: String) throws -> Bool {
        guard let sql = try String.fetchOne(db, sql: "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
                                            arguments: [table]) else { return false }
        let words = sql.uppercased().split(whereSeparator: { $0.isWhitespace || $0 == ")" })
        return words.suffix(2).elementsEqual(["WITHOUT", "ROWID"])
    }

    /// One table's migration: seed its counter, rebuild it `WITHOUT ROWID`, install the counting trigger.
    /// Runs inside the migration's transaction, so an interrupted run (the app killed, the phone out of
    /// space) leaves the table exactly as it was and the next launch does it again from the start.
    /// Idempotent: a table that is already compact is only re-seeded from its row count.
    static func migrate(_ db: Database, table: String) throws {
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS \(counterTable) (
              tableName TEXT NOT NULL PRIMARY KEY,
              inserted INTEGER NOT NULL
            ) WITHOUT ROWID
            """)
        guard try db.tableExists(table) else { return }
        let compact = try isWithoutRowid(db, table: table)
        // The value `MAX(rowid)` gave until now, so `analysisFingerprint` reads the same string before
        // and after and the migration triggers no recompute of its own.
        let frontier = try Int.fetchOne(db, sql: compact ? "SELECT COUNT(*) FROM \(table)"
                                                         : "SELECT COALESCE(MAX(rowid), 0) FROM \(table)") ?? 0
        try db.execute(sql: "INSERT OR REPLACE INTO \(counterTable) (tableName, inserted) VALUES (?, ?)",
                       arguments: [table, frontier])
        if !compact { try rebuildWithoutRowid(db, table: table) }
        try db.execute(sql: "DROP TRIGGER IF EXISTS \(triggerName(table))")
        try db.execute(sql: """
            CREATE TRIGGER \(triggerName(table)) AFTER INSERT ON \(table)
            BEGIN
              UPDATE \(counterTable) SET inserted = inserted + 1 WHERE tableName = '\(table)';
            END
            """)
    }

    /// Copies `table` into a `WITHOUT ROWID` twin with the same columns (names, declared types, NOT NULL,
    /// defaults, read from the live schema so a column added by any migration comes along) and the same
    /// PRIMARY KEY, then swaps it in. Rows are copied in key order, which packs the new B-tree's pages.
    /// A table whose key is not `(deviceId, ts)` is left alone: the layout is only proven for that shape.
    static func rebuildWithoutRowid(_ db: Database, table: String) throws {
        let key = try db.primaryKey(table).columns
        guard key == ["deviceId", "ts"] else { return }
        let columns = try Row.fetchAll(db, sql: "SELECT name, type, \"notnull\" AS required, dflt_value AS dflt FROM pragma_table_info(?) ORDER BY cid",
                                       arguments: [table])
        guard !columns.isEmpty else { return }
        let definitions = columns.map { row -> String in
            let name: String = row["name"]
            let type: String = row["type"]
            var definition = "\"\(name)\" \(type)"
            if (row["required"] as Int) != 0 { definition += " NOT NULL" }
            if let dflt: String = row["dflt"] { definition += " DEFAULT \(dflt)" }
            return definition
        }
        let names = columns.map { "\"\($0["name"] as String)\"" }.joined(separator: ", ")
        // Explicit indexes and triggers die with the old table; keep their DDL to recreate them.
        let dependents = try String.fetchAll(db, sql: """
            SELECT sql FROM sqlite_master
            WHERE tbl_name = ? AND type IN ('index', 'trigger') AND sql IS NOT NULL
            ORDER BY type = 'trigger', name
            """, arguments: [table])
        let staging = "\(table)_compact"
        try db.execute(sql: "DROP TABLE IF EXISTS \(staging)")
        try db.execute(sql: """
            CREATE TABLE \(staging) (\(definitions.joined(separator: ", ")), PRIMARY KEY ("deviceId", "ts")) WITHOUT ROWID
            """)
        try db.execute(sql: "INSERT INTO \(staging) (\(names)) SELECT \(names) FROM \(table) ORDER BY \"deviceId\", \"ts\"")
        try db.execute(sql: "DROP TABLE \(table)")
        try db.execute(sql: "ALTER TABLE \(staging) RENAME TO \(table)")
        for sql in dependents { try db.execute(sql: sql) }
    }
}
