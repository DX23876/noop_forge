import XCTest
@testable import StrandCore

final class CoachStoredAccessTests: XCTestCase {
    private func rows(on: Bool = false, keys: [String] = [], chatGPT: Bool = false) -> [CoachStoredAccess] {
        CoachStoredAccess.removable(coachOn: on, keyOwners: keys, signedInToChatGPT: chatGPT)
    }

    func testAStoredKeyOrSignInCanBeTakenBackWhileTheCoachIsOff() {
        XCTAssertEqual(rows(keys: ["openAI"]), [.forgetKey(owner: "openAI")])
        XCTAssertEqual(rows(chatGPT: true), [.signOut])
    }

    /// Each access goes alone: a sign-in is never taken only together with the keys, nor a key with another's.
    func testEverySavedAccessHasItsOwnRow() {
        XCTAssertEqual(rows(keys: ["openAI"], chatGPT: true), [.forgetKey(owner: "openAI"), .signOut])
        XCTAssertEqual(rows(keys: ["openAI", "gemini"], chatGPT: true),
                       [.forgetKey(owner: "openAI"), .forgetKey(owner: "gemini"), .signOut, .forgetEveryKey])
    }

    func testNothingExtraWithoutAnAccessOrWhileTheCoachIsOn() {
        XCTAssertEqual(rows(), [])
        XCTAssertEqual(rows(on: true, keys: ["openAI", "gemini"], chatGPT: true), [])
    }
}
