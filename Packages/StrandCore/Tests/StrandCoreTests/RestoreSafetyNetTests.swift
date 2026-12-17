import XCTest
@testable import StrandCore

/// "Undo restore" (package E, 2026-12-17): offered only after a restore that landed, while its safety copy exists, for
/// a month; a new copy replaces the old one and clears its "restored" mark.
final class RestoreSafetyNetTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "RestoreSafetyNetTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)

    func testNoUndoBeforeTheRestoreLanded() {
        RestoreSafetyNet.recordCopy(path: "/db/before-restore.noopbak", at: t0, defaults: defaults)
        XCTAssertNil(RestoreSafetyNet.offer(RestoreSafetyNet.record(defaults: defaults), now: t0, fileExists: { _ in true }))
    }

    func testUndoIsOfferedForAMonthWhileTheFileIsThere() {
        RestoreSafetyNet.recordCopy(path: "/db/before-restore.noopbak", at: t0, defaults: defaults)
        XCTAssertNil(RestoreSafetyNet.restoreLanded(at: t0.addingTimeInterval(60), defaults: defaults))
        let record = RestoreSafetyNet.record(defaults: defaults)
        XCTAssertEqual(record?.path, "/db/before-restore.noopbak")
        XCTAssertNotNil(RestoreSafetyNet.offer(record, now: t0.addingTimeInterval(86_400), fileExists: { _ in true }))
        XCTAssertNil(RestoreSafetyNet.offer(record, now: t0.addingTimeInterval(86_400), fileExists: { _ in false }),
                     "a copy that is gone cannot be put back")
        XCTAssertNil(RestoreSafetyNet.offer(record, now: t0.addingTimeInterval(31 * 86_400), fileExists: { _ in true }))
    }

    func testANewCopyStartsOverAndClearRemovesIt() {
        RestoreSafetyNet.recordCopy(path: "/db/a", at: t0, defaults: defaults)
        RestoreSafetyNet.restoreLanded(at: t0, defaults: defaults)
        RestoreSafetyNet.recordCopy(path: "/db/b", at: t0.addingTimeInterval(10), defaults: defaults)
        XCTAssertNil(RestoreSafetyNet.record(defaults: defaults)?.restoredAt)
        RestoreSafetyNet.clear(defaults: defaults)
        XCTAssertNil(RestoreSafetyNet.record(defaults: defaults))
        XCTAssertNil(RestoreSafetyNet.restoreLanded(at: t0, defaults: defaults))
        XCTAssertNil(RestoreSafetyNet.record(defaults: defaults), "no copy, nothing to mark")
    }

    func testASecondRestoreWithoutItsOwnCopyDropsTheOldOne() {
        // The undo restores the copy itself, and a restore by another way has no copy of its own: either way the
        // old copy no longer undoes the latest restore.
        RestoreSafetyNet.recordCopy(path: "/db/a", at: t0, defaults: defaults)
        RestoreSafetyNet.restoreLanded(at: t0, defaults: defaults)
        XCTAssertEqual(RestoreSafetyNet.restoreLanded(at: t0.addingTimeInterval(60), defaults: defaults), "/db/a")
        XCTAssertNil(RestoreSafetyNet.record(defaults: defaults))
    }
}
