import GRDB
import XCTest
@testable import WhoopStore

/// An imported workout the wearer removed stays away (DX23876/noop#73).
final class RemovedImportTests: XCTestCase {
    private func row(_ start: Int, _ sport: String, source: String) -> WorkoutRow {
        WorkoutRow(startTs: start, endTs: start + 1_800, sport: sport, source: source, durationS: 1_800,
                   energyKcal: 100, avgHr: 120, maxHr: 150, strain: nil, distanceM: nil, zonesJSON: nil,
                   notes: nil, steps: nil)
    }

    func testARemovedImportDoesNotComeBackUnderAnySport() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertWorkouts([row(1_000, "Walking", source: "apple-health"),
                                            row(1_500, "Running", source: "apple-health")], deviceId: "apple-health")
        let removed = try await store.removeImportedWorkout(deviceId: "apple-health", startTs: 1_000)
        XCTAssertTrue(removed)
        _ = try await store.upsertWorkouts([row(1_000, "Walking", source: "apple-health"),
                                            row(1_000, "Hiking", source: "apple-health"),
                                            row(1_500, "Running", source: "apple-health")], deviceId: "apple-health")
        let left = try await store.workouts(deviceId: "apple-health", from: 0, to: 10_000, limit: 10)
        XCTAssertEqual(left.map(\.sport), ["Running"], "the overlapping session with another start stays")
    }

    func testTheSameStartFromAnotherSourceStays() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertWorkouts([row(1_000, "Walking", source: "apple-health")], deviceId: "apple-health")
        _ = try await store.removeImportedWorkout(deviceId: "apple-health", startTs: 1_000)
        _ = try await store.upsertWorkouts([row(1_000, "Walking", source: "manual")], deviceId: "my-whoop")
        let own = try await store.workouts(deviceId: "my-whoop", from: 0, to: 10_000, limit: 10)
        XCTAssertEqual(own.count, 1)
    }

    func testOnlyTheTwoHealthStoresCanBeRemovedFrom() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertWorkouts([row(1_000, "Walking", source: "whoop")], deviceId: "my-whoop")
        let removed = try await store.removeImportedWorkout(deviceId: "my-whoop", startTs: 1_000)
        XCTAssertFalse(removed)
        let kept = try await store.workouts(deviceId: "my-whoop", from: 0, to: 10_000, limit: 10)
        XCTAssertEqual(kept.count, 1)
    }

    func testAnImportedActivityFileCanBeRemovedAndStaysAwayOnReimport() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertWorkouts([row(1_000, "Cycling", source: "activity-file")], deviceId: "activity-file")
        let removed = try await store.removeImportedWorkout(deviceId: "activity-file", startTs: 1_000)
        XCTAssertTrue(removed)
        _ = try await store.upsertWorkouts([row(1_000, "Cycling", source: "activity-file")], deviceId: "activity-file")
        let left = try await store.workouts(deviceId: "activity-file", from: 0, to: 10_000, limit: 10)
        XCTAssertEqual(left, [], "importing the same file again does not bring the session back")
    }

    func testAHealthConnectImportNeitherStoresNorReportsARemovedSession() async throws {
        let store = try await WhoopStore.inMemory()
        let input: [String: [HealthConnectRows.Row]] = ["workout": [[
            "deviceId": "health-connect".databaseValue, "startTs": 1_000.databaseValue, "sport": "Walking".databaseValue,
            "endTs": 2_800.databaseValue, "source": "health-connect".databaseValue]]]
        let first = try await HealthConnectRows.store(input, in: store.registryWriter)
        XCTAssertEqual(first["workout"]?.count, 1)
        _ = try await store.removeImportedWorkout(deviceId: "health-connect", startTs: 1_000)
        let again = try await HealthConnectRows.store(input, in: store.registryWriter)
        XCTAssertNil(again["workout"])
        let left = try await store.workouts(deviceId: "health-connect", from: 0, to: 10_000, limit: 10)
        XCTAssertEqual(left, [])
    }
}
