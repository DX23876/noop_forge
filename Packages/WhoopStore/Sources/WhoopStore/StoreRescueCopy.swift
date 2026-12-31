import Foundation
import GRDB

/// Fills a new, empty store from a copy of an old one, table by table, and reads around damaged pages.
///
/// The old file is attached as `old`. A healthy table is copied by one statement. Where SQLite reports damage, the
/// table is read row by row from both ends towards the damage and then in ever smaller stretches in between, so a
/// torn page costs the rows on it and not the table.
///
/// Whatever may meet damage is read through a connection of its own. A read that fails on a damaged page also blocks the
/// transaction it runs in: SQLite refuses its commit, and with it every row already written.
///
/// Analysis migration required: no.
enum StoreRescueCopy {
    /// - Parameter stepwise: build the schema only as far as the old file had come, copy, then run the remaining
    ///   migrations over the copied rows. Otherwise build today's schema first and copy the columns both have.
    static func run(from copy: String, into work: String, stepwise: Bool) throws -> StoreRescueReport {
        var config = Configuration()
        config.foreignKeysEnabled = false   // parents may come after their children; orphans are removed at the end
        config.prepareDatabase { db in
            // The work file is thrown away when anything stops this, so nothing in here has to survive a crash.
            try db.execute(sql: "PRAGMA journal_mode = MEMORY")
            try db.execute(sql: "PRAGMA synchronous = OFF")
            try db.execute(sql: "PRAGMA cache_size = -16000")
            try db.execute(sql: "PRAGMA temp_store = MEMORY")
            try ReusedPages.clear(db)
        }
        let queue = try DatabaseQueue(path: work, configuration: config)
        defer { try? queue.close() }

        // Attached only while something is read: a migration that asks whether a table exists would find the old
        // file's table too.
        let migrator = WhoopStore.makeMigrator()
        let tables: [String]
        var last: String?
        do {
            try attach(copy, to: queue)
            tables = try queue.writeWithoutTransaction { db in try oldTables(db) }
            if stepwise { last = queue.writeWithoutTransaction { db in lastCommonStep(db, migrator) } }
            try detach(from: queue)
        } catch {
            // A file whose list of tables cannot be read gives nothing back.
            guard isDamage(error) else { throw error }
            try? detach(from: queue)
            try migrator.migrate(queue)
            return StoreRescueReport()
        }
        if stepwise {
            guard let last else { throw StoreRescueError.failed("no common step") }
            try migrator.migrate(queue, upTo: last)
        } else {
            try migrator.migrate(queue)
        }
        try attach(copy, to: queue)
        let source = try DatabaseQueue(path: copy)
        defer { try? source.close() }
        // Without a transaction around the reads: each ends by itself, and with it what a damaged page left behind.
        let report = try source.writeWithoutTransaction { old in
            try queue.writeWithoutTransaction { db in try copyAll(db, from: old, tables: tables, exactly: stepwise) }
        }
        try detach(from: queue)
        if stepwise { try migrator.migrate(queue) }
        return report
    }

    private static func attach(_ copy: String, to queue: DatabaseQueue) throws {
        try queue.writeWithoutTransaction { db in
            try db.execute(sql: "ATTACH DATABASE ? AS old", arguments: [copy])
            db.clearSchemaCache()
        }
    }

    private static func detach(from queue: DatabaseQueue) throws {
        try queue.writeWithoutTransaction { db in
            try db.execute(sql: "DETACH DATABASE old")
            db.clearSchemaCache()
        }
    }

    /// A file cut short cannot be attached at all. Filled up with empty pages to the length its own header names,
    /// everything before the cut reads again and only the missing pages count as damaged.
    static func extendToHeaderSize(_ path: String) throws {
        let file = try FileHandle(forUpdating: URL(fileURLWithPath: path))
        defer { try? file.close() }
        guard let header = try file.read(upToCount: 100), header.count == 100 else { return }
        let bytes = [UInt8](header)
        func number(_ at: Int) -> UInt64 {
            var value: UInt64 = 0
            for byte in bytes[at..<(at + 4)] { value = value << 8 | UInt64(byte) }
            return value
        }
        guard bytes.starts(with: Array("SQLite format 3\u{0}".utf8)), number(24) == number(92) else { return }
        let stated = Int(bytes[16]) << 8 | Int(bytes[17])
        let pageSize: UInt64 = stated == 1 ? 65_536 : UInt64(stated)
        guard pageSize >= 512, pageSize & (pageSize - 1) == 0 else { return }
        let whole = number(28) * pageSize
        let present = try file.seekToEnd()
        // A header that names many times the bytes there are is damaged itself.
        guard present < whole, whole < max(present, 1_048_576) * 64 else { return }
        try file.truncate(atOffset: whole)
    }

    // MARK: - The schema

    private static func oldTables(_ db: Database) throws -> [String] {
        try String.fetchAll(db, sql: "SELECT name FROM old.sqlite_master WHERE type = 'table' ORDER BY rowid")
            .filter { !$0.hasPrefix("sqlite_") && !["grdb_migrations", "room_master_table", "android_metadata"].contains($0) }
    }

    /// The last migration of the old file when it had run all of ours up to there, else nil: with a gap in
    /// between, its tables hold columns a schema built up to that point does not have.
    private static func lastCommonStep(_ db: Database, _ migrator: DatabaseMigrator) -> String? {
        guard let rows = try? String.fetchAll(db, sql: "SELECT identifier FROM old.grdb_migrations") else { return nil }
        var applied = Set(rows)
        for pair in UpstreamMigrationBridge.equivalents where applied.contains(pair.upstream) { applied.insert(pair.fork) }
        let all = migrator.migrations
        let prefix = all.prefix { applied.contains($0) }
        guard let last = prefix.last, !all.dropFirst(prefix.count).contains(where: { applied.contains($0) }) else { return nil }
        return last
    }

    private static func columns(_ db: Database, _ schema: String, _ table: String) throws -> [String] {
        try String.fetchAll(db, sql: "SELECT name FROM pragma_table_info(?, ?)", arguments: [table, schema])
    }

    // MARK: - All tables

    /// - Parameter exactly: refuse a file with tables or columns the schema built so far lacks. Its record of steps
    ///   does not tell the truth then, and today's schema has more places for its rows.
    private static func copyAll(_ db: Database, from old: Database, tables: [String], exactly: Bool) throws -> StoreRescueReport {
        var report = StoreRescueReport()
        // Triggers count, log and refuse rows; the rows they made are copied too, so none may fire here.
        let triggers = try Row.fetchAll(db, sql: "SELECT name, sql FROM main.sqlite_master WHERE type = 'trigger'")
            .map { (name: $0["name"] as String, sql: $0["sql"] as String) }
        for trigger in triggers { try db.execute(sql: "DROP TRIGGER main.\(trigger.name.quotedDatabaseIdentifier)") }

        let ours = Set(try String.fetchAll(db, sql: "SELECT name FROM main.sqlite_master WHERE type = 'table'"))
        if exactly {
            for table in tables {
                let theirs = (try? columns(old, "main", table)) ?? []
                guard ours.contains(table), Set(theirs).isSubset(of: try columns(db, "main", table)) else {
                    throw StoreRescueError.failed("more in the file than its steps say")
                }
            }
        }
        for table in tables {
            guard ours.contains(table) else {
                report.unknown[table] = count(old, table) ?? -1
                continue
            }
            try copyTable(db, from: old, table, into: &report)
        }
        try carryUpstreamMarks(db, from: old)
        try removeOrphans(db, tables: tables.filter(ours.contains), from: &report)
        try repairCounters(db, report: report)
        for trigger in triggers { try db.execute(sql: trigger.sql) }
        report.unknown = report.unknown.filter { $0.value != 0 }
        return report
    }

    /// A store that came from upstream NOOP says so by upstream's own migration names; days scored there are treated
    /// differently (`openedFromUpstreamMigrations`). Names of a newer version are left behind: it would skip them.
    private static func carryUpstreamMarks(_ db: Database, from old: Database) throws {
        let applied = (try? String.fetchSet(old, sql: "SELECT identifier FROM grdb_migrations")) ?? []
        for name in UpstreamMigrationBridge.upstreamOnly where applied.contains(name) {
            try db.execute(sql: "INSERT OR IGNORE INTO main.grdb_migrations (identifier) VALUES (?)", arguments: [name])
        }
    }

    private static func count(_ db: Database, _ table: String) -> Int? {
        try? Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table.quotedDatabaseIdentifier)")
    }

    private static func copyTable(_ db: Database, from old: Database, _ table: String, into report: inout StoreRescueReport) throws {
        let name = table.quotedDatabaseIdentifier
        let theirs: Set<String>
        do { theirs = Set(try columns(old, "main", table)) } catch {
            guard isDamage(error) else { throw error }
            report.unreadable.append(table)
            return
        }
        let ours = try columns(db, "main", table)
        let shared = ours.filter(theirs.contains)
        report.unknownColumns += theirs.subtracting(ours).sorted().map { "\(table).\($0)" }
        guard !shared.isEmpty else { return }
        // Rows a migration puts into a new store give way to the old file's, but only when that can be read.
        let readable = (try? Row.fetchOne(old, sql: "SELECT 1 FROM \(name) LIMIT 1")) != nil
        let list = shared.map(\.quotedDatabaseIdentifier).joined(separator: ", ")
        do {
            // The table's own order, never an index: an index can be damaged beside a whole table.
            // In a transaction of its own: stopped by damage, the rows it had written go again before the slow way.
            var copied = 0
            try db.inTransaction(.deferred) {
                if readable { try db.execute(sql: "DELETE FROM main.\(name)") }
                try db.execute(sql: "INSERT OR IGNORE INTO main.\(name) (\(list)) SELECT \(list) FROM old.\(name) NOT INDEXED")
                copied = db.changesCount
                return .commit
            }
            report.carried[table] = copied
            // Rows a rule of today's schema refuses are left out by the statement; the count says how many.
            if let held = count(old, table), held > copied { report.left[table] = held - copied }
        } catch {
            guard isDamage(error) else { throw error }
            var saved = 0
            try db.inTransaction(.deferred) {
                if readable { try db.execute(sql: "DELETE FROM main.\(name)") }
                saved = try Salvage(table: table, columns: shared, hasRowid: hasRowid(old, table), old: old).run(db)
                return .commit
            }
            report.carried[table] = saved
            report.unreadable.append(table)
        }
    }

    /// Damage to go around. A full volume or anything else ends the rescue instead.
    static func isDamage(_ error: Error) -> Bool {
        guard let code = (error as? DatabaseError)?.resultCode else { return false }
        return code == .SQLITE_CORRUPT || code == .SQLITE_NOTADB
    }

    private static func hasRowid(_ db: Database, _ table: String) -> Bool {
        let sql = try? String.fetchOne(db, sql: "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
                                       arguments: [table])
        let words = (sql ?? "").uppercased().split(whereSeparator: { $0.isWhitespace || $0 == ")" })
        return !words.suffix(2).elementsEqual(["WITHOUT", "ROWID"])
    }

    // MARK: - Afterwards

    /// Removes rows whose parent row was lost (the sets of an unreadable workout): the store enforces those links
    /// and a later migration would fail on them.
    private static func removeOrphans(_ db: Database, tables: [String], from report: inout StoreRescueReport) throws {
        var links: [(table: String, sql: String)] = []
        for table in tables {
            for key in try db.foreignKeys(on: table, in: "main") {
                guard try db.tableExists(key.destinationTable, in: "main") else { continue }
                let child = table.quotedDatabaseIdentifier
                let parent = key.destinationTable.quotedDatabaseIdentifier
                let filled = key.mapping.map { "c.\($0.origin.quotedDatabaseIdentifier) IS NOT NULL" }
                let match = key.mapping.map { "p.\($0.destination.quotedDatabaseIdentifier) = c.\($0.origin.quotedDatabaseIdentifier)" }
                links.append((table, """
                    DELETE FROM main.\(child) AS c WHERE \(filled.joined(separator: " AND "))
                    AND NOT EXISTS (SELECT 1 FROM main.\(parent) AS p WHERE \(match.joined(separator: " AND ")))
                    """))
            }
        }
        // A removed row can be a parent itself; the links are few levels deep.
        var removed = 1
        while removed > 0 {
            removed = 0
            for link in links {
                try db.execute(sql: link.sql)
                let gone = db.changesCount
                guard gone > 0 else { continue }
                removed += gone
                report.carried[link.table, default: 0] -= gone
                report.left[link.table, default: 0] += gone
            }
        }
    }

    /// The insert counters of the raw streams must not lie below the rows there are: change marks and the push of
    /// raw rows read them. Rebuilt for a stream whose old counter is missing or too low.
    private static func repairCounters(_ db: Database, report: StoreRescueReport) throws {
        let counter = CompactSampleLayout.counterTable
        guard try db.tableExists(counter, in: "main") else { return }
        let bucketsLost = report.unreadable.contains(CompactSampleLayout.bucketTable)
        for table in CompactSampleLayout.tables {
            guard try db.tableExists(table, in: "main") else { continue }
            let rows = report.carried[table] ?? 0
            let held = try Int.fetchOne(db, sql: "SELECT inserted FROM main.\(counter) WHERE tableName = ?", arguments: [table])
            let pushed = CompactSampleLayout.pushedTables.contains(table)
            if let held, held >= rows, !(pushed && bucketsLost) { continue }
            try db.execute(sql: "INSERT OR REPLACE INTO main.\(counter) (tableName, inserted) VALUES (?, ?)",
                           arguments: [table, max(held ?? 0, rows)])
            guard pushed, try db.tableExists(CompactSampleLayout.bucketTable, in: "main") else { continue }
            try db.execute(sql: "DELETE FROM main.\(CompactSampleLayout.bucketTable) WHERE tableName = ?", arguments: [table])
            // One bucket per stretch of time, all as new as the counter: the push sends them once more.
            try db.execute(sql: """
                INSERT INTO main.\(CompactSampleLayout.bucketTable) (tableName, deviceId, bucket, seq)
                SELECT ?, deviceId, ts >> \(CompactSampleLayout.bucketShift), ? FROM main.\(table) GROUP BY 2, 3
                """, arguments: [table, max(held ?? 0, rows)])
        }
    }
}

/// Reads one damaged table around its damage.
private struct Salvage {
    let table: String
    let columns: [String]
    let hasRowid: Bool
    /// The damaged file, read through its own connection.
    let old: Database

    private var name: String { table.quotedDatabaseIdentifier }
    private var list: String { columns.map(\.quotedDatabaseIdentifier).joined(separator: ", ") }

    /// One stretch of the table in the order of `key`, with an optional fixed device in front of it.
    private struct Line {
        let key: String
        let device: String?
        /// Whether one key value can hold several rows, which a stop in between would cut apart.
        let repeats: Bool
    }

    private struct Scan {
        /// The last key read, nil when none was.
        var last: Int64?
        var finished: Bool
    }

    /// Returns how many rows came over.
    func run(_ db: Database) throws -> Int {
        let before = db.totalChangesCount
        try readAround(db)
        return db.totalChangesCount - before
    }

    private func readAround(_ db: Database) throws {
        if hasRowid {
            try walk(db, Line(key: "rowid", device: nil, repeats: false), within: nil)
        } else if columns.contains("deviceId"), columns.contains("ts") {
            let later = Int64(Date().timeIntervalSince1970) + 86_400
            for device in try devices() {
                // No strap wrote anything before 2015.
                try walk(db, Line(key: "ts", device: device, repeats: true), within: 1_420_070_400...later)
            }
        } else {
            // A small table with a key of words: from both ends, as far as it reads.
            let key = try db.primaryKey(table, in: "main").columns.map(\.quotedDatabaseIdentifier)
            for direction in ["ASC", "DESC"] {
                let order = key.map { "\($0) \(direction)" }.joined(separator: ", ")
                _ = try insert(db, "SELECT NULL, \(list) FROM \(name) NOT INDEXED ORDER BY \(order)", [])
            }
        }
    }

    /// The devices whose rows to look for: those the table still names, and those the registry knows.
    private func devices() throws -> [String] {
        var found: Set<String> = []
        var after = ""
        while true {
            do {
                let next = try String.fetchOne(old, sql: """
                    SELECT deviceId FROM \(name) NOT INDEXED WHERE deviceId > ? ORDER BY deviceId LIMIT 1
                    """, arguments: [after])
                guard let next else { break }
                found.insert(next)
                after = next
            } catch {
                guard StoreRescueCopy.isDamage(error) else { throw error }
                break
            }
        }
        for source in ["pairedDevice", "device"] {
            do {
                found.formUnion(try String.fetchAll(old, sql: "SELECT id FROM \(source)"))
            } catch let error as DatabaseError where error.resultCode == .SQLITE_FULL {
                throw error
            } catch {
                continue   // the table is missing or damaged itself
            }
        }
        return found.sorted()
    }

    /// Both ends first, then the gap between them in 64 parts, and once more for each part that is damaged.
    private func walk(_ db: Database, _ line: Line, within bounds: ClosedRange<Int64>?) throws {
        let up = try scan(db, line, nil, descending: false)
        if up.finished { return }
        let down = try scan(db, line, nil, descending: true)
        if down.finished { return }
        let low = after(up, line) ?? bounds?.lowerBound ?? 1
        // Without a readable end, far enough for the largest table there is.
        let high = before(down, line) ?? bounds?.upperBound ?? (low + 50_000_000)
        guard low <= high else { return }
        try search(db, line, low...high, depth: 0)
    }

    /// Where to go on after a scan that stopped: at the key it read last when that can hold more rows, else behind it.
    private func after(_ scan: Scan, _ line: Line) -> Int64? { scan.last.map { line.repeats ? $0 : $0 + 1 } }
    private func before(_ scan: Scan, _ line: Line) -> Int64? { scan.last.map { line.repeats ? $0 : $0 - 1 } }

    private func search(_ db: Database, _ line: Line, _ range: ClosedRange<Int64>, depth: Int) throws {
        let width = max(1, (range.upperBound - range.lowerBound) / 64 + 1)
        var start = range.lowerBound
        while start <= range.upperBound {
            let part = start...min(range.upperBound, start + width - 1)
            start += width
            let up = try scan(db, line, part, descending: false)
            if up.finished { continue }
            let down = try scan(db, line, part, descending: true)
            if down.finished || width == 1 || depth >= 1 { continue }
            let low = after(up, line) ?? part.lowerBound
            let high = before(down, line) ?? part.upperBound
            if low < high { try search(db, line, low...high, depth: depth + 1) }
        }
    }

    private func scan(_ db: Database, _ line: Line, _ range: ClosedRange<Int64>?, descending: Bool) throws -> Scan {
        var rules: [String] = []
        var arguments: [DatabaseValue] = []
        if let device = line.device {
            rules.append("deviceId = ?")
            arguments.append(device.databaseValue)
        }
        if let range {
            rules.append("\(line.key) BETWEEN ? AND ?")
            arguments += [range.lowerBound.databaseValue, range.upperBound.databaseValue]
        }
        let filter = rules.isEmpty ? "" : "WHERE " + rules.joined(separator: " AND ")
        return try insert(db, """
            SELECT \(line.key), \(list) FROM \(name) NOT INDEXED \(filter)
            ORDER BY \(line.key) \(descending ? "DESC" : "ASC")
            """, arguments)
    }

    /// Copies the rows of `sql` one by one until it ends or meets damage; its first column is the key.
    private func insert(_ db: Database, _ sql: String, _ arguments: [DatabaseValue]) throws -> Scan {
        let marks = columns.map { _ in "?" }.joined(separator: ", ")
        let write = try db.cachedStatement(sql: "INSERT OR IGNORE INTO main.\(name) (\(list)) VALUES (\(marks))")
        var last: Int64?
        do {
            let rows = try Row.fetchCursor(old, sql: sql, arguments: StatementArguments(arguments))
            while let row = try rows.next() {
                var values: [DatabaseValue] = []
                values.reserveCapacity(columns.count)
                for index in 1...columns.count { values.append(row[index] as DatabaseValue) }
                try write.execute(arguments: StatementArguments(values))
                last = row[0]
            }
            return Scan(last: last, finished: true)
        } catch {
            guard StoreRescueCopy.isDamage(error) else { throw error }
            return Scan(last: last, finished: false)
        }
    }
}
