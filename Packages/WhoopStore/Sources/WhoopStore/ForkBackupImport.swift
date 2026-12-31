import Foundation
import GRDB

/// Adds what a fork's backup holds and this store does not have, for somebody who changes from that app to this one.
///
/// This is an import, not a restore. The store stays as it is and only receives rows:
///
/// - The backup is a staged copy, attached and only ever read. It is recognised by its tables (`ForkBackupTables.marks`).
/// - Everything happens in one transaction. An error leaves the store exactly as it was.
/// - A value that is here stays, whether it was measured, imported or entered. Where a kind has one value per day or
///   per moment (a journal answer, a weigh-in, a night), the stored one wins and the backup's is counted as already
///   here. Importing the same file again therefore adds nothing.
/// - One exception, decided by the owner: a night here that nobody corrected takes over the bed and wake time the wearer
///   corrected in the other app (`takeOver`). A night corrected here always stays.
/// - An entry the wearer deleted here (`RemovedEntry`) stays away, unless the backup's was made or changed after that.
/// - What the other app computed itself (its `-noop` rows) stays out: this app scores the days again from the raw
///   readings. A night whose times the wearer corrected is an input and comes along.
/// - Data that app had taken from this one carries ids that say so. It is recognised here instead of coming back twice.
/// - A table, column or source this build does not know is left out and counted by name.
///
/// Days that received raw readings, corrected nights or workouts are marked through `markAnalysisInputsChanged`, the
/// mark every other writer of raw data sets, so the daily analysis scores them again and reuses the rest. They can lie
/// further back than the daily pass looks, so the first of them is kept in `importedDaysCursor`; the pass that already
/// scores filled-in older strap days (`OlderStrapRecords.toScore` in StrandCore) reads it and reaches back that far.
/// Analysis migration required: no.
extension WhoopStore {
    /// The first moment from which imported days still wait for a pass, in unix seconds. Removed once one stored them.
    public static let importedDaysCursor = "import:scoreFrom"
    /// Counts the imports that added days to score. A second import can leave the earliest day as it was, so a pass
    /// that began before it only knows from this that there is more to do.
    public static let importedDaysRunCursor = "import:scoreRun"

    /// Forgets the waiting imported days once a pass stored them, unless another import came while it ran.
    public func noteImportedDaysScored(from: Int, run: Int) async throws {
        try syncWrite { db in
            try db.execute(sql: """
                DELETE FROM cursors WHERE name = ?1 AND value = ?2
                    AND COALESCE((SELECT value FROM cursors WHERE name = ?3), 0) = ?4
                """, arguments: [Self.importedDaysCursor, from, Self.importedDaysRunCursor, run])
        }
    }

    public struct ForkBackupOptions: Sendable {
        /// Nights and detected workouts the wearer deleted here, as the iPhone keeps them outside the store. They do
        /// not come back with an import, nor do the ones in this store's own tables of deleted entries (Android).
        public var deletedNights: [Range<Int>]
        public var deletedWorkouts: [Range<Int>]
        /// Day-log items the backup's settings name as medicines, beside the known ones.
        public var medicineItems: Set<String>
        public var now: Date
        /// The behaviour a journal question stands for, as StrandCore's wording table and the wearer's own sorting have
        /// it; nil for a question nobody sorted. An answer deleted in the journal is known by its behaviour, the
        /// backup's by its question.
        public var behaviour: @Sendable (String) -> String?

        public init(deletedNights: [Range<Int>] = [], deletedWorkouts: [Range<Int>] = [],
                    medicineItems: Set<String> = [], now: Date = Date(),
                    behaviour: @escaping @Sendable (String) -> String? = { _ in nil }) {
            self.behaviour = behaviour
            self.deletedNights = deletedNights
            self.deletedWorkouts = deletedWorkouts
            self.medicineItems = medicineItems
            self.now = now
        }
    }

    /// Whether the database at `path` is a fork's store this import reads, by its tables. Throws the reason otherwise.
    /// Opens the database for writing, so `path` is a copy of the caller's (`namesForkBackup` first tells whether one is
    /// worth making).
    public static func checkForkBackup(at path: String) throws {
        let tables: [String: Set<String>]
        do {
            let queue = try DatabaseQueue(path: path)
            defer { try? queue.close() }
            tables = try queue.read { db in
                var out: [String: Set<String>] = [:]
                for name in try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
                where ForkBackupTables.marks[name] != nil || ForkBackupTables.ownMarks.contains(name) {
                    out[name] = Set(try db.columns(in: name).map(\.name))
                }
                return out
            }
        } catch { throw ForkBackupError.unreadable }
        try recognise(tables)
    }

    /// Whether a database with these tables can be a fork's backup at all, from their names alone.
    public static func namesForkBackup(_ tables: Set<String>) -> Bool {
        ForkBackupTables.ownMarks.isDisjoint(with: tables) && tables.isSuperset(of: ForkBackupTables.marks.keys)
    }

    private static func recognise(_ tables: [String: Set<String>]) throws {
        guard ForkBackupTables.ownMarks.isDisjoint(with: tables.keys) else { throw ForkBackupError.ownBackup }
        guard ForkBackupTables.marks.allSatisfy({ $0.value.isSubset(of: tables[$0.key] ?? []) }) else {
            throw ForkBackupError.notRecognised
        }
    }

    /// Adds the backup at `stagedPath`, a copy the caller made and removes afterwards, to this store.
    public func importForkBackup(stagedPath: String, options: ForkBackupOptions = .init()) async throws -> ForkBackupReport {
        try addForkBackup(stagedPath: stagedPath, options: options, keep: true)
    }

    /// What `importForkBackup` would do, from the same run, whose transaction is rolled back. Only the strap readings are not
    /// written on the way: they are counted as they stand in the backup (`rawSamples` in `added`), so some may be here already.
    public func previewForkBackup(stagedPath: String, options: ForkBackupOptions = .init()) async throws -> ForkBackupReport {
        try addForkBackup(stagedPath: stagedPath, options: options, keep: false)
    }

    /// The synchronous body: a plain function, so every database call below is GRDB's synchronous one.
    private func addForkBackup(stagedPath: String, options: ForkBackupOptions, keep: Bool) throws -> ForkBackupReport {
        try Self.checkForkBackup(at: stagedPath)
        guard DatabaseIntegrity.quickCheckFailure(atPath: stagedPath) == nil else { throw ForkBackupError.unreadable }
        // A backup keeps the WAL mark in its header without its side files, and a write-ahead log beside the copy would
        // be a write to it. In rollback mode the attached copy is only read.
        do {
            let queue = try DatabaseQueue(path: stagedPath)
            try queue.writeWithoutTransaction { db in _ = try String.fetchOne(db, sql: "PRAGMA journal_mode = DELETE") }
            try queue.close()
        } catch { throw ForkBackupError.unreadable }
        // SQLite opens a file it may not write read-only, the attached one included.
        try? FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: stagedPath)

        let size = ((try? FileManager.default.attributesOfItem(atPath: stagedPath))?[.size] as? NSNumber)?.int64Value ?? 0
        let report = try dbWriter.writeWithoutTransaction { db -> ForkBackupReport in
            // One transaction keeps every new page in the write-ahead log until it ends, and then in the store as well.
            if keep, let free = CompactSampleLayout.freeBytes(db), free < size * 2 + 50_000_000 { throw ForkBackupError.notEnoughSpace }
            try db.execute(sql: "ATTACH DATABASE ? AS fork", arguments: [stagedPath])
            defer { try? db.execute(sql: "DETACH DATABASE fork") }
            var report = ForkBackupReport()
            try db.inTransaction(.immediate) {
                var merge = try ForkBackupMerge(db: db, store: self, options: options)
                merge.countsReadingsOnly = !keep
                try merge.run()
                report = merge.report
                return keep ? .commit : .rollback
            }
            return report
        }
        if let pool = dbWriter as? DatabasePool, keep, report.changedAnything {
            // The import is committed; a log that stays large costs space, not correctness.
            _ = try? pool.writeWithoutTransaction { db in try db.checkpoint(.truncate) }
        }
        return report
    }
}

/// One run of the import, inside its transaction.
private struct ForkBackupMerge {
    typealias Tables = ForkBackupTables
    let db: Database
    let store: WhoopStore
    let options: WhoopStore.ForkBackupOptions
    let now: Int
    /// Times before 2010 or more than a day ahead come from a clock that was never set.
    let possible: ClosedRange<Int>
    let foreign: [String: Set<String>]
    let own: Set<String>
    let ownActive: String
    let foreignActive: String?
    let registered: Set<String>
    /// Workouts this store had before the import, by start.
    let ownStarts: [Int]
    let deletedNights: [Range<Int>], deletedWorkouts: [Range<Int>]

    var report = ForkBackupReport()
    /// For a preview: gigabytes of readings are counted instead of written.
    var countsReadingsOnly = false
    /// Moments whose days have to be scored again, by the id they are stored under.
    var touched: [String: Set<Int>] = [:]
    var usedSources: Set<String> = []
    /// Journal answers deleted here, by day and what they were about, with the time of the deletion.
    var removedAnswers: [AnswerKey: Int] = [:]

    init(db: Database, store: WhoopStore, options: WhoopStore.ForkBackupOptions) throws {
        self.db = db
        self.store = store
        self.options = options
        now = Int(options.now.timeIntervalSince1970)
        possible = 1_262_304_000...(now + 86_400)
        var tables: [String: Set<String>] = [:]
        for name in try String.fetchAll(db, sql: "SELECT name FROM fork.sqlite_master WHERE type = 'table'") {
            tables[name] = Set(try String.fetchAll(db, sql: "SELECT name FROM pragma_table_info(?, 'fork')", arguments: [name]))
        }
        foreign = tables
        let ownTables = Set(try String.fetchAll(db, sql: "SELECT name FROM main.sqlite_master WHERE type = 'table'"))
        own = ownTables
        ownActive = try String.fetchOne(db, sql: """
            SELECT id FROM main.pairedDevice WHERE status = 'active' LIMIT 1
            """) ?? WhoopRowFold.canonicalId
        let registry = tables["pairedDevice"]?.isSuperset(of: ["id", "status"]) == true
        registered = registry ? Set(try String.fetchAll(db, sql: "SELECT id FROM fork.pairedDevice")) : []
        foreignActive = registry
            ? try String.fetchOne(db, sql: "SELECT id FROM fork.pairedDevice WHERE status = 'active' LIMIT 1") : nil
        ownStarts = try Int.fetchAll(db, sql: """
            SELECT startTs FROM main.workout UNION SELECT startTs FROM main.hevyWorkout
            UNION SELECT startedAtTs FROM main.trainingWorkoutNative ORDER BY 1
            """)
        func deleted(_ table: String) throws -> [Range<Int>] {
            guard ownTables.contains(table) else { return [] }
            return try Row.fetchAll(db, sql: "SELECT startTs, endTs FROM main.\"\(table)\" WHERE endTs > startTs")
                .map { ($0["startTs"] as Int)..<($0["endTs"] as Int) }
        }
        deletedNights = try options.deletedNights + deleted("dismissedSleep")
        deletedWorkouts = try options.deletedWorkouts + deleted("dismissedWorkout")
    }

    mutating func run() throws {
        for stream in Tables.streams where foreign[stream.table] != nil { try readings(stream) }
        try nights()
        let strength = try strengthSessions()
        try workouts(strength: strength)
        try workoutRatings()
        try days()
        try food()
        try body()
        try labValues()
        try dayLog()
        try ecg()
        try registerDevices()
        try countTheRest()
        try markForScoring()
    }

    // MARK: columns and sources

    private func columns(_ schema: String, _ table: String) throws -> [(name: String, required: Bool)] {
        try Row.fetchAll(db, sql: "SELECT name, \"notnull\" AS must, dflt_value AS preset FROM pragma_table_info(?, ?)",
                         arguments: [table, schema]).map {
            (name: $0["name"], required: ($0["must"] as Int?) == 1 && ($0["preset"] as DatabaseValue).isNull)
        }
    }

    /// The columns both tables have. Nil when this store requires one the backup lacks: such a row would need a
    /// made-up value. `synced` is the other install's own bookkeeping.
    private mutating func sharedColumns(_ table: String) throws -> [String]? {
        guard let theirs = foreign[table], own.contains(table) else { return nil }
        let ours = try columns("main", table)
        guard ours.allSatisfy({ !$0.required || theirs.contains($0.name) }) else {
            report.unknownTables[table] = try rowCount(table)
            return nil
        }
        return ours.map(\.name).filter { theirs.contains($0) && $0 != "synced" }
    }

    private func rowCount(_ table: String) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fork.\"\(table)\"") ?? 0
    }

    /// The sources of a table by skipping through its key, one lookup each.
    private func sources(_ table: String) throws -> [String] {
        var found: [String] = []
        var after = ""
        while let next = try String.fetchOne(db, sql: "SELECT MIN(deviceId) FROM fork.\"\(table)\" WHERE deviceId > ?",
                                             arguments: [after]) {
            found.append(next)
            after = next
        }
        // The WHOOP's own id first: its rows win over an older id that folds into it.
        return found.sorted { ($0 != WhoopRowFold.canonicalId ? 1 : 0, $0) < ($1 != WhoopRowFold.canonicalId ? 1 : 0, $1) }
    }

    private func isComputed(_ source: String) -> Bool { source.hasSuffix(Tables.computedSuffix) }

    private func isKnown(_ source: String) -> Bool {
        Tables.isWhoop(source) || Tables.knownSources.contains(source) || registered.contains(source)
    }

    private func quoted(_ names: [String], prefix: String = "") -> String {
        names.map { "\(prefix)\"\($0)\"" }.joined(separator: ", ")
    }

    private mutating func touch(_ source: String, _ moments: Int...) {
        for moment in moments {
            touched[source, default: []].insert(moment)
            report.scoreFrom = min(report.scoreFrom ?? moment, moment)
        }
    }

    // MARK: raw readings

    /// One stream, a UTC day at a time, so neither SQLite nor this app ever holds more than a day of it.
    private mutating func readings(_ stream: Tables.Stream) throws {
        guard let shared = try sharedColumns(stream.table) else { return }
        let columns = shared.filter { $0 != "deviceId" }
        let table = stream.table
        if stream.wholeMinutes {
            try db.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS forkOwnMinute (minute INTEGER PRIMARY KEY)")
        }
        for source in try sources(table) where !isComputed(source) {
            let all = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fork.\"\(table)\" WHERE deviceId = ?",
                                       arguments: [source]) ?? 0
            guard isKnown(source) else { report.unknownSources[source, default: 0] += all; continue }
            let target = Tables.target(source)
            if countsReadingsOnly { report.count(.rawSamples, added: all, of: all); continue }
            var room = Int.max
            if let limit = stream.limit {
                room = max(0, limit - (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM main.\"\(table)\" WHERE deviceId = ?",
                                                        arguments: [target]) ?? 0))
            }
            let insert = """
                INSERT OR IGNORE INTO main."\(table)" (deviceId, \(quoted(columns)))
                SELECT ?, \(quoted(columns, prefix: "r.")) FROM fork."\(table)" r
                WHERE r.deviceId = ? AND r.ts >= ? AND r.ts < ?
                \(stream.wholeMinutes ? "AND r.ts / 60 NOT IN (SELECT minute FROM temp.forkOwnMinute)" : "")
                ORDER BY r.ts DESC LIMIT ?
                """
            var held = 0, added = 0
            var before = possible.upperBound + 1
            // Newest first, so a stream with a limit keeps its newest readings.
            while let last = try Int.fetchOne(db, sql: """
                SELECT MAX(ts) FROM fork."\(table)" WHERE deviceId = ? AND ts >= ? AND ts < ?
                """, arguments: [source, possible.lowerBound, before]) {
                let from = max(possible.lowerBound, last / 86_400 * 86_400), to = min(before, from + 86_400)
                held += try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fork.\"\(table)\" WHERE deviceId = ? AND ts >= ? AND ts < ?",
                                         arguments: [source, from, to]) ?? 0
                if stream.wholeMinutes {
                    try db.execute(sql: "DELETE FROM temp.forkOwnMinute")
                    try db.execute(sql: """
                        INSERT OR IGNORE INTO temp.forkOwnMinute
                        SELECT ts / 60 FROM main."\(table)" WHERE deviceId = ? AND ts >= ? AND ts < ?
                        """, arguments: [target, from, to])
                }
                if room > 0 {
                    try db.execute(sql: insert, arguments: [target, source, from, to, room])
                    let new = db.changesCount
                    if new > 0 {
                        added += new
                        room -= room == Int.max ? 0 : new
                        report.cover(max(from, possible.lowerBound)); report.cover(last)
                        usedSources.insert(source)
                        if stream.scored { touch(target, from) }
                    }
                }
                before = from
            }
            report.count(.rawSamples, added: added, of: held)
            report.unreadable += all - held
        }
        try noteNewColumns(table, exact: false)
    }

    // MARK: nights

    private mutating func nights() throws {
        guard let columns = try sharedColumns("sleepSession") else { return }
        let theirs = foreign["sleepSession"] ?? []
        let hasEdits = theirs.contains("userEdited"), hasMoved = theirs.contains("startTsAdjusted")
        // Corrected nights first: they are compared with what was here, not with what this run just added.
        for source in try sources("sleepSession").sorted(by: { isComputed($0) && !isComputed($1) }) {
            let base = isComputed(source) ? String(source.dropLast(Tables.computedSuffix.count)) : source
            let rows = try Row.fetchAll(db, sql: """
                SELECT startTs, endTs, \(hasEdits ? "userEdited" : "0") AS edited, \(hasMoved ? "startTsAdjusted" : "NULL") AS moved
                FROM fork.sleepSession
                WHERE deviceId = ? \(isComputed(source) ? (hasEdits ? "AND userEdited = 1" : "AND 0") : "") ORDER BY edited DESC, startTs
                """, arguments: [source])
            guard isKnown(base) else {
                if !rows.isEmpty { report.unknownSources[source, default: 0] += rows.count }
                continue
            }
            let target = Tables.target(source)
            for row in rows {
                guard let start: Int = row.soft("startTs"), let end: Int = row.soft("endTs"), end > start,
                      possible.contains(start), end - start < 2 * 86_400 else { report.unreadable += 1; continue }
                let edited = (row.soft("edited") as Int?) == 1
                let kind: ForkBackupReport.Kind = edited ? .correctedNights : .nights
                let moved: Int? = edited ? row.soft("moved") : nil
                let night = CorrectedNight(source: source, base: base, detected: start, isMoved: moved != nil, window: min(moved ?? start, end - 1)..<end)
                guard !Self.mostlyInside(night.window.lowerBound, end, deletedNights) else {
                    report.count(kind, added: 0, of: 1); continue
                }
                if edited {
                    switch try takeOver(night, columns: columns) {
                    case .replaced:
                        report.replacedNights += 1
                        usedSources.insert(base)
                        report.cover(night.window.lowerBound); report.cover(end)
                        continue
                    case .stays: report.count(kind, added: 0, of: 1); continue
                    case .none: break
                    }
                }
                let here = try Bool.fetchOne(db, sql: """
                    SELECT EXISTS(SELECT 1 FROM main.sleepSession WHERE deviceId = ? AND startTs < ? AND endTs > ?)
                    """, arguments: [target, end, start]) ?? false
                guard !here || edited else { report.count(kind, added: 0, of: 1); continue }
                let new = try copyRow("sleepSession", columns: columns, target: target,
                                      where: "deviceId = ? AND startTs = ?", arguments: [source, start])
                report.count(kind, added: new, of: 1)
                guard new > 0 else { continue }
                usedSources.insert(base)
                report.cover(start); report.cover(end)
                touch(target, start, end)
            }
        }
        try noteNewColumns("sleepSession", exact: true)
    }

    /// A night whose times the wearer corrected in the other app, or a nap they entered there.
    private struct CorrectedNight {
        var source: String, base: String
        /// Its key: the start that was detected, which a correction does not move.
        var detected: Int
        /// Corrected; an entered nap has no other start than its own.
        var isMoved: Bool
        var window: Range<Int>
    }
    /// `none`: nothing of ours lies there.
    private enum TakeOver { case replaced, stays, none }

    /// Gives our night of the same date the corrected times, if nobody corrected it here.
    ///
    /// Our row keeps its key and becomes a corrected one, as if the correction had been made here: the daily pass leaves its
    /// times alone and stages it again from the readings in the new window where there are any (`EditedSleepHeal`). Until then,
    /// and where there are none, it has the stages that came along. Readings are not touched.
    private mutating func takeOver(_ night: CorrectedNight, columns: [String]) throws -> TakeOver {
        let base = Tables.target(night.base), computed = base + Tables.computedSuffix, window = night.window
        struct Own { var lane: String, key: Int, span: Range<Int>, edited: Bool }
        let from = min(window.lowerBound, night.detected), to = max(window.upperBound, night.detected + 1)
        let near = try Row.fetchAll(db, sql: """
            SELECT deviceId, startTs, endTs, COALESCE(startTsAdjusted, startTs) AS begins, userEdited FROM main.sleepSession
            WHERE deviceId IN (?, ?) AND endTs > ? AND MIN(COALESCE(startTsAdjusted, startTs), startTs) < ?
            """, arguments: [base, computed, from, to]).compactMap { row -> Own? in
            let begins: Int = row["begins"], end: Int = row["endTs"]
            return end > begins ? Own(lane: row["deviceId"], key: row["startTs"], span: begins..<end, edited: (row["userEdited"] as Int?) == 1) : nil
        }
        // Corrected here, seen from its detected start on as well: two corrections of one night may share nothing.
        if near.contains(where: \.edited) { return .stays }
        func shared(_ own: Own) -> Int { max(0, min(own.span.upperBound, window.upperBound) - max(own.span.lowerBound, window.lowerBound)) }
        let overlapping = near.filter { shared($0) > 0 }
        // Corrected so far that nothing is shared any more: the night is still the one that was detected there.
        let matching = !overlapping.isEmpty ? overlapping : night.isMoved ? near.filter { $0.span.contains(night.detected) } : []
        guard !matching.isEmpty else { return .none }

        var replaced = false
        // A night can be here twice, from an import and worked out from the readings: both get the times.
        for lane in [computed, base] {
            guard let own = matching.filter({ $0.lane == lane }).max(by: { shared($0) < shared($1) }), try isSameNight(own.span, night, shared: shared(own)) else { continue }
            let set = columns.filter { !["deviceId", "startTs", "endTs", "startTsAdjusted", "userEdited"].contains($0) }.map { name -> String in
                let value = name == "efficiency" ? "CASE WHEN r.efficiency > 1.5 THEN r.efficiency / 100.0 ELSE r.efficiency END" : "r.\"\(name)\""
                return "\"\(name)\" = COALESCE((SELECT \(value) FROM fork.sleepSession r WHERE r.deviceId = :source AND r.startTs = :detected), \"\(name)\")"
            }
            try db.execute(sql: """
                UPDATE main.sleepSession SET \((set + ["startTsAdjusted = :from", "endTs = :to", "userEdited = 1"]).joined(separator: ", "))
                WHERE deviceId = :lane AND startTs = :key AND userEdited = 0
                """, arguments: ["source": night.source, "detected": night.detected, "from": window.lowerBound, "to": window.upperBound, "lane": lane, "key": own.key])
            touch(lane, own.span.lowerBound, own.span.upperBound, window.lowerBound, window.upperBound)
            replaced = true
            // Other pieces of the same night that this app had worked out are inside the corrected one now.
            if lane == computed {
                for piece in matching where piece.lane == computed && piece.key != own.key && 2 * shared(piece) >= piece.span.count {
                    try db.execute(sql: "DELETE FROM main.sleepSession WHERE deviceId = ? AND startTs = ? AND userEdited = 0", arguments: [computed, piece.key])
                }
            }
        }
        // Only an imported night was here: the pass works from the lane of its own nights, so the corrected one stands there too.
        if replaced, Tables.target(night.source) == computed, !matching.contains(where: { $0.lane == computed }) {
            _ = try copyRow("sleepSession", columns: columns, target: computed, where: "deviceId = ? AND startTs = ?", arguments: [night.source, night.detected])
            touch(computed, window.lowerBound, window.upperBound)
        }
        return replaced ? .replaced : .stays
    }

    /// Whether ours is the sleep that was corrected there, and not a long night around a nap.
    private func isSameNight(_ own: Range<Int>, _ night: CorrectedNight, shared: Int) throws -> Bool {
        let half = 2 * shared >= own.count
        guard night.isMoved else { return half && 2 * shared >= night.window.count }
        if half { return true }
        // A correction can leave less than half of what was detected. Not if the other app has a second sleep in the rest of it.
        return try Bool.fetchOne(db, sql: """
            SELECT NOT EXISTS(SELECT 1 FROM fork.sleepSession WHERE deviceId IN (?, ?) AND startTs <> ? AND startTs < ? AND endTs > ?
              AND MIN(endTs, ?) - MAX(startTs, ?) >= 3600)
            """, arguments: [night.base, night.base + Tables.computedSuffix, night.detected, own.upperBound, own.lowerBound, own.upperBound, own.lowerBound]) ?? false
    }

    /// At least half of the span lies in one of `windows` (the rule of `DismissedSleepSpans`).
    static func mostlyInside(_ start: Int, _ end: Int, _ windows: [Range<Int>]) -> Bool {
        windows.contains { 2 * (min(end, $0.upperBound) - max(start, $0.lowerBound)) >= max(1, end - start) }
    }

    /// Copies one row by column name under the id `target`. Sleep efficiency older builds stored in percent becomes the
    /// fraction this column holds (this store's own v26 rule).
    private func copyRow(_ table: String, columns: [String], target: String, replacing: [String: String] = [:],
                         where condition: String, arguments: StatementArguments) throws -> Int {
        let names = columns.filter { $0 != "deviceId" }
        let values = names.map { name -> String in
            if let value = replacing[name] { return "'\(value)'" }
            return name == "efficiency" ? "CASE WHEN efficiency > 1.5 THEN efficiency / 100.0 ELSE efficiency END" : "\"\(name)\""
        }
        try db.execute(sql: """
            INSERT OR IGNORE INTO main."\(table)" (deviceId, \(quoted(names)))
            SELECT ?, \(values.joined(separator: ", ")) FROM fork."\(table)" WHERE \(condition)
            """, arguments: [target] + arguments)
        return db.changesCount
    }

    // MARK: strength

    private func isHere(start: Int) -> Bool {
        // `ownStarts` is sorted: the first start not before a minute earlier decides.
        var low = 0, high = ownStarts.count
        while low < high {
            let middle = (low + high) / 2
            if ownStarts[middle] < start - 60 { low = middle + 1 } else { high = middle }
        }
        return low < ownStarts.count && ownStarts[low] <= start + 60
    }

    /// A finished session with its sets, kept as an imported strength workout: the place every other strength import
    /// uses. Returns the starts that were added, with the end each one got.
    private mutating func strengthSessions() throws -> [Int: (end: Int, note: String?)] {
        guard let sessionColumns = foreign["liftSession"], let setColumns = foreign["liftSet"],
              sessionColumns.isSuperset(of: ["id", "startTs"]),
              setColumns.isSuperset(of: ["sessionId", "ord", "exercise", "weightKg", "reps"]) else { return [:] }
        var added: [Int: (end: Int, note: String?)] = [:]
        let catalogue = try Row.fetchAll(db, sql: "SELECT id, title FROM main.hevyExerciseTemplate ORDER BY id")
        let templates = Dictionary(catalogue.map { (strengthNormalizedTitle($0["title"]), $0["id"] as String) },
                                   uniquingKeysWith: { first, _ in first })
        for session in try Row.fetchAll(db, sql: "SELECT * FROM fork.liftSession ORDER BY startTs") {
            guard let id: String = session.soft("id"), let start: Int = session.soft("startTs"), possible.contains(start) else {
                report.unreadable += 1; continue
            }
            let sets = try Row.fetchAll(db, sql: "SELECT * FROM fork.liftSet WHERE sessionId = ? ORDER BY ord", arguments: [id])
            guard !sets.isEmpty else { continue }
            let lane = WhoopStore.liftingLane
            let removed = try WhoopStore.isRemovedImport(deviceId: lane.databaseValue, startTs: start.databaseValue, in: db)
            var known = isHere(start: start)
            if let ownId = Tables.ownId(id, prefix: Tables.ownWorkoutPrefix) {
                known = try known || Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM main.trainingWorkoutNative WHERE id = ?)",
                                                   arguments: [ownId]) ?? false
            }
            guard !removed, !known else {
                report.count(.strengthSessions, added: 0, of: 1)
                report.count(.strengthSets, added: 0, of: sets.count)
                continue
            }
            let last = sets.compactMap { $0.soft("endTs") as Int? }.max()
            let end = max(start, (session.soft("endTs") as Int?) ?? last ?? start)
            let title: String = session.soft("programName") ?? Tables.strengthSport
            let note: String? = session.soft("note")
            let copyId = SiblingStoreAdoption.idPrefix + id
            try db.execute(sql: """
                INSERT OR IGNORE INTO main.hevyWorkout (id, title, routineId, notes, startTs, endTs, updatedAtTs, createdAtTs, source)
                VALUES (?, ?, NULL, ?, ?, ?, ?, ?, ?)
                """, arguments: [copyId, title, note, start, end, start, start, StrengthDataSource.imported.rawValue])
            guard db.changesCount > 0 else {
                report.count(.strengthSessions, added: 0, of: 1)
                report.count(.strengthSets, added: 0, of: sets.count)
                continue
            }
            // Sets are rows in the order they were done; an exercise is listed where it first appears.
            var order: [String] = [], perExercise: [String: Int] = [:], written = 0
            for set in sets {
                guard let name: String = set.soft("exercise"), !name.isEmpty else { report.unreadable += 1; continue }
                let title = strengthNormalizedTitle(name)
                let exercise: Int
                if let seen = order.firstIndex(of: name) { exercise = seen } else {
                    exercise = order.count
                    order.append(name)
                    try db.execute(sql: """
                        INSERT INTO main.hevyExercise (workoutId, idx, title, templateId, notes) VALUES (?, ?, ?, ?, ?)
                        """, arguments: [copyId, exercise, name, templates[title], set.soft("note") as String?])
                    if templates[title] == nil { try learnMuscles(name: name, title: title, from: set) }
                }
                let type = Tables.setType(isWarmup: (set.soft("isWarmup") as Int?) == 1, kind: set.soft("setKind"))
                try db.execute(sql: """
                    INSERT INTO main.hevySet (workoutId, exerciseIdx, idx, type, weightKg, reps, rpe) VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [copyId, exercise, perExercise[name, default: 0], type.rawValue,
                                     set.soft("weightKg") as Double?, set.soft("reps") as Int?, set.soft("rpe") as Double?])
                perExercise[name, default: 0] += 1
                written += 1
            }
            report.count(.strengthSessions, added: 1, of: 1)
            report.count(.strengthSets, added: written, of: written)
            report.cover(start); report.cover(end)
            added[start] = (end, note ?? title)
            if let rpe: Double = session.soft("sessionRpe") { try rate(start: start, rpe: rpe, at: end) }
        }
        return added
    }

    /// The muscle the wearer gave an exercise, for a name nothing here classifies yet.
    private func learnMuscles(name: String, title: String, from set: Row) throws {
        guard !title.isEmpty, let primary = Tables.muscleGroup(set.soft("primaryMuscle")) else { return }
        let secondary = ((set.soft("secondaryMuscles") as String?) ?? "").split(separator: ",")
            .compactMap { Tables.muscleGroup(String($0))?.rawValue }.filter { $0 != primary.rawValue }
        let json = String(data: try JSONEncoder().encode(secondary), encoding: .utf8) ?? "[]"
        try db.execute(sql: """
            INSERT OR IGNORE INTO main.strengthExerciseMapping
              (normalizedTitle, displayTitle, primaryMuscleGroup, secondaryMuscleGroupsJSON, updatedAtTs) VALUES (?, ?, ?, ?, ?)
            """, arguments: [title, name, primary.rawValue, json, now])
    }

    // MARK: workouts

    private mutating func workouts(strength: [Int: (end: Int, note: String?)]) throws {
        guard let columns = try sharedColumns("workout") else { return }
        var withRow = Set<Int>()
        for source in try sources("workout") where !isComputed(source) {
            let rows = try Row.fetchAll(db, sql: "SELECT startTs, endTs, sport, source FROM fork.workout WHERE deviceId = ? ORDER BY startTs",
                                        arguments: [source])
            for row in rows {
                guard let start: Int = row.soft("startTs"), let end: Int = row.soft("endTs"), let sport: String = row.soft("sport"),
                      end >= start, possible.contains(start) else { report.unreadable += 1; continue }
                guard !isHere(start: start), !Self.mostlyInside(start, end, deletedWorkouts) else {
                    report.count(.workouts, added: 0, of: 1); continue
                }
                var target = Tables.target(source)
                var replacing: [String: String] = [:]
                if sport == Tables.strengthSport, let session = strength.keys.first(where: { abs($0 - start) <= 60 }) {
                    // The session with its sets lives in the lifting lane, and so does its row in the workout list.
                    withRow.insert(session)
                    target = WhoopStore.liftingLane
                    replacing["source"] = WhoopStore.liftingLane
                } else if !isKnown(source) {
                    // A service this app does not import from. The workout is the wearer's, so it is listed like one
                    // from a workout file.
                    target = WhoopStore.activityFileLane
                    replacing["source"] = WhoopStore.activityFileLane
                }
                let new = try copyRow("workout", columns: columns, target: target, replacing: replacing,
                                      where: "deviceId = ? AND startTs = ? AND sport = ?", arguments: [source, start, sport])
                report.count(.workouts, added: new, of: 1)
                guard new > 0 else { continue }
                usedSources.insert(source)
                report.cover(start); report.cover(end)
                touch(target, start)
            }
        }
        for (start, session) in strength where !withRow.contains(start) {
            try db.execute(sql: """
                INSERT OR IGNORE INTO main.workout (deviceId, startTs, endTs, sport, source, durationS, notes) VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [WhoopStore.liftingLane, start, session.end, Tables.strengthSport, WhoopStore.liftingLane,
                                 Double(session.end - start), session.note])
            touch(WhoopStore.liftingLane, start)
        }
        try noteNewColumns("workout", exact: true)
        try liveSessions()
    }

    private mutating func liveSessions() throws {
        guard let columns = try sharedColumns("liveSession") else { return }
        for source in try sources("liveSession") where !isComputed(source) && isKnown(source) {
            let held = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fork.liveSession WHERE deviceId = ?", arguments: [source]) ?? 0
            let new = try copyRow("liveSession", columns: columns, target: Tables.target(source), where: "deviceId = ?", arguments: [source])
            report.count(.liveSessions, added: new, of: held)
        }
    }

    private mutating func workoutRatings() throws {
        guard foreign["workoutFeel"] != nil else { return }
        for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.workoutFeel ORDER BY startTs") {
            guard let start: Int = row.soft("startTs"), let rating: Double = row.soft("rating"), possible.contains(start) else {
                report.unreadable += 1; continue
            }
            try rate(start: start, rpe: rating, at: row.soft("ts") ?? start)
        }
    }

    private mutating func rate(start: Int, rpe: Double, at ts: Int) throws {
        guard rpe.isFinite, (1...10).contains(rpe) else { return }
        let here = try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM main.trainingSessionRating WHERE workoutStartTs = ?)",
                                     arguments: [start]) ?? false
        if !here {
            try db.execute(sql: """
                INSERT OR IGNORE INTO main.trainingSessionRating (id, sessionId, workoutStartTs, ratedAtTs, rpe, sport, source)
                VALUES (?, NULL, ?, ?, ?, NULL, ?)
                """, arguments: ["session-rpe-\(start)", start, ts, rpe, TrainingSessionRating.manualSource])
        }
        report.count(.workoutRatings, added: here ? 0 : db.changesCount, of: 1)
    }

    // MARK: day values

    private mutating func days() throws {
        for (table, kind) in [("dailyMetric", ForkBackupReport.Kind.days), ("appleDaily", .days),
                              ("metricSeries", .dayValues), ("appleStepHour", .dayValues)] {
            guard let columns = try sharedColumns(table) else { continue }
            for source in try sources(table) where !isComputed(source) && !Tables.projectedSources.contains(source) {
                let held = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fork.\"\(table)\" WHERE deviceId = ?",
                                            arguments: [source]) ?? 0
                let isCycle = source == Tables.cycleSource
                guard isKnown(source) || isCycle else { report.unknownSources[source, default: 0] += held; continue }
                let new = try copyRow(table, columns: columns, target: isCycle ? source : Tables.target(source),
                                      where: "deviceId = ?", arguments: [source])
                report.count(isCycle ? .cycleEntries : kind, added: new, of: held)
                if new > 0 { usedSources.insert(source) }
            }
            try noteNewColumns(table, exact: true)
        }
    }

    // MARK: food

    private mutating func food() throws {
        guard foreign["foodLog"] != nil, foreign["logEntry"] != nil else { return }
        let ownDays = Set(try String.fetchAll(db, sql: "SELECT DISTINCT day FROM main.foodLogEntry WHERE id NOT LIKE 'sibling-%'"))
        var batch: [FoodLogEntry] = []
        for row in try Row.fetchAll(db, sql: """
            SELECT f.*, e.day AS entryDay, e.start AS entryStart, e.amount AS entryAmount, e.unit AS entryUnit,
                   e.createdAt AS entryCreated, \(foreign["logEntry"]?.contains("editedAt") == true ? "e.editedAt" : "NULL") AS entryEdited
            FROM fork.foodLog f LEFT JOIN fork.logEntry e ON e.id = f.id
            """) {
            let ownId = (row.soft("id") as String?).flatMap { Tables.ownId($0, prefix: Tables.ownFoodPrefix) }
            guard let entry = SiblingStoreAdoption.foodEntry(row, id: ownId, now: now), WhoopStore.isValid(entry),
                  possible.contains(entry.loggedAt) else { report.unreadable += 1; continue }
            // The same food at the same minute is the same meal, whatever id it carries.
            let here = try Bool.fetchOne(db, sql: """
                SELECT EXISTS(SELECT 1 FROM main.foodLogEntry WHERE id = ?1
                    OR (day = ?2 AND name = ?3 COLLATE NOCASE AND ABS(loggedAt - ?4) <= 60 AND id NOT LIKE 'sibling-%'))
                """, arguments: [entry.id, entry.day, entry.name, entry.loggedAt]) ?? false
            if !here, try staysAway(.food(id: entry.id, name: entry.name, loggedAt: entry.loggedAt), .foodEntries,
                                    changed: row, "createdAt", "entryCreated", "entryEdited") { continue }
            if !here { batch.append(entry); report.cover(entry.loggedAt) }
            report.count(.foodEntries, added: here ? 0 : 1, of: 1)
        }
        for start in stride(from: 0, to: batch.count, by: 500) {
            try WhoopStore.writeFoodLogEntries(Array(batch[start..<min(start + 500, batch.count)]), in: db)
        }

        if foreign["foodItem"] != nil {
            for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.foodItem") {
                guard let item = SiblingStoreAdoption.customFood(row, now: now) else { report.leave(.foodsWithoutWeight); continue }
                let here = try Bool.fetchOne(db, sql: """
                    SELECT EXISTS(SELECT 1 FROM main.foodCustom WHERE id = ?1
                        OR (name = ?2 COLLATE NOCASE AND COALESCE(brand, '') = COALESCE(?3, '') COLLATE NOCASE))
                    """, arguments: [item.id, item.name, item.brand]) ?? false
                if !here, try staysAway(.ownFood(id: item.id, name: item.name, brand: item.brand), .ownFoods,
                                        changed: row, "createdAt") { continue }
                report.count(.ownFoods, added: here ? 0 : 1, of: 1)
                guard !here else { continue }
                try WhoopStore.writeCustomFood(item, in: db)
                if (row.soft("favorite") as Int?) == 1 {
                    try db.execute(sql: "INSERT OR IGNORE INTO main.foodFavourite (foodId, name, addedAt) VALUES (?, ?, ?)",
                                   arguments: [item.id, item.name, item.createdAt])
                }
            }
        }
        // "Everything is logged" was said about the other app's list, so it counts only where this store had none.
        if foreign["foodDayMark"] != nil {
            for day in try String.fetchAll(db, sql: "SELECT DISTINCT day FROM fork.foodDayMark WHERE complete = 1") where !ownDays.contains(day) {
                try db.execute(sql: "INSERT OR IGNORE INTO main.foodDayComplete (day, markedAt) VALUES (?, ?)", arguments: [day, now])
            }
        }
    }

    // MARK: weight and body

    private mutating func body() throws {
        let ownWeightDays = Set(try String.fetchAll(db, sql: "SELECT DISTINCT day FROM main.bodyWeightEntry WHERE id NOT LIKE 'sibling-%'"))
        var weights: [BodyWeightRow] = [], held = 0, weighedDays = Set<String>()
        func weigh(id: String?, day: String, at ts: Int, kg: Double, note: String?, mark: BodyWeightRow.WaterMark?, row: Row) throws {
            guard let id else { return }
            weighedDays.insert(day)
            // One value per day is read everywhere, so a day with an own weigh-in keeps it.
            guard !ownWeightDays.contains(day) else { held += 1; return }
            guard try !staysAway(.weight(id: id, takenAt: ts), .weights, changed: row, "createdAt", "editedAt") else { return }
            held += 1
            weights.append(BodyWeightRow(id: id, deviceId: WhoopStore.noopWeightSourceId, day: day, takenAt: ts, weightKg: kg,
                                         source: BodyWeightRow.Source.imported.rawValue, note: note, waterMark: mark))
        }
        var markers: [LabMarkerRow] = [], heldMarkers = 0
        for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.bodyMeasurement ORDER BY ts") {
            guard let ts: Int = row.soft("ts"), let kind: String = row.soft("kind"), let value: Double = row.soft("value"),
                  value.isFinite, value > 0, possible.contains(ts), let id: String = row.soft("id") else {
                report.unreadable += 1; continue
            }
            let day = SiblingStoreAdoption.localDay(ts)
            if kind == "weight" {
                try weigh(id: Tables.ownId(id, prefix: Tables.ownWeightPrefix) ?? SiblingStoreAdoption.idPrefix + id, day: day, at: ts,
                          kg: value, note: row.soft("note"), mark: Tables.waterMark(row.soft("waterNote")), row: row)
            } else if let marker = Tables.bodyMarkers[kind] {
                guard try !hasReading(marker.key, day: day) else { heldMarkers += 1; continue }
                guard try !staysAway(.lab(id: id, markerKey: marker.key, takenAt: ts), .bodyMeasures, changed: row) else { continue }
                heldMarkers += 1
                markers.append(LabMarkerRow(id: SiblingStoreAdoption.idPrefix + id, deviceId: ownActive, markerKey: marker.key,
                                            category: Tables.bodyCategory, day: day, takenAt: ts, value: value, valueText: nil,
                                            unit: marker.unit, source: Self.importedMarkerSource, note: row.soft("note"), referenceText: nil))
            } else {
                report.unknownTables["bodyMeasurement." + kind, default: 0] += 1
            }
        }
        for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.logEntry WHERE item = 'weight' ORDER BY day") {
            guard let day: String = row.soft("day"), let ts = (row.soft("start") as Int?) ?? SiblingStoreAdoption.noon(of: day),
                  let kg = SiblingStoreAdoption.weightKg(amount: row.soft("amount"), unit: row.soft("unit")),
                  possible.contains(ts) else { report.unreadable += 1; continue }
            // The day log's weight mirrors the body log's; it only counts where that has none.
            guard !weighedDays.contains(day) else { continue }
            try weigh(id: SiblingStoreAdoption.copiedId(row), day: day, at: ts, kg: kg, note: row.soft("note"), mark: nil, row: row)
        }
        for row in weights { report.cover(row.takenAt) }
        for row in markers { report.cover(row.takenAt) }
        report.count(.weights, added: try store.addNewBodyWeights(weights, in: db), of: held)
        report.count(.bodyMeasures, added: try store.addNewLabMarkers(markers, in: db), of: heldMarkers)
    }

    /// Read back as an import, so it is not sent on to Apple Health as something the wearer typed here.
    static let importedMarkerSource = "import"

    /// Whether this store has its own reading of a marker on that day.
    private func hasReading(_ key: String, day: String) throws -> Bool {
        try Bool.fetchOne(db, sql: """
            SELECT EXISTS(SELECT 1 FROM main.labMarker WHERE markerKey = ? AND day = ? AND id NOT LIKE 'sibling-%')
            """, arguments: [key, day]) ?? false
    }

    private mutating func labValues() throws {
        guard let columns = foreign["labMarker"], columns.isSuperset(of: ["id", "deviceId", "markerKey", "category", "day", "takenAt", "unit", "source"])
        else { return }
        var rows: [LabMarkerRow] = [], held = 0
        for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.labMarker ORDER BY takenAt") {
            guard let id: String = row.soft("id"), let source: String = row.soft("deviceId"), let key: String = row.soft("markerKey"),
                  let category: String = row.soft("category"), let day: String = row.soft("day"), let at: Int = row.soft("takenAt"),
                  let unit: String = row.soft("unit"), let origin: String = row.soft("source") else { report.unreadable += 1; continue }
            guard try !hasReading(key, day: day) else { held += 1; continue }
            guard try !staysAway(.lab(id: id, markerKey: key, takenAt: at), .labValues, changed: row) else { continue }
            held += 1
            // Typed values belong to the device in use, there and here; an import keeps its own source.
            let mine = Tables.isWhoop(source) || source == foreignActive
            rows.append(LabMarkerRow(id: SiblingStoreAdoption.idPrefix + id, deviceId: mine ? ownActive : source, markerKey: key,
                                     category: category, day: day, takenAt: at, value: row.soft("value"),
                                     valueText: row.soft("valueText"), unit: unit, source: origin, note: row.soft("note"),
                                     referenceText: row.soft("referenceText")))
        }
        report.count(.labValues, added: try store.addNewLabMarkers(rows, in: db), of: held)
        try noteNewColumns("labMarker", exact: true)
    }

    // MARK: the day log: journal, cycle, and what has no place yet

    private struct Answer { var yes = false, amount: Double?, notes: [String] = [], rows = 0, changedAt: Int? }
    struct AnswerKey: Hashable { let day: String, question: String }

    /// Whether the wearer deleted this entry here, counted when so. `times` are the columns of `row` that say when the
    /// backup's entry was made or changed.
    private mutating func staysAway(_ entry: RemovedEntry, _ kind: ForkBackupReport.Kind, changed row: Row, _ times: String...) throws -> Bool {
        guard try entry.staysAway(changedAt: changedAt(row, times), in: db) else { return false }
        report.keepAway(kind)
        return true
    }

    private func changedAt(_ row: Row, _ times: [String]) -> Int? {
        times.compactMap { row.soft($0) as Int? }.filter(possible.contains).max()
    }

    /// An answer under one name, whichever wording or behaviour id it was stored under.
    private func oneName(_ day: String, _ question: String) -> AnswerKey {
        AnswerKey(day: day, question: RemovedEntry.folded(options.behaviour(question) ?? question))
    }

    private mutating func readRemovedAnswers() throws {
        for row in try Row.fetchAll(db, sql: "SELECT key, removedAt FROM main.removedEntry WHERE kind = ? AND key LIKE ?",
                                    arguments: [RemovedEntry.Kind.journal.rawValue, RemovedEntry.answerPrefix + "%"]) {
            let parts = (row["key"] as String).dropFirst(RemovedEntry.answerPrefix.count).split(separator: "|", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = oneName(String(parts[0]), String(parts[1]))
            removedAnswers[name] = max(removedAnswers[name] ?? .min, row["removedAt"])
        }
    }

    private mutating func dayLog() throws {
        try readRemovedAnswers()
        try storedJournal()
        var answers: [AnswerKey: Answer] = [:], order: [AnswerKey] = []
        var bleeding: [String: Int?] = [:]
        for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.logEntry ORDER BY day, createdAt") {
            guard let item: String = row.soft("item"), let day: String = row.soft("day"), DayKeyNumbers.of(day).count == 3 else {
                report.unreadable += 1; continue
            }
            let source: String = row.soft("source") ?? ""
            let amount: Double? = (row.soft("amount") as Double?).flatMap { $0.isFinite ? $0 : nil }
            let yes = (row.soft("answer") as Int?).map { $0 != 0 }
            if Tables.soberItems.contains(item) { report.leave(.soberLog); continue }
            if item == Tables.periodItem {
                guard yes != false else { continue }
                // Compared before it becomes a whole number: a broken file can hold one no `Int` takes.
                let level = amount.map { $0.rounded() }.flatMap { (1.0...4.0).contains($0) ? Int($0) : nil }
                // The wearer's own entry and one from Apple Health can name the same day; a level wins over none.
                bleeding[day] = .some((bleeding[day] ?? nil) ?? level)
                continue
            }
            if item.hasPrefix(Tables.cyclePrefix) {
                guard yes != false else { continue }
                guard let key = Tables.cycleSymptoms[item] else { report.leave(.cycleNotes); continue }
                try cycle(day, key, 1)
                continue
            }
            // Mirrors of the food log, the body log and the day's water total, which have their own step; answers
            // derived from the journal, which came along with it.
            if ["food", "weight", "water"].contains(item) || SiblingStoreAdoption.derivedSources.contains(source) { continue }
            if Tables.medicationItems.contains(item) || options.medicineItems.contains(item) { report.leave(.medications); continue }
            guard let question = Tables.journalQuestion(item) else { report.leave(.otherLogEntries); continue }
            let key = AnswerKey(day: day, question: question)
            if answers[key] == nil { order.append(key) }
            var answer = answers[key] ?? Answer()
            answer.yes = answer.yes || yes ?? true
            if let amount { answer.amount = (answer.amount ?? 0) + amount }
            answer.changedAt = [answer.changedAt, changedAt(row, ["createdAt", "editedAt"])].compactMap { $0 }.max()
            if let note: String = row.soft("note"), !note.isEmpty { answer.notes.append(note) }
            answers[key] = answer
        }
        for key in order {
            guard let answer = answers[key] else { continue }
            try journal(source: SiblingStoreAdoption.journalDeviceId, key: key, yes: answer.yes, amount: answer.amount,
                        note: answer.notes.isEmpty ? nil : answer.notes.joined(separator: "\n"), changedAt: answer.changedAt)
        }
        try periods(bleeding)
    }

    /// The journal table both apps share.
    private mutating func storedJournal() throws {
        guard let columns = foreign["journal"], columns.isSuperset(of: ["deviceId", "day", "question", "answeredYes"]) else { return }
        for row in try Row.fetchAll(db, sql: "SELECT * FROM fork.journal ORDER BY day") {
            guard let source: String = row.soft("deviceId"), let day: String = row.soft("day"),
                  let question: String = row.soft("question"), let yes: Int = row.soft("answeredYes") else { report.unreadable += 1; continue }
            try journal(source: Tables.target(source), key: AnswerKey(day: day, question: question), yes: yes != 0,
                        amount: row.soft("numericValue"), note: row.soft("notes"), changedAt: nil)
        }
        try noteNewColumns("journal", exact: true)
    }

    private mutating func journal(source: String, key: AnswerKey, yes: Bool, amount: Double?, note: String?, changedAt: Int?) throws {
        // One answer per question and day, whichever source gave it.
        let here = try Bool.fetchOne(db, sql: """
            SELECT EXISTS(SELECT 1 FROM main.journal WHERE day = ? AND question = ? COLLATE NOCASE)
            """, arguments: [key.day, key.question]) ?? false
        if !here, let removedAt = removedAnswers[oneName(key.day, key.question)] {
            guard !RemovedEntry.staysAway(removedAt: removedAt, changedAt: changedAt) else { return report.keepAway(.journalAnswers) }
            // Answered there after it was deleted here: the deletion is over.
            try RemovedEntry.answer(day: key.day, question: key.question).clear(in: db)
            if let behaviour = options.behaviour(key.question) { try RemovedEntry.answer(day: key.day, question: behaviour).clear(in: db) }
        }
        if !here {
            try db.execute(sql: """
                INSERT OR IGNORE INTO main.journal (deviceId, day, question, answeredYes, notes, numericValue) VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [source, key.day, key.question, yes ? 1 : 0, note, amount])
        }
        report.count(.journalAnswers, added: here ? 0 : db.changesCount, of: 1)
    }

    private mutating func cycle(_ day: String, _ key: String, _ value: Double) throws {
        try db.execute(sql: "INSERT OR IGNORE INTO main.metricSeries (deviceId, day, key, value) VALUES (?, ?, ?, ?)",
                       arguments: [Tables.cycleSource, day, key, value])
        report.count(.cycleEntries, added: db.changesCount, of: 1)
    }

    /// Bleeding days as flow levels, and the first day of each period as cycle day 1. A new start is only logged where
    /// none lies within ten days, the rule of `CycleLog.saveLoggingStart`.
    private mutating func periods(_ bleeding: [String: Int?]) throws {
        func number(_ day: String) -> Int? {
            let parts = DayKeyNumbers.of(day)
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC") ?? .current
            guard parts.count == 3, let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
            return Int((date.timeIntervalSince1970 / 86_400).rounded())
        }
        var starts = Set(try String.fetchAll(db, sql: """
            SELECT day FROM main.metricSeries WHERE deviceId = ? AND key = ? AND value >= 1
            """, arguments: [Tables.cycleSource, Tables.periodStartKey]).compactMap(number))
        var previous: Int?
        for day in bleeding.keys.sorted() {
            guard let n = number(day) else { report.unreadable += 1; continue }
            if let level = bleeding[day] ?? nil { try cycle(day, Tables.flowKey, Double(level)) } else { report.leave(.cycleNotes) }
            if previous.map({ n - $0 > 3 }) ?? true, !starts.contains(where: { abs($0 - n) < 10 }) {
                try cycle(day, Tables.periodStartKey, 1)
                starts.insert(n)
            }
            previous = n
        }
    }

    // MARK: ECG

    private mutating func ecg() throws {
        guard let columns = try sharedColumns("ecgReading") else { return }
        let packets = try sharedColumns("ecgReadingPacket")
        for row in try Row.fetchAll(db, sql: "SELECT id, deviceId, startTs FROM fork.ecgReading ORDER BY startTs") {
            guard let id: String = row.soft("id"), let source: String = row.soft("deviceId"), let start: Int = row.soft("startTs") else {
                report.unreadable += 1; continue
            }
            let target = Tables.target(source)
            let here = try Bool.fetchOne(db, sql: """
                SELECT EXISTS(SELECT 1 FROM main.ecgReading WHERE id = ? OR (deviceId = ? AND startTs = ?))
                """, arguments: [id, target, start]) ?? false
            let new = here ? 0 : try copyRow("ecgReading", columns: columns, target: target, where: "id = ?", arguments: [id])
            report.count(.ecgReadings, added: new, of: 1)
            if new > 0, let packets {
                try db.execute(sql: """
                    INSERT OR IGNORE INTO main.ecgReadingPacket (\(quoted(packets))) SELECT \(quoted(packets)) FROM fork.ecgReadingPacket WHERE readingId = ?
                    """, arguments: [id])
            }
        }
    }

    // MARK: closing

    /// A device whose readings came along gets its entry in the registry, never as the one in use and without the other
    /// phone's Bluetooth address. The WHOOP's entry normally exists.
    private func registerDevices() throws {
        guard let theirs = foreign["pairedDevice"], own.contains("strapPairing") else { return }
        let names = try columns("main", "pairedDevice").map(\.name).filter { theirs.contains($0) && !["id", "status", "peripheralId"].contains($0) }
        let lastPairing = try Int64.fetchOne(db, sql: "SELECT MAX(id) FROM main.strapPairing") ?? 0
        for source in usedSources.intersection(registered) {
            try db.execute(sql: """
                INSERT OR IGNORE INTO main.pairedDevice (id, status, \(quoted(names)))
                SELECT ?, 'paired', \(quoted(names)) FROM fork.pairedDevice WHERE id = ?
                """, arguments: [Tables.target(source), source])
        }
        // Such a device was paired long ago and on another phone; the entry must not ask about older records.
        try db.execute(sql: "DELETE FROM main.strapPairing WHERE id > ?", arguments: [lastPairing])
    }

    /// Columns of a table the two apps share that this store lacks. `exact` looks whether one holds anything, which a
    /// table of single readings is too large for.
    private mutating func noteNewColumns(_ table: String, exact: Bool) throws {
        let ours = Set(try columns("main", table).map(\.name))
        for name in (foreign[table] ?? []).subtracting(ours).sorted() {
            let filled = try !exact || Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM fork.\"\(table)\" WHERE \"\(name)\" IS NOT NULL)") ?? false
            if filled { report.unknownColumns.append("\(table).\(name)") }
        }
    }

    private mutating func countTheRest() throws {
        for (table, kind) in Tables.withoutPlace where foreign[table] != nil {
            var rows = try rowCount(table)
            if table == "liftProgram" {
                rows -= try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fork.liftProgram WHERE substr(id, 1, ?) = ?",
                                         arguments: [Tables.ownRoutinePrefix.count, Tables.ownRoutinePrefix]) ?? 0
            }
            report.leave(kind, rows)
        }
        let known = Tables.internalTables.union(Tables.mappedTables).union(Tables.withoutPlace.keys)
            .union(Tables.countedWithParent).union(Tables.streams.map(\.table))
        for table in foreign.keys where !known.contains(table) && !table.hasPrefix("sqlite_") {
            report.unknownTables[table] = try rowCount(table)
        }
        for (table, columns) in Tables.mappedColumns {
            for name in (foreign[table] ?? []).subtracting(columns) { report.unknownColumns.append("\(table).\(name)") }
        }
        report.unknownColumns.sort()
    }

    private mutating func markForScoring() throws {
        for (source, moments) in touched { try WhoopStore.markAnalysisInputsChanged(db, deviceId: source, timestamps: moments) }
        report.rawDays = Set(touched.filter { !isComputed($0.key) }.values.flatMap { $0 }.map(WhoopStore.utcDay)).count
        if let from = report.scoreFrom {
            try db.execute(sql: """
                INSERT INTO main.cursors (name, value) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET value = MIN(value, excluded.value)
                """, arguments: [WhoopStore.importedDaysCursor, from])
            try db.execute(sql: """
                INSERT INTO main.cursors (name, value) VALUES (?, 1) ON CONFLICT(name) DO UPDATE SET value = value + 1
                """, arguments: [WhoopStore.importedDaysRunCursor])
        } else if report.addedTotal > 0 {
            // Day rows and answers move no reading, but the next pass must not stop as "nothing new".
            _ = try WhoopStore.bumpSensorWriteSeq(db)
        }
    }
}
