import XCTest
@testable import StrandCore

final class StrapReadingTests: XCTestCase {
    private func signal(connected: Bool = true, trusted: Bool = true, full: Bool = true, pulse: Bool = true,
                        worn: Bool? = true, searching: Bool = false) -> StrapReadingState {
        .resolve(.init(connected: connected, trusted: trusted, fullyPaired: full, hasPulse: pulse, worn: worn,
                       searching: searching))
    }

    func testEveryStateHasItsOwnFacts() {
        XCTAssertEqual(signal(), .good)
        XCTAssertEqual(signal(full: false), .pulseOnly)
        XCTAssertEqual(signal(pulse: false), .waiting)
        XCTAssertEqual(signal(pulse: false, worn: nil), .waiting)
        XCTAssertEqual(signal(pulse: false, worn: false), .offWrist)
        XCTAssertEqual(signal(trusted: false), .connecting)
        XCTAssertEqual(signal(connected: false, searching: true), .searching)
        XCTAssertEqual(signal(searching: true), .good, "a link ends the search")
        XCTAssertEqual(signal(connected: false), .notConnected)
    }

    func testNoPulseIsNeverGoodAndAPulseBeatsAnOldTakenOff() {
        // The fault this replaces: "Missing" with "Streaming now" under it.
        for worn in [nil, true, false] as [Bool?] {
            for full in [true, false] { XCTAssertNotEqual(signal(full: full, pulse: false, worn: worn), .good) }
        }
        XCTAssertEqual(signal(worn: false), .good)
    }

    func testOnlyAMissingLinkIsUnlinked() {
        XCTAssertEqual(StrapReadingState.allCases.filter { !$0.isLinked }, [.notConnected, .searching])
    }

    func testTheLinkFollowsTheSameFacts() {
        func link(connected: Bool = true, trusted: Bool = true, full: Bool = true, searching: Bool = false) -> StrapLinkState {
            .resolve(.init(connected: connected, trusted: trusted, fullyPaired: full, hasPulse: false, searching: searching))
        }
        XCTAssertEqual(link(), .connected)
        // The pulse arrives over the open profile, which is not a pairing (#1635).
        XCTAssertEqual(link(full: false), .partlyPaired)
        XCTAssertEqual(link(trusted: false, full: false), .connecting)
        XCTAssertEqual(link(connected: false), .notConnected)
        XCTAssertEqual(link(connected: false, searching: true), .searching)
        XCTAssertEqual(link(searching: true), .connected, "a link ends the search")
        XCTAssertEqual(StrapLinkState.allCases.filter(\.needsAttention), [.connecting, .partlyPaired])
    }
}
