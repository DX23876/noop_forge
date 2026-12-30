import XCTest
import StrandAnalytics
@testable import Strand

/// Every message that asks to ease off has a sentence the alert can send, and none claims a diagnosis.
final class TrainingLoadNotifierTests: XCTestCase {
    func testEveryMessageThatHoldsBackHasASentence() {
        for message in [StrainReading.Message.tooMuchNow, .tooMuchStill, .littleRecovery, .notAtBest, .notComingBack, .getChecked] {
            let text = TrainingLoadScaleText.strain(message)
            XCTAssertNotNil(text)
            XCTAssertFalse(text?.lowercased().contains("overtrain") ?? true)
        }
        XCTAssertNil(TrainingLoadScaleText.strain(.none))
    }
}
