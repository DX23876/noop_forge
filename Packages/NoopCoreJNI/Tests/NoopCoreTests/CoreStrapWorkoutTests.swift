import XCTest
@testable import NoopCore

/// The `strapWorkout.*` operations as Android's tap handler calls them (`CoreStrapWorkout.kt`).
final class CoreStrapWorkoutTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any]) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(CoreStrapWorkout.run(op, args).utf8)) as? NSDictionary)
    }

    func testTheAnswerCarriesItsBuzzes() throws {
        XCTAssertEqual(try call("strapWorkout.answer", ["now": 100.0, "running": false]), ["answer": "start", "buzzes": 1])
        XCTAssertEqual(try call("strapWorkout.answer", ["now": 5_000.0, "running": true, "startedByTapAt": 100.0]),
                       ["answer": "finish", "buzzes": 3])
        XCTAssertEqual(try call("strapWorkout.answer", ["now": 5_004.0, "running": true, "stopTappedAt": 5_000.0,
                                                        "stopWorkoutStart": 100.0, "stopPausedAt": 5_000.0]),
                       ["answer": "goOn", "buzzes": 1])
        XCTAssertEqual(try call("strapWorkout.answer", ["now": 100.0, "running": false, "busy": true]),
                       ["answer": "nothing", "buzzes": 0])
        XCTAssertEqual(try call("strapWorkout.answer", [:]), ["error": "args"])
    }

    func testAHeldFinishIsSettled() throws {
        let stop: [String: Any] = ["stopTappedAt": 5_000.0, "stopWorkoutStart": 100.0, "stopPausedAt": 5_000.0,
                                   "workoutStart": 100.0, "pausedAt": 5_000.0, "activeSeconds": 4_900.0]
        func at(_ now: Double) throws -> NSDictionary {
            try call("strapWorkout.settle", stop.merging(["now": now]) { $1 })
        }
        XCTAssertEqual(try at(5_005), ["settlement": "wait"])
        XCTAssertEqual(try at(5_010), ["settlement": "finish"])
        XCTAssertEqual(try call("strapWorkout.settle", ["now": 1.0]), ["error": "args"])
    }

    func testTheSportAndTheLimits() throws {
        XCTAssertEqual(try call("strapWorkout.sport", ["chosen": "", "recent": ["Weightlifting", "Cycling"]]), ["sport": "Cycling"])
        XCTAssertEqual(try call("strapWorkout.limits", [:]), ["undoSeconds": 10, "readySeconds": 1_800])
    }
}
