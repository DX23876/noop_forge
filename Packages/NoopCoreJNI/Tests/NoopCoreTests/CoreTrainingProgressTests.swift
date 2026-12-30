import XCTest
@testable import NoopCore
import StrandCore
import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore

final class CoreTrainingProgressTests: XCTestCase {
    private let now = 1_792_929_600

    func testLiftsAndSportsBecomeWordedTracks() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertTrainingExercises([TrainingExercise(id: "qa-press", title: "Press", mode: .weightReps, primaryMuscleId: "chest")], nowTs: now)
        let weeks = 0..<6
        try await store.upsertNativeWorkouts(weeks.map { back in
            NativeWorkout(id: UUID(), title: "Push day", startedAt: now - back * 7 * 86_400 - 7_200, endedAt: now - back * 7 * 86_400 - 3_600, plannedDay: "2026-10-26",
                routineIds: [], exercises: [NativeWorkoutExercise(exerciseId: "qa-press", sets: [.init(index: 0, weightKg: Double(80 - back * 4), reps: 5, isCompleted: true)])], tracker: nil)
        })
        _ = try await store.upsertWorkouts(weeks.map { back in
            WorkoutRow(startTs: now - back * 7 * 86_400 - 30_000, endTs: now - back * 7 * 86_400 - 28_200, sport: "Running", source: "manual", durationS: 1_800,
                energyKcal: nil, avgHr: 140, maxHr: nil, strain: nil, distanceM: 5_000, zonesJSON: nil, notes: nil, steps: nil)
        }, deviceId: "active")
        let reader = StoreReader(store: store, activeDeviceId: "active", registeredWhoopIds: [])
        let page = await CoreTrainingProgress.read(reader: reader, chosen: [], miles: false, dismissedWorkouts: [], now: now)
        let lift = try XCTUnwrap(page.tracks.first { $0.isLift }), run = try XCTUnwrap(page.tracks.first { !$0.isLift })
        XCTAssertEqual(lift.name, "Press")
        XCTAssertEqual(lift.direction, "better")
        XCTAssertEqual(lift.points.count, 6)
        XCTAssertEqual(lift.best, 5, "the heaviest session is the newest")
        XCTAssertEqual(run.modality, "foot")
        XCTAssertTrue(run.lowerIsBetter)
        XCTAssertEqual(try XCTUnwrap(run.points.last).value, 840, accuracy: 0.5)
        XCTAssertEqual(Set(page.shown), [lift.id, run.id])

        let miles = await CoreTrainingProgress.read(reader: reader, chosen: [run.id], miles: true, dismissedWorkouts: [], now: now)
        XCTAssertEqual(miles.shown, [run.id])
        XCTAssertEqual(try XCTUnwrap(miles.tracks.first { !$0.isLift }?.points.last).value, 840 * 1.609344, accuracy: 1)
    }
}
