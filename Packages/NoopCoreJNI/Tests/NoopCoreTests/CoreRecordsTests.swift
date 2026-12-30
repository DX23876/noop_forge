import XCTest
@testable import NoopCore
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The record day, the skill ladders and the quick counter through the operations Android calls.
@MainActor
final class CoreRecordsTests: XCTestCase {
    private func reader() async throws -> StoreReader {
        let r = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        try await r.store.upsertTrainingExercises(TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises, nowTs: 1)
        return r
    }

    private func json(_ text: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    func testWithoutDataThereIsNoCardButASentence() async throws {
        let r = try await reader()
        let page = try json(await CoreStudio.run("studio.record.today", ["final": true], reader: r))
        XCTAssertNil(page["card"])
        XCTAssertEqual((page["quiet"] as? String)?.isEmpty, false)
        XCTAssertEqual((page["attempts"] as? [Any])?.count, 0)
    }

    func testEveryDemoStateHasItsWords() async throws {
        let r = try await reader()
        for name in ["run", "lift", "body", "reached", "close", "missed"] {
            let page = try json(await CoreStudio.run("studio.record.today", ["demo": name, "sex": "female"], reader: r))
            let card = try XCTUnwrap(page["card"] as? [String: Any], name)
            XCTAssertTrue((card["photo"] as? String)?.hasSuffix("_f") == true, "\(card)")
            XCTAssertEqual((card["reasons"] as? [Any])?.count, 2)
            XCTAssertEqual(card["outcomeHead"] != nil, ["reached", "close", "missed"].contains(name))
        }
        for q in ["unwell", "tired", "planEasy", "raceClose", "notClose"] {
            let page = try json(await CoreStudio.run("studio.record.today", ["demo": q], reader: r))
            XCTAssertNil(page["card"], q); XCTAssertNotNil(page["quiet"], q)
        }
    }

    func testARunStartsWithItsAttemptAndIsCountedFromTheTap() async throws {
        let r = try await reader()
        let day = StoreReader.localDayKey(Date())
        let start = try json(await CoreStudio.run("studio.record.start", ["day": day, "demo": "run"], reader: r))
        XCTAssertEqual(start["start"] as? String, "run")
        let attempt = try XCTUnwrap(start["attempt"] as? [String: Any])
        let warm = try json(CoreRecords.live("records.live", ["attempt": attempt, "distanceM": 900, "movingS": 400]))
        XCTAssertEqual(warm["phase"] as? String, "warmUp")
        let begun = try json(CoreRecords.live("records.begin", ["attempt": attempt, "distanceM": 1_000, "movingS": 420]))
        let half = try json(CoreRecords.live("records.live", ["attempt": begun, "distanceM": 3_500, "movingS": 420 + 740]))
        XCTAssertEqual(half["phase"] as? String, "running")
        XCTAssertEqual(half["tone"] as? String, "ahead")
        XCTAssertEqual(try XCTUnwrap(half["share"] as? Double), 0.5, accuracy: 0.001)
        let lost = try json(CoreRecords.live("records.live", ["attempt": begun, "distanceM": 5_000, "movingS": 420 + 1_490]))
        XCTAssertEqual(lost["phase"] as? String, "gone")
        let done = try json(CoreRecords.live("records.live", ["attempt": begun, "distanceM": 6_010, "movingS": 420 + 1_490]))
        XCTAssertEqual(done["phase"] as? String, "finished")
    }

    func testALiftBecomesARoutine() async throws {
        let r = try await reader()
        let start = try json(await CoreStudio.run("studio.record.start", ["day": StoreReader.localDayKey(Date()), "demo": "lift"], reader: r))
        XCTAssertEqual(start["start"] as? String, "routine")
        let id = try XCTUnwrap((start["routineId"] as? String).flatMap(UUID.init))
        let routine = try await r.store.trainingRoutines().first { $0.id == id }
        XCTAssertEqual(routine?.exercises.isEmpty, false)
    }

    func testTheLaddersStartAtTheirFirstStepAndAStepCanBeTrained() async throws {
        let r = try await reader()
        let list = try json(await CoreStudio.run("studio.skills.list", [:], reader: r))
        let ladders = try XCTUnwrap(list["ladders"] as? [[String: Any]])
        XCTAssertEqual(ladders.count, 5)
        XCTAssertTrue(ladders.allSatisfy { ($0["steps"] as? [[String: Any]])?.first?["stands"] as? String == "now" })
        let names = ladders.flatMap { ($0["steps"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String } }
        XCTAssertFalse(names.contains { $0.hasPrefix("exdb:") || $0.hasPrefix("noop:") || $0.contains("(Male)") }, "\(names)")
        let start = try json(await CoreStudio.run("studio.skills.start", ["ladder": "pullUp"], reader: r))
        XCTAssertNotNil(start["routineId"], "\(start)")
        let refused = try json(await CoreStudio.run("studio.skills.add", ["ladder": "pullUp", "workoutId": "nobody"], reader: r))
        XCTAssertEqual(refused["error"] as? String, "write")
    }

    func testATapCountsOnceAndCanBeTakenBack() async throws {
        let r = try await reader()
        let now = 1_800_000_000
        let tap: [String: Any] = ["move": "pushUps", "reps": 20, "token": "one", "now": now, "timeZone": "Europe/Berlin"]
        let first = try json(await CoreRepCounter.run("counter.tap", tap, store: r.store))
        XCTAssertEqual(first["logged"] as? Bool, true)
        let again = try json(await CoreRepCounter.run("counter.tap", tap, store: r.store))
        XCTAssertEqual(again["logged"] as? Bool, false)
        func rows(_ a: [String: Any]) -> [[String: Any]] { ((a["page"] as? [String: Any])?["rows"] as? [[String: Any]]) ?? [] }
        XCTAssertEqual(rows(again).first?["total"] as? Int, 20)
        let target = try json(await CoreRepCounter.run("counter.change", ["move": "pushUps", "target": 20, "now": now, "timeZone": "Europe/Berlin"], store: r.store))
        XCTAssertEqual(rows(target).first?["met"] as? Bool, true)
        let gone = try json(await CoreRepCounter.run("counter.undo", ["id": "one", "now": now, "timeZone": "Europe/Berlin"], store: r.store))
        XCTAssertEqual(rows(gone).first?["total"] as? Int, 0)
        XCTAssertNil((gone["page"] as? [String: Any])?["undo"])
        let bad = try json(await CoreRepCounter.run("counter.tap", ["move": "pushUps", "reps": 0, "token": "x"], store: r.store))
        XCTAssertEqual(bad["logged"] as? Bool, false)
    }
}
