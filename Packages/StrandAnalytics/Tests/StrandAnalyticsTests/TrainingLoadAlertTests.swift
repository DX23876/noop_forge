import XCTest
@testable import StrandAnalytics

/// The Training Load alert posts once per hard stretch and never while off.
final class TrainingLoadAlertTests: XCTestCase {
    func testOneAlertPerStretch() {
        var open = false
        var posted = 0
        for tooMuch in [false, true, true, true, false, true, false] {
            let decision = TrainingLoadAlert.decide(enabled: true, tooMuch: tooMuch, episodeOpen: open)
            if decision.notify { posted += 1 }
            open = decision.episodeOpen
        }
        XCTAssertEqual(posted, 2)
    }

    /// Off means silent, and the stretch is still tracked, so switching on in the middle does not post for it.
    func testOffIsSilentAndKeepsTrack() {
        let off = TrainingLoadAlert.decide(enabled: false, tooMuch: true, episodeOpen: false)
        XCTAssertFalse(off.notify)
        XCTAssertTrue(off.episodeOpen)
        XCTAssertFalse(TrainingLoadAlert.decide(enabled: true, tooMuch: true, episodeOpen: off.episodeOpen).notify)
    }
}
