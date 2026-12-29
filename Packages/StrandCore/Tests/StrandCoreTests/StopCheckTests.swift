import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

final class StopCheckTests: XCTestCase {
    private let t0 = 1_787_248_800

    private func store(sport: String = "Rowing", working: Int = 40, rest: Int = 30, motion: Bool = true) async throws -> StoreReader {
        let store = try await WhoopStore.inMemory(), end = t0 + (working + rest) * 60
        try await store.upsertWorkouts([WorkoutRow(startTs: t0, endTs: end, sport: sport, source: "manual", durationS: Double(end - t0), energyKcal: nil, avgHr: nil, maxHr: nil,
                                                   strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        let stop = working * 60
        let hr = (0..<(end - t0)).map { (s: Int) -> HRSample in
            let bpm: Int = s < stop ? 150 : max(66, 150 - (s - stop) / 2)
            return HRSample(ts: t0 + s, bpm: bpm)
        }
        let gravity: [GravitySample] = !motion ? [] : (0..<(end - t0)).map { (s: Int) -> GravitySample in
            let x: Double = s < stop && s % 2 == 0 ? 0.5 : 0
            return GravitySample(ts: t0 + s, x: x, y: 0, z: 1)
        }
        _ = try await store.insert(Streams(hr: hr, gravity: gravity), deviceId: "my-whoop")
        let day = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(t0)))
        try await store.registryWriter.write { db in
            try db.execute(sql: "INSERT INTO dailyMetric (deviceId, day, restingHr) VALUES ('my-whoop', ?, 54)", arguments: [StudioDay.add(day, -3)])
        }
        return StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
    }

    private func ask(_ r: StoreReader, _ sport: String = "Rowing", action: Int? = nil) async throws -> ForgottenStop.Suggestion? {
        try await StopCheck.read(startTs: t0, sport: sport, source: "manual", lastActionTs: action, reader: r)
    }

    func testItAsksOnceAndCutsNothing() async throws {
        let r = try await store()
        let key = WorkoutKey(deviceId: "my-whoop", startTs: t0, sport: "Rowing"), before = try await r.store.workoutCopy(key)
        let first = try await ask(r), s = try XCTUnwrap(first)
        XCTAssertTrue(s.motionKnown); XCTAssertTrue((40...42).contains((s.endTs - t0) / 60))
        let after = try await r.store.workoutCopy(key)
        XCTAssertEqual(after, before)
        try await StopCheck.keep(startTs: t0, sport: "Rowing", source: "manual", reader: r, now: 1)
        let again = try await ask(r)
        XCTAssertNil(again)
        // The answer goes with its workout.
        _ = try await r.store.deleteWorkouts(deviceId: "my-whoop", sport: "Rowing", from: t0, to: t0)
        try await r.store.pruneWorkoutSpans()
        let left = try await r.store.raceRecordIds(.stopAnswer)
        XCTAssertEqual(left, [])
    }

    func testNoQuestionAfterACutAndNoneAgainstASetTickedOff() async throws {
        let r = try await store()
        let late = try await ask(r, action: t0 + 65 * 60)
        XCTAssertNil(late)
        try await SessionSpan.set(startTs: t0, sport: "Rowing", source: "manual", from: t0, to: t0 + 65 * 60, profile: UserProfile(weightKg: 75, heightCm: 180, age: 35, sex: "male"),
                                  reader: r, now: 1)
        let cut = try await ask(r)
        XCTAssertNil(cut)
    }

    func testWithoutMotionItIsLessSure() async throws {
        let short = try await store(rest: 18, motion: false), long = try await store(rest: 40, motion: false), lifting = try await store(sport: "Strength Training", rest: 13)
        let a = try await ask(short), b = try await ask(long), c = try await ask(lifting, "Strength Training")
        XCTAssertNil(a); XCTAssertEqual(b?.motionKnown, false); XCTAssertNil(c, "thirteen minutes may be a break between two sets")
    }

    func testTheWayDecidesOverThePulse() async throws {
        let r = try await store(sport: "Cycling", rest: 40), key = WorkoutKey(deviceId: "my-whoop", startTs: t0, sport: "Cycling")
        // Rolling home at a low pulse until the last minute.
        try await r.store.saveSessionSeries([SessionSeries(kind: .speed, source: .file, grid: SecondGrid(firstTs: t0, values: Array(repeating: 4, count: 79 * 60)))], for: key)
        let home = try await ask(r, "Cycling")
        XCTAssertNil(home)
        try await r.store.saveSessionSeries([SessionSeries(kind: .speed, source: .file, grid: SecondGrid(firstTs: t0, values: (0..<4_790).map { $0 < 2_520 ? 7 : 0 }))], for: key)
        let stopped = try await ask(r, "Cycling")
        XCTAssertEqual(stopped?.endTs, t0 + 2_520)
    }
}
