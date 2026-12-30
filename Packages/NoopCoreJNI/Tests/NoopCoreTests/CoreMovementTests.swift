import Foundation
import WhoopStore
import XCTest
@testable import NoopCore

/// The ready programmes and the movement check as Android calls them (`plan.movement.*`). 2026-12-28 is a Monday.
final class CoreMovementTests: XCTestCase {
    private let monday = 1_798_459_200 // 2026-12-28 12:00 UTC

    private func run(_ op: String, _ args: [String: Any] = [:], _ store: WhoopStore) async throws -> [String: Any] {
        var all = args
        all["now"] = all["now"] ?? monday
        all["timeZone"] = "UTC"
        let text = await CoreMovement.run("plan.movement." + op, all, store: store)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    func testAKeptProgrammeWaitsOnItsWeekdayOnly() async throws {
        let store = try await WhoopStore.inMemory()
        let out = try await run("days", ["id": "before-bed", "days": [1]], store)
        let detail = try XCTUnwrap(out["detail"] as? [String: Any])
        let on = try XCTUnwrap(detail["weekdays"] as? [[String: Any]]).filter { $0["isOn"] as? Bool == true }
        XCTAssertEqual(on.compactMap { $0["id"] as? Int }, [1])
        XCTAssertNotNil(out["session"])
        let today = try await run("today", [:], store)
        XCTAssertEqual((today["rows"] as? [[String: Any]])?.compactMap { $0["id"] as? String }, ["before-bed"])
        let tuesday = try await run("today", ["now": monday + 86_400], store)
        XCTAssertEqual((tuesday["rows"] as? [Any])?.count, 0)
    }

    func testACheckIsKeptComparedAndDeleted() async throws {
        let store = try await WhoopStore.inMemory()
        let first = try await run("check", [:], store)
        XCTAssertNil(first["last"])
        let result: [String: Any] = ["test": "kneeToWall", "left": 9.0, "right": 9.5]
        let kept = try await run("keepCheck", ["results": [result]], store)
        XCTAssertEqual(kept["lastDay"] as? String, "2026-12-28")
        XCTAssertNotNil(kept["suggestion"])
        let gone = try await run("deleteCheck", ["day": "2026-12-28"], store)
        XCTAssertNil(gone["last"])
    }

    func testWhatIsNotKnownIsRefused() async throws {
        let store = try await WhoopStore.inMemory()
        let detail = try await run("detail", ["id": "nothing"], store)
        XCTAssertEqual(detail["error"] as? String, "args")
        let empty = try await run("keepCheck", ["results": [Any]()], store)
        XCTAssertEqual(empty["error"] as? String, "args")
    }
}
