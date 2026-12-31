import Foundation
import GRDB
#if canImport(Darwin)
import Darwin
#elseif canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif

/// Builds a new store from what can still be read of one that no longer opens.
///
/// Runs only after the wearer confirmed it, and only inside the open gate, so nothing else opens the file meanwhile.
/// The order keeps a whole store at the path at every moment:
///
/// 1. The old file and its WAL are copied; only the copy is ever read, so nothing here can write to the original.
/// 2. The new store is built in a work file (`StoreRescueCopy`).
/// 3. The report is written, then the finished work file is renamed to `<store>.rescued-<stamp>`. From that name on
///    the rescue counts as finished; stopped earlier, it left only files the next attempt throws away.
/// 4. The old file gets the second name `<store>.kept-<stamp>`, its WAL moves along, and the new file takes the path.
///    Stopped in here, the next open does the rest (`finishPendingSwap`).
///
/// The old file stays until the wearer deletes it (`deleteKept`).
///
/// Analysis migration required: no. Stored rows move unchanged, with their cursors.
public enum StoreRescue {
    private static let files = FileManager.default

    /// How far a running rescue has come, 0 to 1, or nil when none runs. Judged by the size of the work file
    /// against the old one, which needs no count of anything.
    public static func progress(path: String) -> Double? {
        lock.lock(); defer { lock.unlock() }
        guard let running, running.path == path else { return nil }
        guard running.bytes > 0 else { return 0 }
        return min(0.98, Double(size(workPath(path))) / Double(running.bytes))
    }

    private struct Running { let path: String; let bytes: Int64 }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var running: Running?

    /// Free bytes a rescue of the store at `path` asks for: the new file, the copy it reads from (free on Apple's
    /// file system, which clones) and a reserve.
    public static func bytesNeeded(path: String) -> Int64 {
        let source = size(path) + size(path + "-wal")
        #if canImport(Darwin)
        let copies = source + source / 5
        #else
        let copies = source * 2 + source / 5
        #endif
        return copies + 100 * 1_048_576
    }

    /// The outcome of the last finished rescue at `path` until `acknowledge` is called, so the wearer reads it also
    /// when the app was stopped before it could be shown.
    public static func unreadReport(path: String) -> StoreRescueReport? {
        guard let data = files.contents(atPath: reportPath(path)),
              let report = try? JSONDecoder().decode(StoreRescueReport.self, from: data), !report.keptFile.isEmpty else { return nil }
        let folder = (path as NSString).deletingLastPathComponent
        let kept = (folder as NSString).appendingPathComponent(report.keptFile)
        // Written before the swap: without the kept file, or with the new one still waiting, it has not happened.
        guard files.fileExists(atPath: kept), pending(path) == nil else { return nil }
        return report
    }

    public static func acknowledge(path: String) { try? files.removeItem(atPath: reportPath(path)) }

    // MARK: - The run

    static func run(path: String, allowEmpty: Bool, freeBytes: Int64? = nil, stopBeforeSwap: Bool = false) throws -> StoreRescueReport {
        try finish("pending") { try finishPendingSwap(at: path) }
        let state = StoreOpenStatus.state(path: path)
        guard !state.opened, state.problem?.canRebuild == true, files.fileExists(atPath: path) else {
            throw StoreRescueError.notNow
        }
        let needed = bytesNeeded(path: path)
        if let free = freeBytes ?? freeSpace(path), free < needed {
            throw StoreRescueError.notEnoughSpace(needed: needed, free: free)
        }
        lock.lock()
        running = Running(path: path, bytes: size(path) + size(path + "-wal"))
        lock.unlock()
        defer { lock.lock(); running = nil; lock.unlock() }

        discardUnfinished(path)
        acknowledge(path: path)
        do {
            var report = try build(path: path)
            // Nothing readable: the wearer decides once more before an empty store takes the place.
            if report.carriedTotal == 0 {
                guard allowEmpty else { throw StoreRescueError.nothingReadable }
                report.startedEmpty = true
            }
            let stamp = freeStamp(path)
            report.keptFile = (keptPath(path, stamp) as NSString).lastPathComponent
            try JSONEncoder().encode(report).write(to: URL(fileURLWithPath: reportPath(path)), options: .atomic)
            // On disk before its name says it is finished, or a power cut could leave a torn store.
            let file = try FileHandle(forUpdating: URL(fileURLWithPath: workPath(path)))
            try file.synchronize()
            try file.close()
            try move(workPath(path), to: path + rescuedMark + stamp)
            discardUnfinished(path)
            if !stopBeforeSwap { try finishPendingSwap(at: path) }
            return report
        } catch {
            if pending(path) == nil {
                discardUnfinished(path)
                acknowledge(path: path)
            }
            if let error = error as? StoreRescueError { throw error }
            if StoreOpenProblem.isOutOfSpace(error) {
                throw StoreRescueError.notEnoughSpace(needed: needed, free: freeSpace(path) ?? 0)
            }
            throw StoreRescueError.failed(cause(error))
        }
    }

    /// Copies the old file and fills the work file from the copy. First with the schema the old file had, so the
    /// remaining migrations convert its rows as an update would; when that does not work out, with today's schema
    /// and the columns both have.
    private static func build(path: String) throws -> StoreRescueReport {
        let copy = copyPath(path)
        try files.copyItem(atPath: path, toPath: copy)
        if size(path + "-wal") > 0 { try files.copyItem(atPath: path + "-wal", toPath: copy + "-wal") }
        try StoreRescueCopy.extendToHeaderSize(copy)
        do {
            return try StoreRescueCopy.run(from: copy, into: workPath(path), stepwise: true)
        } catch {
            if StoreOpenProblem.isOutOfSpace(error) { throw error }
            for suffix in sidecars { try? files.removeItem(atPath: workPath(path) + suffix) }
            return try StoreRescueCopy.run(from: copy, into: workPath(path), stepwise: false)
        }
    }

    // MARK: - The swap

    /// Puts a finished new store in place, or goes on where that was interrupted. Does nothing when none waits.
    static func finishPendingSwap(at path: String) throws {
        guard let stamp = pending(path) else { return }
        let kept = keptPath(path, stamp)
        if files.fileExists(atPath: path), !files.fileExists(atPath: kept) {
            // A second name for the same file, so the path is never empty; Android's sandbox refuses links.
            do { try files.linkItem(atPath: path, toPath: kept) } catch { try move(path, to: kept) }
        }
        // The old WAL must be gone from the path before the new file is there: SQLite would replay it into it.
        for suffix in ["-wal", "-shm"] where files.fileExists(atPath: path + suffix) {
            try move(path + suffix, to: kept + suffix)
        }
        leaveOutOfDeviceBackup(kept)
        try move(path + rescuedMark + stamp, to: path)
    }

    /// The kept file can be gigabytes, and iCloud, Finder and Time Machine would copy it on top of the store.
    private static func leaveOutOfDeviceBackup(_ kept: String) {
        #if canImport(Darwin)
        for suffix in sidecars where files.fileExists(atPath: kept + suffix) {
            var url = URL(fileURLWithPath: kept + suffix)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        #endif
    }

    // MARK: - The kept files

    /// The files earlier rebuilds left beside the store at `path`, newest first. Only names a rebuild gives count.
    public static func keptFiles(path: String) -> [KeptStoreFile] {
        siblings(path).compactMap { name -> KeptStoreFile? in
            guard let kept = keptFile(named: name, path: path), let at = keptAt(name, path: path) else { return nil }
            let bytes = sidecars.reduce(Int64(0)) { $0 + size(kept + $1) }
            return KeptStoreFile(name: name, keptAt: at, bytes: bytes)
        }
        .sorted { ($0.keptAt, $0.name) > ($1.keptAt, $1.name) }
    }

    /// Where the kept file called `name` lies, or nil when that is not the name of one beside the store at `path`.
    public static func keptFile(named name: String, path: String) -> String? {
        guard keptAt(name, path: path) != nil else { return nil }
        let folder = (path as NSString).deletingLastPathComponent
        let kept = (folder as NSString).appendingPathComponent(name)
        // A folder or a link of that name is none of ours.
        let type = (try? files.attributesOfItem(atPath: kept))?[.type] as? FileAttributeType
        return type == .typeRegular ? kept : nil
    }

    /// Deletes one kept file for good, with its log. Only after the wearer confirmed it. Refuses any other name, while
    /// a rescue runs or waits to be finished, and when no store is at the path: the kept file may then be all there is.
    public static func deleteKept(named name: String, path: String) throws {
        // Held to the end, so no rescue starts meanwhile.
        lock.lock(); defer { lock.unlock() }
        guard running == nil, pending(path) == nil, files.fileExists(atPath: path),
              let kept = keptFile(named: name, path: path) else { throw StoreRescueError.notNow }
        do {
            try files.removeItem(atPath: kept)
            for suffix in sidecars.dropFirst() where files.fileExists(atPath: kept + suffix) {
                try files.removeItem(atPath: kept + suffix)
            }
        } catch {
            throw StoreRescueError.failed(cause(error))
        }
    }

    /// When the file called `name` was set aside, read from its stamp (`freeStamp`: seconds, and `-2` for a second
    /// one in the same second); nil for any other name.
    private static func keptAt(_ name: String, path: String) -> Date? {
        let prefix = (keptPath(path, "") as NSString).lastPathComponent
        guard name.hasPrefix(prefix) else { return nil }
        let parts = name.dropFirst(prefix.count).split(separator: "-", omittingEmptySubsequences: false)
        let digitsOnly = parts.allSatisfy { part in !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }
        guard digitsOnly, parts.count <= 2, let seconds = Int(parts[0]) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    /// The stamp of a finished new store that is not in place yet.
    private static func pending(_ path: String) -> String? {
        let prefix = (path as NSString).lastPathComponent + rescuedMark
        return siblings(path).filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
            .filter { !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isNumber || $0 == "-") } }.sorted().last
    }

    /// Replaces `to` in one step, as `rename(2)` does.
    private static func move(_ from: String, to: String) throws {
        guard rename(from, to) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    private static func freeStamp(_ path: String) -> String {
        let base = String(Int(Date().timeIntervalSince1970))
        var stamp = base
        var turn = 1
        while files.fileExists(atPath: keptPath(path, stamp)) {
            turn += 1
            stamp = "\(base)-\(turn)"
        }
        return stamp
    }

    // MARK: - Why an open failed

    /// `StoreOpenProblem.classify` with what the file itself can add: the step that did not go through and whether
    /// it records steps of a newer version.
    static func diagnose(_ error: Error, path: String, migrating: Bool) -> StoreOpenProblem {
        var step: String?
        var unknown = false
        if migrating, let queue = try? DatabaseQueue(path: path) {
            defer { try? queue.close() }
            let migrator = WhoopStore.makeMigrator()
            let applied = (try? queue.read { db in try migrator.appliedIdentifiers(db) }) ?? []
            let known = migrator.migrations
            if !applied.isEmpty { step = known.first { !applied.contains($0) } }
            unknown = !applied.subtracting(known).subtracting(UpstreamMigrationBridge.upstreamOnly).isEmpty
        }
        return StoreOpenProblem.classify(error, migrating: migrating, step: step, unknownSteps: unknown,
                                         freeBytes: freeSpace(path))
    }

    /// A cause for the log without a path.
    private static func cause(_ error: Error) -> String {
        if let error = error as? DatabaseError {
            return "sqlite \(error.extendedResultCode.rawValue) \(error.message ?? "")"
        }
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }

    private static func finish<T>(_ what: String, _ body: () throws -> T) throws -> T {
        do { return try body() } catch { throw StoreRescueError.failed("\(what): \(cause(error))") }
    }

    // MARK: - Names and sizes

    private static let rescuedMark = ".rescued-"
    private static let sidecars = ["", "-wal", "-shm", "-journal"]

    static func workPath(_ path: String) -> String { path + ".rescue-new" }
    static func copyPath(_ path: String) -> String { path + ".rescue-copy" }
    static func keptPath(_ path: String, _ stamp: String) -> String { path + ".kept-" + stamp }
    private static func reportPath(_ path: String) -> String { path + ".rescue-report" }

    /// Throws away the work file and the reading copy of a rescue that did not finish. Never the old file.
    private static func discardUnfinished(_ path: String) {
        for base in [workPath(path), copyPath(path)] {
            for suffix in sidecars { try? files.removeItem(atPath: base + suffix) }
        }
    }

    private static func siblings(_ path: String) -> [String] {
        (try? files.contentsOfDirectory(atPath: (path as NSString).deletingLastPathComponent)) ?? []
    }

    private static func size(_ path: String) -> Int64 {
        let attributes = try? files.attributesOfItem(atPath: path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func freeSpace(_ path: String) -> Int64? {
        let folder = (path as NSString).deletingLastPathComponent
        let attributes = try? files.attributesOfFileSystem(forPath: folder)
        return (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
    }
}

/// An old store file a rebuild set aside.
public struct KeptStoreFile: Equatable, Sendable, Identifiable {
    public let name: String
    public let keptAt: Date
    /// With its log.
    public let bytes: Int64
    public var id: String { name }

    public init(name: String, keptAt: Date, bytes: Int64) {
        self.name = name
        self.keptAt = keptAt
        self.bytes = bytes
    }
}
