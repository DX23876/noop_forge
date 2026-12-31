import Foundation
import GRDB

/// Why the store could not be opened, as far as the error shows it.
///
/// Six cases, and each one claims only what SQLite or the file system said. `unreadable` is everything that can pass
/// by itself (a phone still locked, a file held by another process, a read the system refused): it is never called
/// damage and never leads to a rebuild.
///
/// Analysis migration required: no.
public struct StoreOpenProblem: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        /// The file cannot be read at the moment. Try again later, change nothing.
        case unreadable
        /// The volume has no room left.
        case diskFull
        /// Opening failed and the file records steps only a newer version of the app knows.
        case newer
        /// SQLite says the file is malformed or not a database.
        case damaged
        /// The file holds tables like ours without the record of how they were made.
        case foreign
        /// The file opened, and a step of the update did not go through.
        case migrationFailed
    }

    public var kind: Kind
    /// SQLite's extended result code, when the failure was one of SQLite's.
    public var code: Int?
    /// The migration that did not go through, when the failure came from one.
    public var step: String?

    public init(kind: Kind, code: Int? = nil, step: String? = nil) {
        self.kind = kind
        self.code = code
        self.step = step
    }

    /// Whether waiting cannot help: the wearer has to be told and has to decide.
    public var lasts: Bool { kind != .unreadable }

    /// Whether carrying the rows into a new file can help. Not when the file cannot be read right now, and not when
    /// the volume is full: there the file itself is fine.
    public var canRebuild: Bool { kind != .unreadable && kind != .diskFull }

    /// One word for the log and the problem report, for example `migrationFailed/1/v120-x`. Holds no path.
    public var diagnosticCode: String {
        [kind.rawValue, code.map(String.init), step].compactMap { $0 }.joined(separator: "/")
    }

    /// Free bytes below which a failed write counts as a full volume.
    static let fullBelow: Int64 = 8 * 1_048_576

    /// Reads the kind from what an open threw.
    /// - Parameters:
    ///   - migrating: the file had opened and its migrations were running.
    ///   - unknownSteps: the file records migrations this build does not know (and no sibling app of ours wrote).
    ///   - freeBytes: free space of the file's volume, nil when unknown.
    static func classify(_ error: Error, migrating: Bool, step: String? = nil, unknownSteps: Bool = false,
                         freeBytes: Int64? = nil) -> StoreOpenProblem {
        if error is StoreForeignFileError { return StoreOpenProblem(kind: .foreign) }
        if let error = error as? DatabaseError {
            let code = Int(error.extendedResultCode.rawValue)
            switch error.resultCode {
            case .SQLITE_FULL:
                return StoreOpenProblem(kind: .diskFull, code: code)
            case .SQLITE_IOERR:
                let full = freeBytes.map { $0 < fullBelow } ?? false
                return StoreOpenProblem(kind: full ? .diskFull : .unreadable, code: code)
            case .SQLITE_CORRUPT, .SQLITE_NOTADB:
                return StoreOpenProblem(kind: .damaged, code: code, step: step)
            case .SQLITE_BUSY, .SQLITE_LOCKED, .SQLITE_CANTOPEN, .SQLITE_PERM, .SQLITE_AUTH, .SQLITE_READONLY,
                 .SQLITE_PROTOCOL, .SQLITE_NOMEM, .SQLITE_INTERRUPT:
                return StoreOpenProblem(kind: .unreadable, code: code)
            default:
                if unknownSteps { return StoreOpenProblem(kind: .newer, code: code, step: step) }
                return StoreOpenProblem(kind: migrating ? .migrationFailed : .unreadable, code: code, step: step)
            }
        }
        if isOutOfSpace(error) { return StoreOpenProblem(kind: .diskFull) }
        guard migrating else { return StoreOpenProblem(kind: .unreadable) }
        return StoreOpenProblem(kind: unknownSteps ? .newer : .migrationFailed, step: step)
    }

    static func isOutOfSpace(_ error: Error) -> Bool {
        if (error as? CocoaError)?.code == .fileWriteOutOfSpace { return true }
        if (error as? POSIXError)?.code == .ENOSPC { return true }
        if let error = error as? DatabaseError { return error.resultCode == .SQLITE_FULL }
        return false
    }
}

/// The file at the store's path has our tables and no `grdb_migrations`: another app's or another platform's
/// database put in place of ours (#222). Opening it would run the first migration into tables that exist. It is left
/// exactly where it is; the wearer decides (`StoreRescue`).
struct StoreForeignFileError: Error {}

/// What happened to the store's opens in this process, by path, for the page that tells the wearer. Kept by path
/// because a backup check opens throwaway files whose failure is nobody's business.
public enum StoreOpenStatus {
    public struct State: Sendable, Equatable {
        /// Why the latest open failed; nil once one succeeded.
        public internal(set) var problem: StoreOpenProblem?
        public internal(set) var failures = 0
        /// A store on this path was opened in this process. From then on a failed second handle is a hiccup, not a
        /// closed store, and the file is in use, so it is never rebuilt.
        public internal(set) var opened = false
    }

    private struct Entry {
        var state = State()
        var error: Error?
        var stamp: String?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var entries: [String: Entry] = [:]

    public static func state(path: String) -> State {
        lock.lock(); defer { lock.unlock() }
        return entries[path]?.state ?? State()
    }

    /// What to show, or nil. A problem that can pass by itself shows only after the page's host has seen it for
    /// `patience` seconds with the app in front: a phone that was locked a moment ago needs no page.
    public static func problemToShow(path: String, seenFor seconds: TimeInterval) -> StoreOpenProblem? {
        let state = state(path: path)
        guard !state.opened, let problem = state.problem else { return nil }
        return problem.lasts || (seconds >= patience && state.failures >= 3) ? problem : nil
    }

    /// Seconds a passing problem may last in front of the wearer before it gets a page.
    public static let patience: TimeInterval = 45

    /// Lets the next open try again after a lasting problem. Without it the background's repeated opens of an
    /// unchanged file answer with the same error at once, instead of running a long failing migration each time.
    public static func allowRetry(path: String) {
        lock.lock(); defer { lock.unlock() }
        entries[path]?.stamp = nil
    }

    /// The error to answer with instead of opening the same broken file again; nil when an open should be tried.
    static func settledError(path: String) -> Error? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[path], let stamp = entry.stamp, let error = entry.error else { return nil }
        return stamp == fileStamp(path) ? error : nil
    }

    static func failed(_ problem: StoreOpenProblem, error: Error, path: String) {
        lock.lock(); defer { lock.unlock() }
        var entry = entries[path] ?? Entry()
        entry.state.problem = problem
        entry.state.failures += 1
        entry.error = error
        entry.stamp = problem.canRebuild ? fileStamp(path) : nil
        entries[path] = entry
    }

    static func succeeded(path: String) {
        lock.lock(); defer { lock.unlock() }
        entries[path] = Entry(state: State(problem: nil, failures: 0, opened: true))
    }

    /// Back to a fresh process, for tests.
    static func forget(path: String) {
        lock.lock(); defer { lock.unlock() }
        entries[path] = nil
    }

    /// Size and time of the file and its WAL: another file, or the same one changed, reads differently.
    private static func fileStamp(_ path: String) -> String {
        ["", "-wal"].map { suffix -> String in
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path + suffix) else { return "-" }
            let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            let changed = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let node = (attributes[.systemFileNumber] as? NSNumber)?.int64Value ?? 0
            return "\(size)@\(changed)#\(node)"
        }.joined(separator: "|")
    }
}
