import WhoopProtocol
import XCTest
@testable import WhoopStore

/// 255 in a FIT file means "no pulse". What an earlier version stored of it goes, once (issue 211).
final class NoPulseReadingsTests: XCTestCase {
    private func row(_ start: Int, average: Int?, highest: Int?) -> WorkoutRow {
        WorkoutRow(startTs: start, endTs: start + 600, sport: "Running", source: "activity-file", durationS: 600, energyKcal: nil, avgHr: average, maxHr: highest, strain: nil, distanceM: nil,
                   zonesJSON: nil, notes: nil, steps: nil)
    }

    func testTheReadingsGoAndTheWorkoutIsWorkedOutAgain() async throws {
        let store = try await WhoopStore.inMemory(), file = "activity-file", strap = "my-whoop"
        for id in [file, strap] { try await store.upsertDevice(id: id, mac: nil, name: nil) }
        // One with gaps, one that is only gaps, one that was always right.
        _ = try await store.upsertWorkouts([row(1_000, average: 171, highest: 255), row(5_000, average: 255, highest: 255), row(9_000, average: 120, highest: 140)], deviceId: file)
        let readings = [(1_000, 130), (1_010, 255), (1_020, 150), (5_000, 255), (9_000, 118)].map { HRSample(ts: $0.0, bpm: $0.1) }
        _ = try await store.insert(Streams(hr: readings), deviceId: file)
        _ = try await store.insert(Streams(hr: [HRSample(ts: 1_010, bpm: 255)]), deviceId: strap)

        _ = try await store.insert(Streams(hr: [HRSample(ts: 200_000, bpm: 120)]), deviceId: file)
        let dayBefore = try await store.analysisInputRevision(deviceId: file, from: 0, to: 10_000)
        let otherDayBefore = try await store.analysisInputRevision(deviceId: file, from: 200_000, to: 200_010)

        let changed = try await store.repairNoPulseReadings()
        XCTAssertEqual(changed, 2)
        let left = try await store.hrSamples(deviceId: file, from: 0, to: 10_000, limit: 100).map(\.bpm)
        XCTAssertEqual(left, [130, 150, 118])
        // The day is scored again, one without such a reading is not.
        let dayAfter = try await store.analysisInputRevision(deviceId: file, from: 0, to: 10_000)
        XCTAssertNotEqual(dayAfter, dayBefore)
        let otherDayAfter = try await store.analysisInputRevision(deviceId: file, from: 200_000, to: 200_010)
        XCTAssertEqual(otherDayAfter, otherDayBefore)
        let rows = try await store.workouts(deviceId: file, from: 0, to: 20_000, limit: 10).sorted { $0.startTs < $1.startTs }
        XCTAssertEqual(rows.map(\.avgHr), [140, nil, 120])
        XCTAssertEqual(rows.map(\.maxHr), [150, nil, 140])
        let other = try await store.hrSamples(deviceId: strap, from: 0, to: 10_000, limit: 100).count
        XCTAssertEqual(other, 1, "only workout files wrote it")
        // Once.
        _ = try await store.insert(Streams(hr: [HRSample(ts: 1_015, bpm: 255)]), deviceId: file)
        let again = try await store.repairNoPulseReadings()
        XCTAssertEqual(again, 0)
    }
}
