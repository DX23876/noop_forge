import XCTest
import NoopCore

/// #96: Android arranges the Training tab through the core (`training.layout.*`), so a layout stored on one
/// phone reads the same as `TrainingTabLayout` on the iPhone. Runs through `CoreCall.run`, so an op name the
/// dispatcher does not know fails here too.
final class CoreTrainingLayoutTests: XCTestCase {
    private struct Answer: Decodable, Equatable {
        let order: [String]
        let hidden: [String]
        let visible: [String]
        let isDefault: Bool
    }

    private func call(_ op: String, _ args: [String: Any]) async throws -> Answer {
        let json = await CoreCall.run(op, String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
        XCTAssertFalse(json.contains("error"), "\(op) answered \(json)")
        return try JSONDecoder().decode(Answer.self, from: Data(json.utf8))
    }

    func testResolveFillsInTheDefault() async throws {
        let a = try await call("training.layout.resolve", [:])
        XCTAssertEqual(a.order, ["advice", "plans", "library", "muscles", "body", "week"])
        XCTAssertEqual(a.visible, a.order)
        XCTAssertTrue(a.isDefault)
    }

    func testMoveAndHide() async throws {
        let moved = try await call("training.layout.move", ["order": ["advice", "plans", "library", "muscles", "body", "week"],
                                                            "hidden": ["advice"], "from": 5, "to": 0])
        XCTAssertEqual(moved.order, ["week", "advice", "plans", "library", "muscles", "body"])
        XCTAssertEqual(moved.visible, ["week", "plans", "library", "muscles", "body"])
        let shown = try await call("training.layout.hide", ["order": moved.order, "hidden": moved.hidden,
                                                            "section": "advice", "hidden_": false])
        XCTAssertEqual(shown.hidden, [])
    }
}
