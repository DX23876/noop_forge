import Foundation
import GRDB
import StrandCore
import WhoopStore
import XCTest

/// A backup that goes on after the wearer left the app rests, because iOS ends an app that works on at full speed
/// in the background.
final class BackupPaceTests: XCTestCase {
    /// A clock that moves a second with every look at it, so each `step()` seems to follow a second of work.
    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var time = 0.0
        private var rests: [Double] = []
        func tick() -> Double { lock.withLock { time += 1; return time } }
        func rest(_ seconds: Double) { lock.withLock { time += seconds; rests.append(seconds) } }
        var taken: [Double] { lock.withLock { rests } }
    }

    private func pace(_ clock: Clock, background: Bool) -> WorkPace {
        WorkPace(isBackground: { background }, now: { clock.tick() }, sleep: { clock.rest($0) })
    }

    func testRestsLongerThanItWorkedOnlyInTheBackground() {
        let clock = Clock()
        let away = pace(clock, background: true)
        for _ in 0..<60 { away.step() }
        XCTAssertFalse(clock.taken.isEmpty)
        XCTAssertTrue(clock.taken.allSatisfy { $0 >= WorkPace.quantumSeconds * WorkPace.restPerWorkSecond })
        XCTAssertTrue(clock.taken.allSatisfy { $0 <= WorkPace.longestRestSeconds })

        let here = Clock()
        let onScreen = pace(here, background: false)
        for _ in 0..<60 { onScreen.step() }
        XCTAssertTrue(here.taken.isEmpty)
    }

    /// Checking, copying, packing and reading back each come past the brake, and the backup is still a good one.
    func testEveryPartOfABackupRests() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("backup-pace-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("source.sqlite")
        do {
            let db = try DatabaseQueue(path: source.path)
            try db.write { db in
                try db.execute(sql: "CREATE TABLE t (id INTEGER PRIMARY KEY, v BLOB)")
                for i in 0..<20_000 { try db.execute(sql: "INSERT INTO t VALUES (?, randomblob(200))", arguments: [i]) }
            }
            try db.close()
        }
        func rests(_ work: () throws -> Void) rethrows -> Int {
            let clock = Clock()
            try WorkPace.$current.withValue(pace(clock, background: true), operation: work)
            return clock.taken.count
        }
        XCTAssertGreaterThan(rests { XCTAssertNil(DatabaseIntegrity.quickCheckFailure(atPath: source.path)) }, 0, "check")
        let copy = dir.appendingPathComponent("copy.sqlite")
        XCTAssertGreaterThan(try rests { try LiveDatabaseCopy.copy(fromPath: source.path, toPath: copy.path) }, 0, "copy")
        let dest = dir.appendingPathComponent("noop-backup-20261231-203000.noopbak")
        let manifest = BackupArchive.manifestJSON(appVersion: "1", appBuild: "1", platform: "test")
        XCTAssertGreaterThan(try rests {
            try BackupArchive.writeZip(dbURL: copy, to: dest, settingsJSON: nil, manifestJSON: manifest, scratchRoot: dir)
        }, 0, "pack")
        XCTAssertGreaterThan(rests { XCTAssertEqual(BackupArchive.verifyContents(at: dest), .verified) }, 0, "read back")
        XCTAssertEqual(BackupArchive.verifyContents(at: dest), .verified)
    }
}
