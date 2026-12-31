import Foundation
import XCTest
import StrandCore
import WhoopProtocol
import WhoopStore
@testable import NoopCore

/// An op that writes must not answer `ok` for a write it did not watch land.
///
/// This is the gym report of 2026-11-16 one layer out. A tick came back as saved although the store had
/// refused it, the finish then read the store and told the wearer to tick sets that were already ticked.
/// `changeDraft` was fixed where it happened; these four ops have the same shape — `try?` around the
/// write, then a flat `ok` or `true` — and each one feeds a screen that would believe it.
///
/// The refusal is real rather than mocked: the same database, opened so that SQLite rejects writes. On a
/// phone it is a busy timeout under a long backfill write, or a full disk.
final class RefusedWriteTests: XCTestCase {

    private func refusingStore() async throws -> WhoopStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("refused-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("s.sqlite").path
        _ = try await WhoopStore(path: path)     // creates and migrates the file
        return try WhoopStore.readOnly(path: path)
    }

    func testAFavouriteTheStoreRefusedIsNotAnsweredWithOk() async throws {
        let store = try await refusingStore()
        let answer = await CoreFood.run("food.setFavourite",
                                        args: ["foodId": "apple", "name": "Apple", "on": true], store: store)
        XCTAssertEqual(answer, #"{"ok":false}"#, "a star the store did not keep is not a star")
    }

    func testAHealthIdTheStoreRefusedIsNotAnsweredWithOk() async throws {
        let store = try await refusingStore()
        let answer = await CoreFood.run("food.setHealthId",
                                        args: ["id": "entry", "healthId": "uuid"], store: store)
        XCTAssertEqual(answer, #"{"ok":false}"#)
    }

    func testADayMarkedCompleteTheStoreRefusedIsNotAnsweredWithOk() async throws {
        let store = try await refusingStore()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let answer = await CoreDietPlan.run("food.planSetDayComplete",
                                            args: ["day": "2026-11-16", "complete": true],
                                            store: store, reader: reader)
        XCTAssertEqual(answer, #"{"ok":false}"#,
                       "only marked days count toward the real burn, so a lost mark changes a number later")
    }

    func testAMergeTheStoreRefusedIsNotAnsweredWithTrue() async throws {
        let store = try await refusingStore()
        let merged = await CoreTrainingLoad.decidePair(store: store, ids: ["a|1", "b|2"], merge: true)
        XCTAssertFalse(merged, "the two records are still two")
    }

    /// A good file the phone could not store is not called a bad file.
    func testAPlanTheStoreRefusedIsNotCalledUnreadable() async throws {
        let text = try await CoreTrainingExchange.planFile(store: WhoopStore.inMemory(), weekStartsOn: .monday)
        let refused = await CoreTrainingExchange.importPlan(store: try await refusingStore(), data: Data(text.utf8))
        XCTAssertEqual(refused, "notSaved")
    }

    func testACardioHistoryTheStoreRefusedIsNotAnsweredWithTrue() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("refused-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("s.sqlite").path
        let now = Int(Date().timeIntervalSince1970), start = now - 10 * 86_400
        let writable = try await WhoopStore(path: path)
        _ = try await writable.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 1_800, sport: "Running", source: "manual",
            durationS: 1_800, energyKcal: nil, avgHr: 150, maxHr: 165, strain: nil, distanceM: 5_000, zonesJSON: nil,
            notes: nil, steps: nil)], deviceId: "strap-a")
        _ = try await writable.insert(Streams(hr: (0..<1_800).map { HRSample(ts: start + $0, bpm: 150) }), deviceId: "strap-a")
        func recompute(_ store: WhoopStore) async -> Bool {
            let reader = StoreReader(store: store, activeDeviceId: "strap-a", registeredWhoopIds: [])
            return await CoreTrainingLoad.recomputeCardioHistory(reader: reader, maxHR: 180, sex: "male", dismissedWorkoutSpans: [], now: now)
        }
        let kept = await recompute(writable)
        XCTAssertTrue(kept)
        let refused = await recompute(try WhoopStore.readOnly(path: path))
        XCTAssertFalse(refused, "the loads on the page are not the ones in the store")
    }

    /// The same question asked the other way round: with a store that accepts writes, every one of them
    /// still says yes. A gate that answers no to everything would pass the four tests above.
    func testAStoreThatAcceptsWritesStillGetsAYes() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let favourite = await CoreFood.run("food.setFavourite",
                                           args: ["foodId": "apple", "name": "Apple", "on": true], store: store)
        XCTAssertEqual(favourite, #"{"ok":true}"#)
        let day = await CoreDietPlan.run("food.planSetDayComplete",
                                         args: ["day": "2026-11-16", "complete": true],
                                         store: store, reader: reader)
        XCTAssertEqual(day, #"{"ok":true}"#)
        let merged = await CoreTrainingLoad.decidePair(store: store, ids: ["a|1", "b|2"], merge: true)
        XCTAssertTrue(merged)
    }
}
