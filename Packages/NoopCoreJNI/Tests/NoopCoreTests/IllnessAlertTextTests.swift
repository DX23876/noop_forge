import StrandAnalytics
import XCTest
@testable import NoopCore

/// The heads-up's words, one text for the iPhone's banner and notification and for Android's: the engine's English
/// `copy` reached Android's messages until 2026-12-27.
final class IllnessAlertTextTests: XCTestCase {
    func testEachRaisedMessageHasItsOwnWordsAndNamesTheSignals() {
        let raised = IllnessHintText.alert(message: .raised, signals: ["RHR +6", "HRV −22%"])
        XCTAssertTrue(raised.contains("RHR +6, HRV −22%"), raised)
        let unwell = IllnessHintText.alert(message: .alreadyUnwell, signals: [])
        let agree = IllnessHintText.alert(message: .alreadyUnwellAgree, signals: [])
        XCTAssertEqual(Set([raised, unwell, agree]).count, 3)
    }

    func testOnlySignalsThatMovedGetALabelAndTheTemperatureFollowsTheUnit() {
        let deltas = IllnessSignalReading.Deltas(restingHRUp: 6, hrvDownPercent: nil, skinTempUp: 0.5, respirationUp: false)
        let celsius = IllnessHintText.labels(deltas, fahrenheit: false)
        XCTAssertEqual(Set(celsius.keys), ["restingHR", "skinTemp"])
        XCTAssertTrue(celsius["restingHR"]?.contains("6") ?? false)
        XCTAssertNotEqual(celsius["skinTemp"], IllnessHintText.labels(deltas, fahrenheit: true)["skinTemp"])
    }
}
