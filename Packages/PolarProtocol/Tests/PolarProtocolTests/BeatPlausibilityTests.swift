import XCTest
@testable import PolarProtocol

/// A strap that cannot say whether it touches skin still gives itself away: off the body its beat intervals no longer
/// fit its own heart rate (DX23876/noop_forge#127). The Kotlin copy runs the same cases (`BeatPlausibilityTest`).
final class BeatPlausibilityTests: XCTestCase {
    /// The packets of the report: 66/849 and 119/505 fit, 69/311 and 69/314 do not.
    func testTheReportedPackets() {
        XCTAssertFalse(BeatPlausibility.tooShort(rrMs: 849, bpm: 66))
        XCTAssertFalse(BeatPlausibility.tooShort(rrMs: 505, bpm: 119))
        XCTAssertFalse(BeatPlausibility.tooShort(rrMs: 973, bpm: 66))
        XCTAssertTrue(BeatPlausibility.tooShort(rrMs: 311, bpm: 69))
        XCTAssertTrue(BeatPlausibility.tooShort(rrMs: 314, bpm: 69))
        XCTAssertFalse(BeatPlausibility.tooShort(rrMs: 311, bpm: 0))
    }

    func testThreeShortBeatsAreReportedOnce() {
        var check = BeatPlausibility()
        XCTAssertNil(check.packet(bpm: 66, rrMs: [849]))
        XCTAssertNil(check.packet(bpm: 69, rrMs: [311, 314]))
        XCTAssertNotNil(check.packet(bpm: 69, rrMs: [311]))
        XCTAssertNil(check.packet(bpm: 69, rrMs: [311, 314, 311]), "one line per stretch")
    }

    /// Single early beats, one now and then, are a heart's and not a loose strap's.
    func testRareEarlyBeatsStayQuiet() {
        var check = BeatPlausibility()
        for i in 0..<600 { XCTAssertNil(check.packet(bpm: 60, rrMs: i % 20 == 0 ? [560] : [1_000])) }
    }

    func testASecondStretchIsReportedAgain() {
        var check = BeatPlausibility()
        XCTAssertNotNil(check.packet(bpm: 69, rrMs: [311, 314, 311]))
        for _ in 0..<BeatPlausibility.window { XCTAssertNil(check.packet(bpm: 69, rrMs: [870])) }
        XCTAssertNotNil(check.packet(bpm: 69, rrMs: [311, 314, 311]))
    }
}
