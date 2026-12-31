import Foundation
import StrandImport
import WhoopStore

/// One picked file of a fork's backup, from the file to the report: unpacks it into a folder of its own, has the store
/// add what it lacks (`WhoopStore.importForkBackup`) and removes the folder. Both phones call this.
///
/// The fork's release writes the `.noopbak` this app also writes: a ZIP with `noop-backup.sqlite`, `settings.json` and a
/// `manifest.json` with the database's fingerprint, beside entries for pictures and reports that are not read here. Its
/// early builds wrote the bare database.
/// Analysis migration required: no.
public enum ForkBackupFile {
    /// `deletedNights` and `deletedWorkouts` are the "start:end" tokens the iPhone keeps in its settings.
    public static func add(_ picked: URL, to store: WhoopStore, scratchRoot: URL = FileManager.default.temporaryDirectory,
                           deletedNights: [String] = [], deletedWorkouts: [String] = [],
                           now: Date = Date()) async throws -> ForkBackupReport {
        try await staged(picked, scratchRoot, deletedNights, deletedWorkouts, await JournalWordingResolver.load(store: store), now) {
            try await store.importForkBackup(stagedPath: $0, options: $1)
        }
    }

    /// What `add` would do, before the wearer agrees. Nothing is written.
    public static func preview(_ picked: URL, for store: WhoopStore, scratchRoot: URL = FileManager.default.temporaryDirectory,
                               deletedNights: [String] = [], deletedWorkouts: [String] = [],
                               now: Date = Date()) async throws -> ForkBackupReport {
        try await staged(picked, scratchRoot, deletedNights, deletedWorkouts, await JournalWordingResolver.load(store: store), now) {
            try await store.previewForkBackup(stagedPath: $0, options: $1)
        }
    }

    private static func staged(_ picked: URL, _ scratchRoot: URL, _ deletedNights: [String], _ deletedWorkouts: [String],
                               _ wordings: JournalWordingResolver, _ now: Date,
                               _ run: (String, WhoopStore.ForkBackupOptions) async throws -> ForkBackupReport) async throws -> ForkBackupReport {
        let directory = scratchRoot.appendingPathComponent("fork-backup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let staged = try BackupArchive.unpackForReading(picked, into: directory)
            let options = WhoopStore.ForkBackupOptions(
                deletedNights: WorkoutSource.dismissedWindows(deletedNights),
                deletedWorkouts: WorkoutSource.dismissedWindows(deletedWorkouts),
                medicineItems: medicineItems(settings: staged.settings), now: now,
                behaviour: { JournalBook.behaviourId(forName: $0, resolver: wordings) })
            return try await run(staged.database.path, options)
        } catch let error as ForkBackupError {
            throw ImportFailure(problem: problem(error), technical: "fork backup \(error)")
        } catch { throw ImportFailure(error, file: picked) }
    }

    /// Whether `settings.json` was written by the fork: only it keeps its whole state in there.
    static func wroteSettings(_ settings: Data) -> Bool {
        guard let values = try? JSONSerialization.jsonObject(with: settings) as? [String: Any] else { return false }
        return values["aura.state"] is String
    }

    static func problem(_ error: ForkBackupError) -> ImportProblem {
        switch error {
        case .unreadable: return .damaged
        case .ownBackup: return .ownBackup
        case .notRecognised: return .wrongFile
        case .notEnoughSpace: return .noSpace
        }
    }

    /// The day-log items the wearer keeps as medicines there, typed ones included. The fork stores the list as JSON in
    /// its settings (`noop.medicines.v1`), which travel as one base64 property list in `settings.json` (`aura.state`).
    /// Only the item names are read, so a dose is counted as one and never lands in the journal.
    static func medicineItems(settings: Data?) -> Set<String> {
        guard let settings,
              let values = try? JSONSerialization.jsonObject(with: settings) as? [String: Any],
              let state = (values["aura.state"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let plist = try? PropertyListSerialization.propertyList(from: state, format: nil) as? [String: Any] else { return [] }
        var items = Set<String>()
        if let data = plist["noop.medicines.v1"] as? Data,
           let list = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let entries = list["items"] as? [[String: Any]] {
            items.formUnion(entries.compactMap { $0["item"] as? String })
        }
        return items
    }
}
