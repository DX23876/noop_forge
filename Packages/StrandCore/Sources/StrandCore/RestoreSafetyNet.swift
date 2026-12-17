import Foundation

// Analysis migration required: no. Bookkeeping of one backup file; no stored or derived value changes.

/// The safety copy written before every restore (package E, decision 4 of 2026-12-17), and whether "Undo restore"
/// is offered from it. Both apps write the copy themselves (a `.noopbak` beside the database, through their own
/// backup writer) and record it here, so the rule for when the undo shows and when it goes is one rule.
///
/// The record lives in the app's own defaults, which a restore does not touch (it is not a backup setting), so it
/// survives the restore it protects against. One copy at a time: the next restore replaces it.
public enum RestoreSafetyNet {
    /// The safety copy's file name, beside the database.
    public static let fileName = "before-restore.noopbak"
    /// How long the undo stays offered. Past it the restored data is the wearer's data, and the copy only takes room.
    public static let offerDays = 30

    static let pathKey = "backup.safetyNet.path"
    static let madeAtKey = "backup.safetyNet.madeAt"
    static let restoredAtKey = "backup.safetyNet.restoredAt"

    public struct Record: Equatable, Sendable {
        public let path: String
        /// When the copy was written, just before the restore.
        public let madeAt: Date
        /// When the restore it protects against landed; nil while it has not (a restore that failed leaves the copy
        /// unused, and no undo is offered for a restore that did not happen).
        public let restoredAt: Date?
    }

    /// The copy was written; the restore runs next.
    public static func recordCopy(path: String, at date: Date, defaults: UserDefaults = .standard) {
        defaults.set(path, forKey: pathKey)
        defaults.set(date.timeIntervalSince1970, forKey: madeAtKey)
        defaults.removeObject(forKey: restoredAtKey)
    }

    /// A restore landed. A copy written for it is marked restored, and the undo shows from here. A copy that an
    /// earlier restore already used no longer undoes this one (it would skip a restore), so its record goes and its
    /// path is answered for the caller to delete. The undo's own restore takes this second branch, which removes
    /// the copy it was made from.
    @discardableResult
    public static func restoreLanded(at date: Date, defaults: UserDefaults = .standard) -> String? {
        guard let current = record(defaults: defaults) else { return nil }
        if current.restoredAt == nil {
            defaults.set(date.timeIntervalSince1970, forKey: restoredAtKey)
            return nil
        }
        clear(defaults: defaults)
        return current.path
    }

    public static func record(defaults: UserDefaults = .standard) -> Record? {
        guard let path = defaults.string(forKey: pathKey), defaults.object(forKey: madeAtKey) != nil else { return nil }
        let restored = defaults.object(forKey: restoredAtKey) != nil
            ? Date(timeIntervalSince1970: defaults.double(forKey: restoredAtKey)) : nil
        return Record(path: path, madeAt: Date(timeIntervalSince1970: defaults.double(forKey: madeAtKey)),
                      restoredAt: restored)
    }

    /// The copy to offer "Undo restore" from, or nil: only after a restore that landed, while the file is there and
    /// for `offerDays` after the restore.
    public static func offer(_ record: Record?, now: Date, fileExists: (String) -> Bool) -> Record? {
        guard let record, let restored = record.restoredAt, fileExists(record.path) else { return nil }
        let age = now.timeIntervalSince(restored)
        guard age >= 0, age < Double(offerDays) * 86_400 else { return nil }
        return record
    }

    /// The undo ran, or the wearer kept the restored data: the record goes. The caller removes the file.
    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: pathKey)
        defaults.removeObject(forKey: madeAtKey)
        defaults.removeObject(forKey: restoredAtKey)
    }
}
