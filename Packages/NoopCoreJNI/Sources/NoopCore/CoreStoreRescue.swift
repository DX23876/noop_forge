import Foundation
import StrandCore
import WhoopStore

/// The page about a store that does not open, for Android (iPhone and Mac: `StoreProblemModel`). The host names the
/// store's file and draws what comes back; the reasons, the rebuild and every word are the core's. None of these
/// needs an open store.
///
/// - `storage.problem` `{path, seen, demo?}`: what to show now; `seen` is how many seconds the app has been in front.
/// - `storage.allowRetry` `{path}`: the next open tries the file again.
/// - `storage.copy` `{path, dest}`: the files as they are, as one ZIP.
/// - `storage.rebuild` `{path, allowEmpty}`: runs to its end; `storage.rebuildProgress` `{path}` tells how far it is.
/// - `storage.rebuildSeen` `{path}`: the wearer has read the result.
/// - `storage.kept` `{path}`: the old files earlier rebuilds set aside, for the Storage page.
/// - `storage.keptCopy` `{path, name, dest}` and `storage.keptDelete` `{path, name}`: one of them as a ZIP, or gone.
///
/// Analysis migration required: no. Rows move unchanged.
enum CoreStoreRescue {
    struct Answer: Encodable {
        var page: StoreProblemPage?
        var question: String?
        var emptyQuestion: String?
        var reportDraft: String?
        var result: StoreRebuildResult?
        /// The store is open in this process: nothing more to watch for.
        var opened = false
    }

    struct Rebuilt: Encodable {
        var ok = false
        var error: String?
        var message: String?
        /// The counts by table, for the host's log.
        var log: String?
    }

    struct Kept: Encodable {
        struct File: Encodable {
            let name: String
            /// Milliseconds since 1970.
            let at: Int64
            let bytes: Int64
        }
        let files: [File]
    }

    static func run(_ op: String, _ args: [String: Any]) async -> String? {
        guard let path = args["path"] as? String, !path.isEmpty else { return nil }
        switch op {
        case "storage.problem":
            let seen = (args["seen"] as? NSNumber)?.doubleValue ?? 0
            return CoreRead.json(answer(path: path, seen: seen, demo: args["demo"] as? String))
        case "storage.allowRetry":
            StoreOpenStatus.allowRetry(path: path)
            return #"{"ok":true}"#
        case "storage.copy":
            return copy(path, args)
        case "storage.rebuild":
            return CoreRead.json(await rebuild(path: path, allowEmpty: args["allowEmpty"] as? Bool ?? false))
        case "storage.rebuildProgress":
            let percent = StoreRescue.progress(path: path).map { Int($0 * 100) } ?? 0
            return #"{"percent":\#(percent)}"#
        case "storage.rebuildSeen":
            StoreRescue.acknowledge(path: path)
            return #"{"ok":true}"#
        case "storage.kept":
            return CoreRead.json(Kept(files: StoreRescue.keptFiles(path: path).map { file in
                Kept.File(name: file.name, at: Int64(file.keptAt.timeIntervalSince1970) * 1_000, bytes: file.bytes)
            }))
        case "storage.keptCopy":
            guard let name = args["name"] as? String, let kept = StoreRescue.keptFile(named: name, path: path) else { return nil }
            return copy(kept, args)
        case "storage.keptDelete":
            guard let name = args["name"] as? String else { return nil }
            do {
                try StoreRescue.deleteKept(named: name, path: path)
                return #"{"ok":true}"#
            } catch {
                return CoreRead.json(Rebuilt(error: "keptDelete"))
            }
        default:
            return nil
        }
    }

    private static func copy(_ path: String, _ args: [String: Any]) -> String? {
        guard let dest = args["dest"] as? String else { return nil }
        do {
            try StoreFileCopy.write(storeAt: path, to: URL(fileURLWithPath: dest))
            return #"{"ok":true}"#
        } catch {
            let code = BackupProblemText.code(writing: error)
            return CoreRead.json(Rebuilt(error: "copy", message: BackupProblemText.message(code: code, restoring: false)))
        }
    }

    static func answer(path: String, seen: TimeInterval, demo: String?) -> Answer {
        if let demo, let shown = StoreProblemDemo(name: demo) {
            switch shown {
            case .problem(let problem): return answer(problem)
            case .result(let report): return Answer(result: StoreRebuildResult(report))
            }
        }
        if let problem = StoreOpenStatus.problemToShow(path: path, seenFor: seen) { return answer(problem) }
        guard StoreOpenStatus.state(path: path).opened else { return Answer() }
        return Answer(result: StoreRescue.unreadReport(path: path).map(StoreRebuildResult.init), opened: true)
    }

    private static func answer(_ problem: StoreOpenProblem) -> Answer {
        Answer(page: StoreProblemPage(problem), question: StoreRebuildText.question(problem),
               emptyQuestion: StoreRebuildText.emptyQuestion,
               reportDraft: StoreProblemPage.reportDraft(code: problem.diagnosticCode))
    }

    static func rebuild(path: String, allowEmpty: Bool) async -> Rebuilt {
        do {
            let report = try await WhoopStore.rescue(path: path, allowEmpty: allowEmpty)
            return Rebuilt(ok: true, log: report.logLine)
        } catch let error as StoreRescueError {
            return Rebuilt(error: StoreRebuildText.code(error), message: StoreRebuildText.message(error))
        } catch {
            return Rebuilt(error: "failed", message: StoreRebuildText.message(.failed("")))
        }
    }
}
