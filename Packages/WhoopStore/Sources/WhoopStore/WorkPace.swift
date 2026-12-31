import Foundation
import GRDB   // re-exports the SQLite C API

/// Lets minutes of file work rest while the app is in the background.
///
/// iOS ends an app that uses more than 80% of a core over a minute without being on screen (`cpu_resource_fatal`).
/// A backup starts on screen, but checking, copying, packing and reading back a store of 3 GB takes minutes, and it
/// ran on at full speed once the wearer left: iOS ended the app in the middle, the backup never finished, and Forge
/// was gone until it was opened again (2026-12-30: a whole day without a sync).
///
/// The work calls `step()` often and from wherever it is. On screen that costs a clock read. In the background it
/// sleeps longer than it worked, which keeps the work near 40% of a core. The one who starts the work sets `current`;
/// without it (Android, tests, a Mac) nothing changes.
public final class WorkPace: @unchecked Sendable {
    @TaskLocal public static var current: WorkPace?

    /// Seconds of work between two rests.
    public static let quantumSeconds: Double = 5
    /// Seconds of rest for each second worked.
    public static let restPerWorkSecond: Double = 1.5
    /// The clock keeps running while iOS has the app suspended, so what looks like long work may be none.
    public static let longestRestSeconds: Double = 15

    private let isBackground: @Sendable () -> Bool
    private let now: @Sendable () -> Double
    private let sleep: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var mark: Double

    public init(isBackground: @escaping @Sendable () -> Bool,
                now: @escaping @Sendable () -> Double = { Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000 },
                sleep: @escaping @Sendable (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }) {
        self.isBackground = isBackground
        self.now = now
        self.sleep = sleep
        mark = now()
    }

    /// Call between two pieces of work, each well under a second.
    public func step() {
        lock.lock()
        defer { lock.unlock() }
        let time = now()
        guard isBackground() else { mark = time; return }
        let worked = time - mark
        guard worked >= Self.quantumSeconds else { return }
        sleep(min(worked * Self.restPerWorkSecond, Self.longestRestSeconds))
        mark = now()
    }
}

extension WorkPace {
    /// Runs `body`, one long statement or several, with a `step()` every thousand operations of the database.
    func pacing<T>(_ db: Database, _ body: () throws -> T) rethrows -> T {
        let connection = db.sqliteConnection
        sqlite3_progress_handler(connection, 1_000, { context in
            if let context { Unmanaged<WorkPace>.fromOpaque(context).takeUnretainedValue().step() }
            return 0
        }, Unmanaged.passUnretained(self).toOpaque())
        defer { sqlite3_progress_handler(connection, 0, nil, nil) }
        return try body()
    }
}
