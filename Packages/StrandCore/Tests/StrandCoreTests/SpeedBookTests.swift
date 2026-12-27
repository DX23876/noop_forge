@testable import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

final class SpeedBookTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let now = 1_787_248_800

    private func bests(_ boards: [(Double, Double)]) -> RouteBook.Bests {
        RouteBook.Bests(family: .running, boards: boards.map { m, s in
            BestTimes.Board(distanceM: m, places: [BestTimes.Place(place: 1, sessionId: "a|1|Running", day: "2026-08-01", seconds: s, startTs: 1)], sessions: 1)
        }, withoutTimes: 0)
    }

    func testTheSentenceIsAnAnswerBeforeItIsAReason() async throws {
        let store = try await WhoopStore.inMemory()
        let profile = AthleteProfile(computedFor: "2026-08-20")
        let none = try await SpeedBook.fitness(store: store, profile: profile, onMedication: false, now: now, timeZone: utc)
        XCTAssertEqual(none.shown, .nothing)
        XCTAssertEqual(SpeedBook.answer(none, bests: nil) { "\($0)" }, none.text)
        let best = SpeedBook.answer(none, bests: bests([(1_000, 240), (5_000, 1_450), (10_000, 3_000)])) { "\(Int($0))" }
        XCTAssertEqual(best, RouteText.fastest(1_450, distance: "5000"))
        XCTAssertEqual(SpeedBook.answer(none, bests: bests([(1_000, 240)])) { "\(Int($0))" }, RouteText.fastest(240, distance: "1000"))

        let pills = try await SpeedBook.fitness(store: store, profile: profile, onMedication: true, now: now, timeZone: utc)
        XCTAssertEqual(pills.shown, .medication)
        XCTAssertNil(pills.reading)
        XCTAssertEqual(pills.text, RunningText.Fitness.medication)
        XCTAssertFalse(pills.asksWeather)
    }

    func testPacesRestOnRunsAndEachWorkoutCountsOnce() async throws {
        let store = try await WhoopStore.inMemory()
        var a = await SpeedBook.anchor(store: store, measured: nil, now: now, timeZone: utc)
        XCTAssertNil(a, "no pace out of nothing")
        a = await SpeedBook.anchor(store: store, measured: ("2026-08-10", 48), now: now, timeZone: utc)
        XCTAssertNotNil(a)
        let start = now - 5 * 86_400
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 1_500, sport: "Running", source: "manual", durationS: 1_500, energyKcal: nil,
                                                   avgHr: nil, maxHr: nil, strain: nil, distanceM: 5_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        a = await SpeedBook.anchor(store: store, measured: nil, now: now, timeZone: utc)
        XCTAssertNotNil(a)
        let has = await SpeedBook.hasBests(sport: "Running", store: store, timeZone: utc)
        XCTAssertFalse(has, "a run without a route has no best time, so Endurance keeps its own")
        let chess = await SpeedBook.hasBests(sport: "Rowing", store: store, timeZone: utc)
        XCTAssertFalse(chess)
    }
}
