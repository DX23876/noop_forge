import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// Medals and suggestions through the operations Android calls.
@MainActor
final class CoreMedalsTests: XCTestCase {
    private func dict(_ run: () async -> String) async throws -> [String: Any] {
        let out = await run()
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testAReachedGoalAndARecordAreMedalsAndSeenOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let now = Int(Date().timeIntervalSince1970), week = 7 * 86_400
        let rows = [4, 3, 2, 1, 0].map { back in
            WorkoutRow(startTs: now - back * week - 7200, endTs: now - back * week - 5400, sport: "Running", source: "manual",
                       durationS: 1800, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: back == 0 ? 9000 : 6000,
                       zonesJSON: nil, notes: nil, steps: nil)
        }
        try await store.upsertWorkouts(rows, deviceId: "my-whoop")
        let goal = CoachGoal(kind: .custom, title: "First race")
        try await CoreGoalState.change(store: store) { context in
            guard !context.goals.goals.contains(where: { $0.id == goal.id }) else { return }
            context.goals.commit(goal)
            context.goals.markAchieved(goal.id)
        }

        let args: [String: Any] = ["now": now, "timeZone": "UTC"]
        let read = try await dict { await CoreMedals.run("medals.read", args, store: store, reader: reader) }
        let ids = try XCTUnwrap(read["newIds"] as? [String])
        XCTAssertEqual(Set(ids), ["goal.\(goal.id.uuidString)", "record.distance.running"])
        let groups = try XCTUnwrap(read["groups"] as? [[String: Any]])
        XCTAssertEqual(groups.map { $0["group"] as? String }, ["records", "goals", "weeks"])
        let record = try XCTUnwrap((groups[0]["medals"] as? [[String: Any]])?.first)
        XCTAssertEqual((record["medal"] as? [String: Any])?["value"] as? Double, 9)
        XCTAssertEqual(record["subjectText"] as? String, "Running")

        let seen = await CoreMedals.run("medals.seen", ["ids": ids], store: store, reader: reader)
        XCTAssertEqual(seen, #"{"ok":true}"#)
        let again = try await dict { await CoreMedals.run("medals.read", args, store: store, reader: reader) }
        XCTAssertEqual(again["newIds"] as? [String], [])

        let board = try await dict { await CoreMedals.run("quests.read", args, store: store, reader: reader) }
        XCTAssertNotNil(board["weekStart"])
        XCTAssertNotNil(board["quests"])
        let wrong = await CoreMedals.run("quests.choose", ["kind": "x", "choice": "accepted"], store: store, reader: reader)
        XCTAssertEqual(wrong, #"{"error":"args"}"#)
    }
}
