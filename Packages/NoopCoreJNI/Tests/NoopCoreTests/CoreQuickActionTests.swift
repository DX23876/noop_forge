import XCTest
@testable import NoopCore

/// `quickAction.workout` as Android's tile and app icon call it (`CoreQuickAction.kt`).
final class CoreQuickActionTests: XCTestCase {
    private func call(_ args: [String: Any]) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(CoreQuickAction.workout(args).utf8)) as? NSDictionary)
    }

    func testTheAnswers() throws {
        XCTAssertEqual(try call(["recent": ["Weightlifting", "Cycling"]]), ["answer": "start", "sport": "Cycling"])
        XCTAssertEqual(try call(["recent": ["Cycling"], "running": true]), ["answer": "backToRunning"])
        XCTAssertEqual(try call(["asked": "Weightlifting"]), ["answer": "strength"])
        XCTAssertEqual(try call([:]), ["answer": "choose"])
    }

    func testAnOldPressOpensNothing() {
        XCTAssertEqual(CoreQuickAction.fresh(["at": 1_000.0, "now": 1_010.0]), #"{"fresh":true}"#)
        XCTAssertEqual(CoreQuickAction.fresh(["at": 1_000.0, "now": 9_000.0]), #"{"fresh":false}"#)
        XCTAssertEqual(CoreQuickAction.fresh([:]), #"{"error":"args"}"#)
    }
}
