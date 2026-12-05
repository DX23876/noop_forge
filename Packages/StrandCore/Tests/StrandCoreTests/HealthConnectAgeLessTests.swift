import XCTest
@testable import StrandCore
import WhoopProtocol
import WhoopStore

/// AgeLess banks zone minutes from Health Connect workouts the same way as strap-recorded ones: a session with raw
/// heart rate on the strap counts, and a session without any raw samples is skipped rather than counted as zero.
final class HealthConnectAgeLessTests: XCTestCase {
    private let strapId = "my-whoop"
    private let computedId = "my-whoop-noop"
    private let t0 = 1_800_000_000 // a fixed instant; the window is wide enough for every session below
    private let restingHR = 60.0
    private let maxHR = 185.0

    private func workout(_ start: Int, _ end: Int, sport: String) -> WorkoutRow {
        WorkoutRow(startTs: start, endTs: end, sport: sport, source: WorkoutSource.healthConnectSource,
                   durationS: Double(end - start), energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                   distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
    }

    func testHealthConnectWorkoutWithHeartRateIsCountedAndOneWithoutIsSkipped() async throws {
        let store = try await WhoopStore.inMemory()
        let withHR = workout(t0, t0 + 1_800, sport: "Running")          // 30 min, strap HR at 175 bpm (zone 4-5)
        let withoutHR = workout(t0 + 7_200, t0 + 9_000, sport: "Walking") // 30 min, no strap samples at all
        _ = try await store.upsertWorkouts([withHR, withoutHR], deviceId: WorkoutSource.healthConnectSource)

        // Raw strap HR for the first session only: one reading a second across its 30 minutes.
        let hr = (t0..<(t0 + 1_800)).map { HRSample(ts: $0, bpm: 175) }
        try await store.insert(Streams(hr: hr), deviceId: strapId)

        // Both sessions are read from the workout source list, so AgeLess sees them.
        let intervals = try await DailyAnalysis.healthspanWorkouts(store: store, strapId: strapId, computedId: computedId,
                                                                   from: t0 - 3_600, to: t0 + 10_000)
        XCTAssertEqual(intervals.map(\.start), [t0, t0 + 7_200])

        // The session with samples banks its zone minutes (all of it in zone 4-5 here)...
        let counted = try await DailyAnalysis.healthspanWorkoutZoneMinutes(
            store: store, strapId: strapId, start: t0, end: t0 + 1_800, restingHR: restingHR, maxHR: maxHR)
        let minutes = try XCTUnwrap(counted)
        XCTAssertEqual(minutes.zone45, 30, accuracy: 1)
        XCTAssertEqual(minutes.zone13, 0, accuracy: 0.001)

        // ...and the one without samples contributes nothing: no zone minutes, not a zero row.
        let skipped = try await DailyAnalysis.healthspanWorkoutZoneMinutes(
            store: store, strapId: strapId, start: t0 + 7_200, end: t0 + 9_000, restingHR: restingHR, maxHR: maxHR)
        XCTAssertNil(skipped)
    }
}
