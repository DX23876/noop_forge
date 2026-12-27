import Foundation
import GRDB

/// What the wearer deleted here, so an import of an older backup does not bring it back (v139): logged food, weigh-ins,
/// lab values, journal answers, own foods and recipes. The same idea as `removedImport` for imported workouts.
///
/// - The mark is written in the transaction that deletes the entry, and taken away in the one that stores the same
///   entry again, by whatever way it comes back.
/// - An entry is marked under two keys, because either can be all a backup has. `id:` is the id it was stored under,
///   the same in a backup made before the deletion. The other describes the entry itself (its moment and name, its day
///   and question), the same on every device, whatever id the entry carries there.
/// - Only an import that adds to this store asks (`ForkBackupImport`). A restore the wearer chose replaces the store,
///   this table included, and is held back by nothing.
/// - Forgetting a device or an import with all its data (`DeviceRegistryStore.deleteAllData`) marks nothing: the wearer
///   removed a source there, not an entry, and may bring that source back whole.
///
/// The rows are bookkeeping about the wearer's own words, so they stay out of the readable export and the coach.
/// Analysis migration required: no. No score reads the table.
enum RemovedEntrySchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE removedEntry (
              kind TEXT NOT NULL,
              key TEXT NOT NULL,
              removedAt INTEGER NOT NULL,
              PRIMARY KEY (kind, key)
            )
            """)
    }
}

/// One entry as `removedEntry` names it.
struct RemovedEntry {
    enum Kind: String, CaseIterable { case food, weight, lab, journal, ownFood, recipe }

    /// How far apart two moments may lie and still be the same entry: a backup can keep a time to the minute.
    static let sameMoment = 60

    let kind: Kind
    /// The keys that have to match exactly.
    var keys: [String]
    /// For an entry known by its moment: the moment and what else has to be the same.
    var moment: (ts: Int, what: String)?

    static func food(id: String?, name: String, loggedAt: Int) -> RemovedEntry {
        RemovedEntry(kind: .food, keys: idKeys(id), moment: (loggedAt, folded(name)))
    }
    static func weight(id: String?, takenAt: Int) -> RemovedEntry {
        RemovedEntry(kind: .weight, keys: idKeys(id), moment: (takenAt, ""))
    }
    static func lab(id: String?, markerKey: String, takenAt: Int) -> RemovedEntry {
        RemovedEntry(kind: .lab, keys: idKeys(id), moment: (takenAt, markerKey))
    }
    /// `question` is the wording of an answer or the behaviour id of a journal entry. `ForkBackupImport` brings both to
    /// one form when it compares them.
    static func answer(id: String? = nil, day: String, question: String) -> RemovedEntry {
        RemovedEntry(kind: .journal, keys: idKeys(id) + [answerPrefix + day + "|" + folded(question)])
    }
    static func ownFood(id: String?, name: String, brand: String?) -> RemovedEntry {
        RemovedEntry(kind: .ownFood, keys: idKeys(id) + ["named:" + folded(name) + "|" + folded(brand ?? "")])
    }
    static func recipe(id: String?, name: String) -> RemovedEntry {
        RemovedEntry(kind: .recipe, keys: idKeys(id) + ["named:" + folded(name)])
    }

    static let answerPrefix = "day:"

    static func folded(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// An entry an import brought keeps the id it had there behind a prefix; the backup knows it without.
    private static func idKeys(_ id: String?) -> [String] {
        guard let id, !id.isEmpty else { return [] }
        let prefix = SiblingStoreAdoption.idPrefix
        return ["id:" + (id.hasPrefix(prefix) ? String(id.dropFirst(prefix.count)) : id)]
    }

    /// Ten digits, so the keys of a kind sort by time.
    private static func momentKey(_ ts: Int) -> String {
        // Int64: on the Apple Watch an Int has 32 bits, and the ten digits do not fit.
        let digits = String(min(max(Int64(ts), 0), 9_999_999_999))
        return "at:" + String(repeating: "0", count: 10 - digits.count) + digits + "|"
    }

    // MARK: in the caller's transaction

    func mark(at removedAt: Int, in db: Database) throws {
        for key in keys + (moment.map { [Self.momentKey($0.ts) + $0.what] } ?? []) {
            try db.execute(sql: """
                INSERT INTO removedEntry (kind, key, removedAt) VALUES (?, ?, ?)
                ON CONFLICT(kind, key) DO UPDATE SET removedAt = MAX(removedAt, excluded.removedAt)
                """, arguments: [kind.rawValue, key, removedAt])
        }
    }

    /// The marks that name this entry.
    private func marks(in db: Database) throws -> [(key: String, removedAt: Int)] {
        var found: [(String, Int)] = []
        for key in keys {
            if let at = try Int.fetchOne(db, sql: "SELECT removedAt FROM removedEntry WHERE kind = ? AND key = ?",
                                         arguments: [kind.rawValue, key]) { found.append((key, at)) }
        }
        if let moment {
            let rows = try Row.fetchAll(db, sql: "SELECT key, removedAt FROM removedEntry WHERE kind = ? AND key >= ? AND key < ?",
                                        arguments: [kind.rawValue, Self.momentKey(moment.ts - Self.sameMoment),
                                                    Self.momentKey(moment.ts + Self.sameMoment + 1)])
            for row in rows {
                let key: String = row["key"]
                if key.drop(while: { $0 != "|" }).dropFirst() == moment.what { found.append((key, row["removedAt"])) }
            }
        }
        return found
    }

    /// Takes the marks of an entry away that is stored again.
    func clear(in db: Database) throws {
        for mark in try marks(in: db) {
            try db.execute(sql: "DELETE FROM removedEntry WHERE kind = ? AND key = ?", arguments: [kind.rawValue, mark.key])
        }
    }

    /// Whether the wearer deleted this entry here and the deletion still counts. `changedAt` is when the backup's entry
    /// was made or last changed, nil where a backup does not say. An entry made or changed after the deletion is newer
    /// than it and comes in; without a time the deletion counts.
    func staysAway(changedAt: Int?, in db: Database) throws -> Bool {
        guard let removedAt = try marks(in: db).map(\.removedAt).max() else { return false }
        return Self.staysAway(removedAt: removedAt, changedAt: changedAt)
    }

    static func staysAway(removedAt: Int, changedAt: Int?) -> Bool { changedAt.map { $0 <= removedAt } ?? true }

    static var now: Int { Int(Date().timeIntervalSince1970) }
}

// MARK: - Android's own statements

/// Android's data access deletes a lab value or an old journal answer with a statement of its own (`CoreSql`), past the
/// store's functions. The marks for those are read off the statement and written in the same transaction.
public struct HostRemovals {
    private var removed: [RemovedEntry] = []

    /// Call before the statement runs, while the entry is still there.
    public init(_ db: Database, sql: String, arguments: [DatabaseValue]) throws {
        guard let target = HostWriteTracker.target(of: sql), target.verb == .delete,
              ["labMarker", "journal"].contains(target.table),
              let place = sql.range(of: "WHERE", options: .caseInsensitive) else { return }
        let condition = RemovedEntry.folded(String(sql[place.upperBound...])).filter { !"`\" ;".contains($0) }
        switch (target.table, condition) {
        case ("labMarker", "id=?"):
            guard let row = try Row.fetchOne(db, sql: "SELECT id, markerKey, takenAt FROM labMarker WHERE id = ?",
                                             arguments: StatementArguments(arguments)) else { return }
            removed = [.lab(id: row["id"], markerKey: row["markerKey"], takenAt: row["takenAt"])]
        case ("journal", "deviceid=?andday=?andquestion=?"):
            guard arguments.count == 3, let day = String.fromDatabaseValue(arguments[1]),
                  let question = String.fromDatabaseValue(arguments[2]) else { return }
            removed = [.answer(day: day, question: question)]
        default: return // A source with everything it holds: nothing the wearer deleted by itself.
        }
    }

    /// Call after the statement ran, with the number of rows it changed.
    public func finish(_ db: Database, sql: String, arguments: [DatabaseValue], changes: Int) throws {
        guard changes > 0 else { return }
        for entry in removed { try entry.mark(at: RemovedEntry.now, in: db) }
        guard let target = HostWriteTracker.target(of: sql), target.verb == .insert,
              ["labMarker", "journal"].contains(target.table),
              let row = HostWriteTracker.insertedRow(sql: sql, arguments: arguments) else { return }
        func text(_ column: String) -> String? { row[column].flatMap(String.fromDatabaseValue) }
        if target.table == "labMarker", let key = text("markerKey"), let at = row["takenAt"].flatMap(Int.fromDatabaseValue) {
            try RemovedEntry.lab(id: text("id"), markerKey: key, takenAt: at).clear(in: db)
        } else if target.table == "journal", let day = text("day"), let question = text("question") {
            try RemovedEntry.answer(day: day, question: question).clear(in: db)
        }
    }
}
