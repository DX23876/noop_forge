import XCTest
@testable import StrandCore

final class CoachStoredAccessTests: XCTestCase {
    private func rows(on: Bool = false, key: Bool = false, chatGPT: Bool = false, another: Bool = false) -> [CoachStoredAccess] {
        CoachStoredAccess.removable(coachOn: on, selectedHasKey: key, selectedIsChatGPT: chatGPT, anotherHasKey: another)
    }

    func testAStoredKeyCanBeForgottenWhileTheCoachIsOff() {
        XCTAssertEqual(rows(key: true), [.forgetKey])
        XCTAssertEqual(rows(key: true, chatGPT: true), [.signOut])
    }

    /// A key left behind by an earlier provider is reachable too, whether or not the selected one has its own.
    func testAnotherProvidersKeyIsNeverOutOfReach() {
        XCTAssertEqual(rows(another: true), [.forgetEveryKey])
        XCTAssertEqual(rows(key: true, another: true), [.forgetKey, .forgetEveryKey])
    }

    func testNothingExtraWithoutAKeyOrWhileTheCoachIsOn() {
        XCTAssertEqual(rows(), [])
        XCTAssertEqual(rows(chatGPT: true), [])
        XCTAssertEqual(rows(on: true, key: true, another: true), [])
    }
}
