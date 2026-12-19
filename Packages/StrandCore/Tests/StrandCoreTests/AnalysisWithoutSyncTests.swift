import XCTest
@testable import StrandCore

final class AnalysisWithoutSyncTests: XCTestCase {
    let now: TimeInterval = 1_800_000_000

    func testHeldBackHistoryRunsThePass() {
        XCTAssertTrue(AnalysisWithoutSync.isDue(now: now, historyEmpty: true, lastSyncedAt: nil, lastPassAt: nil))
        XCTAssertTrue(AnalysisWithoutSync.isDue(now: now, historyEmpty: true, lastSyncedAt: now - 60, lastPassAt: now - 3 * 3600))
    }

    func testAFreshSyncLeavesItToTheSync() {
        XCTAssertFalse(AnalysisWithoutSync.isDue(now: now, historyEmpty: false, lastSyncedAt: now - 3600, lastPassAt: nil))
        XCTAssertFalse(AnalysisWithoutSync.isDue(now: now, historyEmpty: false, lastSyncedAt: nil, lastPassAt: nil),
                       "no sync known yet: a first sync is still to come")
    }

    func testAStaleSyncRunsThePass() {
        XCTAssertTrue(AnalysisWithoutSync.isDue(now: now, historyEmpty: false, lastSyncedAt: now - 13 * 3600, lastPassAt: nil))
    }

    func testPassesAreSpaced() {
        XCTAssertFalse(AnalysisWithoutSync.isDue(now: now, historyEmpty: true, lastSyncedAt: nil, lastPassAt: now - 3600))
        XCTAssertTrue(AnalysisWithoutSync.isDue(now: now, historyEmpty: true, lastSyncedAt: nil, lastPassAt: now - 2 * 3600))
        // A clock set back does not block the pass for good.
        XCTAssertTrue(AnalysisWithoutSync.isDue(now: now, historyEmpty: true, lastSyncedAt: nil, lastPassAt: now + 3600))
    }
}
