import XCTest
@testable import WhoopStore

final class WorkoutLapDeletionTests: XCTestCase {
    func testDeletingAWorkoutTakesItsLaps() async throws {
        let store = try await WhoopStore.inMemory()
        let key = WorkoutKey(deviceId: "strap", startTs: 100, sport: "running")
        try await store.replaceWorkoutLaps([StoredWorkoutLap(index: 0, kind: "work", seconds: 60, meters: 200,
                                                             skipped: false, targetZone: 4)], key: key)
        _ = try await store.deleteWorkouts(deviceId: "strap", sport: "running", from: 100, to: 100)
        let left = try await store.workoutLaps(key: key)
        XCTAssertTrue(left.isEmpty)
    }
}
