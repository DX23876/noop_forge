import XCTest
@testable import WhoopProtocol

final class LinkRecoveryTests: XCTestCase {

    // MARK: The pause after refused pairing

    private func retry(paused: Bool = true, connected: Bool = false, ended: Bool = false, outstanding: Bool = false,
                       since: TimeInterval?) -> TimeInterval? {
        LinkRecovery.pausedRetryDelay(paused: paused, connected: connected, endedByWearer: ended,
                                      requestOutstanding: outstanding, sinceLastTry: since, floor: 600)
    }

    func testADropInsideTheFloorPlansTheNextTryAtItsEnd() {
        XCTAssertEqual(retry(since: 12), 588)
        XCTAssertEqual(retry(since: 0), 600)
        XCTAssertEqual(retry(since: 599.9), 1)
        XCTAssertEqual(retry(since: -86_400), 600, "a clock set back never lengthens the wait")
    }

    func testNothingIsPlannedWithoutNeed() {
        XCTAssertNil(retry(paused: false, since: 12))
        XCTAssertNil(retry(connected: true, since: 12))
        XCTAssertNil(retry(ended: true, since: 12))
        XCTAssertNil(retry(outstanding: true, since: 12))
        XCTAssertNil(retry(since: nil))
    }

    // MARK: A scan when the app leaves the screen

    private func replaces(scanning: Bool = true, listing: Bool = false, deciding: Bool = false, connected: Bool = false,
                          ended: Bool = false, byWearer: Bool = false, selected: Bool = false, last: Bool = true) -> Bool {
        LinkRecovery.replacesScanOffScreen(scanning: scanning, listing: listing, deciding: deciding, connected: connected,
                                           endedByWearer: ended, startedByWearer: byWearer, hasSelectedStrap: selected,
                                           hasLastStrap: last)
    }

    func testAReconnectScanBecomesARequestForTheKnownStrap() {
        XCTAssertTrue(replaces())
        XCTAssertTrue(replaces(selected: true, last: false))
        XCTAssertTrue(replaces(byWearer: true, selected: true))
    }

    func testTheWearersSearchForAnotherStrapIsLeftAlone() {
        XCTAssertFalse(replaces(byWearer: true, selected: false, last: true))
        XCTAssertFalse(replaces(listing: true, selected: true))
        XCTAssertFalse(replaces(deciding: true, selected: true))
    }

    func testNoScanNoStrapOrNoNeedChangesNothing() {
        XCTAssertFalse(replaces(scanning: false))
        XCTAssertFalse(replaces(selected: false, last: false))
        XCTAssertFalse(replaces(connected: true))
        XCTAssertFalse(replaces(ended: true))
    }

    // MARK: The wait after a request that failed at once

    func testTheFirstWaitHoldsBackgroundTimeAndEndsOnce() {
        var wait = ReconnectWait()
        let plan = wait.begin(full: 30, onScreen: false)
        XCTAssertEqual(plan.seconds, 30)
        XCTAssertTrue(plan.holdsBackgroundTime)
        XCTAssertTrue(wait.finish(plan.id, timeTakenBack: true))
        XCTAssertFalse(wait.finish(plan.id), "the timer after the background time ended asks no second time")
    }

    func testRequestsThatKeepFailingAreShortThenSlowAndNeverWithoutPause() {
        var wait = ReconnectWait()
        XCTAssertTrue(wait.finish(wait.begin(full: 30, onScreen: false).id, timeTakenBack: true))
        var seconds: [TimeInterval] = []
        for _ in 0..<5 {
            let plan = wait.begin(full: 30, onScreen: false)
            XCTAssertFalse(plan.holdsBackgroundTime)
            seconds.append(plan.seconds)
            XCTAssertTrue(wait.finish(plan.id))
        }
        XCTAssertEqual(seconds, [5, 5, 5, 30, 30])
    }

    func testARequestThatHeldOrTheScreenStartsOver() {
        for onScreen in [false, true] {
            var wait = ReconnectWait()
            XCTAssertTrue(wait.finish(wait.begin(full: 30, onScreen: false).id, timeTakenBack: true))
            if !onScreen { wait.requestHeld() }
            let plan = wait.begin(full: 30, onScreen: onScreen)
            XCTAssertEqual(plan.seconds, 30)
            XCTAssertTrue(plan.holdsBackgroundTime)
        }
    }

    func testACalledOffOrReplacedWaitAsksForNothing() {
        var wait = ReconnectWait()
        let first = wait.begin(full: 30, onScreen: false)
        let second = wait.begin(full: 30, onScreen: false)
        XCTAssertFalse(wait.finish(first.id))
        XCTAssertTrue(wait.isRunning)
        wait.cancel()
        XCTAssertFalse(wait.isRunning)
        XCTAssertFalse(wait.finish(second.id))
    }
}
