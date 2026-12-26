import StrandCore
import WhoopStore
import XCTest
@testable import NoopCore

/// The year in sport through the operation Android calls.
@MainActor
final class CoreYearTests: XCTestCase {
    private func dict(_ out: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testAYearItsSharedVersionAndAnEmptyOne() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        // 3 March 2025, 08:00 UTC, and every third day after it.
        let start = 1_740_988_800, now = start + 60 * 86_400
        try await store.upsertWorkouts((0..<15).map { i in
            WorkoutRow(startTs: start + i * 3 * 86_400, endTs: start + i * 3 * 86_400 + 1_800, sport: "Running", source: "manual", durationS: 1_800, energyKcal: nil,
                       avgHr: nil, maxHr: nil, strain: nil, distanceM: 5_000, zonesJSON: nil, notes: nil, steps: nil)
        }, deviceId: "my-whoop")
        func read(_ more: [String: Any]) async throws -> [String: Any] {
            try dict(await CoreYear.run("year.read", ["now": now, "timeZone": "UTC"].merging(more) { $1 }, store: store, reader: reader))
        }
        func chapter(_ page: [String: Any], _ kind: String) -> [String: Any]? {
            (page["chapters"] as? [[String: Any]])?.first { ($0["chapter"] as? [String: Any])?["kind"] as? String == kind }
        }

        let own = try await read([:])
        XCTAssertEqual((own["page"] as? [String: Any])?["year"] as? Int, 2025, "the running year without one")
        XCTAssertNil(own["emptyText"])
        let distance = try XCTUnwrap(chapter(own, "distance"))
        XCTAssertEqual((distance["chapter"] as? [String: Any])?["value"] as? Double, 75)
        XCTAssertNotNil(distance["title"] as? String)
        XCTAssertNotNil(distance["line"] as? String)
        XCTAssertEqual(chapter(own, "sport")?["nameText"] as? String, "Running")
        XCTAssertNotNil((chapter(own, "partOfDay")?["chapter"] as? [String: Any])?["hours"])

        let shared = try await read(["forSharing": true])
        XCTAssertEqual((shared["page"] as? [String: Any])?["isForSharing"] as? Bool, true)
        XCTAssertNil((chapter(shared, "partOfDay")?["chapter"] as? [String: Any])?["hours"])

        let empty = try await read(["year": 2021])
        XCTAssertEqual((empty["chapters"] as? [Any])?.count, 0)
        XCTAssertNotNil(empty["emptyText"] as? String)

        let args = await CoreYear.run("year.read", ["year": 0], store: store, reader: reader)
        XCTAssertEqual(args, #"{"error":"args"}"#)
        let unknown = await CoreYear.run("year.write", [:], store: store, reader: reader)
        XCTAssertEqual(unknown, #"{"error":"unknownOp"}"#)
    }
}
