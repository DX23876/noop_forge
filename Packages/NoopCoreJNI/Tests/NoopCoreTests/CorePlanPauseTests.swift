import XCTest
@testable import NoopCore
import WhoopStore

final class CorePlanPauseTests: XCTestCase {
    func testPausingThroughTheBridge() async throws {
        let store = try await WhoopStore.inMemory()
        func call(_ op: String, _ more: [String: Any] = [:]) async throws -> [String: Any] {
            let text = await CorePlanPause.run("plan.pause." + op, ["today": "2026-12-26", "now": 1_798_300_000, "timeZone": "UTC"].merging(more) { _, b in b }, store: store)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
        }
        let empty = try await call("read"); XCTAssertNil(empty["state"]); XCTAssertEqual((empty["reasonTexts"] as? [String: String])?["ill"], "Ill")
        let set = try await call("set", ["reason": "injured", "from": "2026-12-20", "back": "2026-12-26", "parts": ["knee"], "id": "x"])
        XCTAssertEqual(set["status"] as? String, "injured"); XCTAssertEqual(set["wayBackText"] as? String, "The first 7 days are easy, with about three quarters of your training.")
        XCTAssertTrue((set["bodyCare"] as? String)?.contains("knee") ?? false); XCTAssertNotNil(set["assumptionText"])
        XCTAssertEqual((set["headText"] as? String)?.hasPrefix("Back since"), true, "\(set["headText"] ?? "")"); XCTAssertEqual(set["followed"] as? Bool, false)
        XCTAssertFalse((set["follows"] as? [String] ?? []).isEmpty)
        let doctor = try await call("set", ["reason": "ill", "from": "2026-12-26", "id": "y", "seeDoctor": true])
        XCTAssertEqual(doctor["doctorText"] as? String, "Please see a doctor before you train again."); XCTAssertNil(doctor["planText"]); XCTAssertNil(doctor["assumptionText"])
        XCTAssertEqual(doctor["follows"] as? [String], ["Please see a doctor before you train again."], "the doctor's sentence stands alone")
        let refused = try await call("end", ["id": "y", "back": "2026-12-28"]); XCTAssertEqual(refused["refusal"] as? String, "seeDoctor")
        let dates = try await call("preview", ["reason": "other", "from": "2026-12-10", "back": "2026-12-10"]); XCTAssertEqual(dates["refusal"] as? String, "dates")
        _ = try await call("undo", ["id": "y"]); _ = try await call("undo", ["id": "x"])
        let gone = try await call("read"); XCTAssertNil(gone["state"])
        let bad = try await call("set", ["reason": "tired"]); XCTAssertEqual(bad["error"] as? String, "args")
    }
}
