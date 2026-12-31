import XCTest
import StrandCore
@testable import Strand

/// The strap-sync Live Activity's words and phase (`SyncActivityCopy`). `exitBackfilling` raises
/// `lastSyncError` only when the idle watchdog ended the offload; with a longer backlog that is not all here it makes
/// "interrupted", anything else completed.
final class SyncLiveActivityStateTests: XCTestCase {

    func testCompletedWithChunksReadsSyncedWithCount() {
        let line = SyncActivityCopy.final(lastSyncError: nil, chunks: 12)
        XCTAssertEqual(line.phase, .done)
        XCTAssertEqual(line.chunks, 12)
        XCTAssertTrue(line.status.contains("12"))
        XCTAssertNil(line.detail)
    }

    func testCompletedWithNothingPulledReadsSyncedAlone() {
        let line = SyncActivityCopy.final(lastSyncError: nil, chunks: 0)
        XCTAssertEqual(line.phase, .done)
        XCTAssertFalse(line.status.contains("0"))
    }

    func testWatchdogErrorReadsInterruptedAndKeepsTheCount() {
        let line = SyncActivityCopy.final(lastSyncError: "Sync interrupted", chunks: 3)
        XCTAssertEqual(line.phase, .interrupted)
        XCTAssertEqual(line.chunks, 3)
        XCTAssertNotNil(line.detail)
    }

    func testSyncingWithNoChunksYetClaimsNoCount() {
        let line = SyncActivityCopy.syncing(chunks: 0, catchUp: nil)
        XCTAssertEqual(line.phase, .syncing)
        XCTAssertFalse(line.status.contains("0"))
        XCTAssertNil(line.detail)
    }

    func testALongerBacklogSaysHowFarItIs() {
        let line = SyncActivityCopy.syncing(chunks: 3, catchUp: HistoryCatchUp.Readout(percent: 40, reachedUnix: 1_790_000_000))
        XCTAssertEqual(line.percent, 40)
        XCTAssertTrue(line.status.contains("40"))
        XCTAssertNotNil(line.detail)
        XCTAssertNil(SyncActivityCopy.syncing(chunks: 3, catchUp: HistoryCatchUp.Readout()).percent)
    }

    func testABacklogThatIsNotAllHereIsNotSynced() {
        let line = SyncActivityCopy.final(lastSyncError: nil, chunks: 12, unfinished: HistoryCatchUp.Readout(percent: 40))
        XCTAssertEqual(line.phase, .interrupted)
        XCTAssertTrue(line.detail?.contains("40") == true)
    }
}
