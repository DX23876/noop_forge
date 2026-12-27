import Foundation
import StrandCore
import WhoopStore

/// "Export everything" for Android (package E, 2026-12-17): the same readable files the Apple apps write, through
/// the same `ReadableExport` and `ReadableExportExtras`, so a ZIP from either platform holds the same files with
/// the same columns and the same README. The host stages the ZIP in its cache and copies it to the file the wearer
/// picked. Blocking from the host's side; call off the main thread.
///
/// Analysis migration required: no. Reads stored rows into files; nothing stored changes.
enum CoreReadableExport {
    struct Estimate: Encodable, Equatable {
        let rows: Int
        let csvBytes: Int64
        let zippedBytes: Int64
    }

    struct Written: Encodable, Equatable {
        let ok: Bool
        let files: Int
        let name: String
    }

    /// How far the running export is (`export.readable.progress`), asked by the page every moment while `write` works on
    /// its own thread: files done and files in all, 0 of 0 before the first file and once it has ended.
    struct Progress: Encodable, Equatable {
        var done = 0, total = 0
    }

    private static let progressLock = NSLock()
    private static var progress = Progress()

    static func note(_ value: Progress) {
        progressLock.lock(); defer { progressLock.unlock() }
        progress = value
    }

    static func currentProgress() -> Progress {
        progressLock.lock(); defer { progressLock.unlock() }
        return progress
    }

    static func run(_ op: String, _ args: [String: Any]) async -> String? {
        switch op {
        case "export.readable.estimate":
            guard let (store, _) = ShadowSession.storeAndPath else { return #"{"error":"noStore"}"# }
            guard let estimate = try? await ReadableExport.rawEstimate(store: store) else { return #"{"error":"read"}"# }
            return CoreRead.json(Estimate(rows: estimate.rows, csvBytes: estimate.csvBytes,
                                          zippedBytes: estimate.zippedBytes))
        case "export.readable.write":
            guard let (store, _) = ShadowSession.storeAndPath else { return #"{"error":"noStore"}"# }
            guard let dest = args["dest"] as? String, dest.hasPrefix("/"),
                  let scratch = args["scratch"] as? String, scratch.hasPrefix("/") else { return #"{"error":"invalid"}"# }
            let includeRaw = args["includeRaw"] as? Bool ?? false
            let appVersion = args["appVersion"] as? String ?? "?"
            return await write(store: store, dest: dest, scratch: scratch, includeRaw: includeRaw,
                               includeSober: args["includeSober"] as? Bool ?? false,
                               includeMedications: args["includeMedications"] as? Bool ?? false, appVersion: appVersion)
        default:
            return nil
        }
    }

    static func write(store: WhoopStore, dest: String, scratch: String, includeRaw: Bool, includeSober: Bool = false,
                      includeMedications: Bool = false, appVersion: String,
                      now: Date = Date()) async -> String {
        let fm = FileManager.default
        let dayKey = StoreReader.localDayKey(now)
        let work = URL(fileURLWithPath: scratch, isDirectory: true)
            .appendingPathComponent("readable-\(UUID().uuidString)", isDirectory: true)
        let folder = work.appendingPathComponent("NOOP-export-\(dayKey)", isDirectory: true)
        let destURL = URL(fileURLWithPath: dest)
        note(Progress())
        defer {
            note(Progress())
            try? fm.removeItem(at: work)
        }
        do {
            let summary = try await ReadableExport.writeFolder(
                store: store, to: folder,
                options: ReadableExport.Options(includeRaw: includeRaw, includeSober: includeSober,
                                                includeMedications: includeMedications, exportedAt: now, appVersion: appVersion),
                extras: ReadableExportExtras.make(),
                progress: { done, total in note(Progress(done: done, total: total)) })
            try ReadableExport.zip(folder: folder, to: destURL)
            return CoreRead.json(Written(ok: true, files: summary.files.count,
                                         name: ReadableExport.archiveName(dayKey: dayKey)))
        } catch {
            try? fm.removeItem(at: destURL)
            return #"{"error":"write"}"#
        }
    }
}
