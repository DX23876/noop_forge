import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

final class ShareBookTests: XCTestCase {
    private let t0 = 1_787_248_800, utc = TimeZone(identifier: "UTC")!

    /// Three kilometres out and back from the same door at 3 m/s, `daysAgo` days before `t0`.
    private func run(_ store: WhoopStore, daysAgo: Int = 0) async throws -> WorkoutKey {
        let start = t0 - daysAgo * 86_400, key = WorkoutKey(deviceId: "strap", startTs: start, sport: "Running")
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 2_000, sport: "Running", source: "manual", durationS: 2_000, energyKcal: 500, avgHr: 150, maxHr: 170,
                                                   strain: 9, distanceM: 6_100, zonesJSON: nil, notes: "past Anna's house", steps: nil)], deviceId: "strap")
        try await RouteDigests.put((0...200).map { i in
            TimedFix(lat: 48 + Double(min(i, 200 - i) * 30) / 111_195, lon: 11, ts: Double(start + i * 10))
        }, for: key, store: store, now: 1)
        try await store.upsertWorkoutElevations([WorkoutElevationRow(key: key, ascentM: 40, descentM: 40, source: WorkoutElevationSource.barometer, updatedAtTs: 1)])
        return key
    }

    func testAPictureHidesTheEndsAndCountsWhatItDraws() async throws {
        let store = try await WhoopStore.inMemory(), key = try await run(store)
        let shown = try await ShareBook.picture(of: key, store: store, now: 5, timeZone: utc), p = try XCTUnwrap(shown)
        XCTAssertTrue(p.isCut); XCTAssertFalse(p.lines.isEmpty)
        for f in p.lines.joined() { XCTAssertGreaterThan((f.lat - 48) * 111_195, 120) }
        XCTAssertLessThan(try XCTUnwrap(p.distanceM), 5_900); XCTAssertGreaterThan(try XCTUnwrap(p.distanceM), 5_300)
        XCTAssertEqual(try XCTUnwrap(p.secondsPerKm), 2_000 / 6.1, accuracy: 8, "the pace fits distance and time, and none gives the whole away")
        XCTAssertNil(p.climbM); XCTAssertEqual(p.leftOut, [.climb]); XCTAssertNil(p.pulse, "a health value waits for a yes"); XCTAssertFalse(p.leftOut.contains(.pulse))
        XCTAssertEqual(p.note, ShareText.drawnOnly); XCTAssertEqual(p.day, "2026-08-20")

        // The next picture from this door hides the same ground.
        let again = try await ShareBook.picture(of: key, store: store, now: 6, timeZone: utc)
        XCTAssertEqual(again, p)
        let middles = try await store.raceRecordIds(.formerPrivacyMiddle); XCTAssertEqual(middles.count, 1)

        var o = ShareBook.Options(); o.distance = .whole; o.fields = [.distance, .time, .climb, .pulse]
        let whole = try await ShareBook.picture(of: key, options: o, store: store, now: 7, timeZone: utc)
        XCTAssertEqual(whole?.distanceM, 6_100); XCTAssertEqual(whole?.seconds, 2_000); XCTAssertEqual(whole?.climbM, 40); XCTAssertEqual(whole?.pulse, 150)
        XCTAssertEqual(whole?.lines, p.lines, "the line stays cut"); XCTAssertEqual(whole?.note, WayText.privacyLimit); XCTAssertNil(whole?.sport)

        var race = ShareBook.Options(); race.showsEnds = true
        let open = try await ShareBook.picture(of: key, options: race, store: store, now: 8, timeZone: utc)
        XCTAssertEqual(open?.isCut, false); XCTAssertEqual(open?.distanceM, 6_100); XCTAssertNil(open?.note)
        _ = try await WayBook.savePlace(name: "Home", lat: 48, lon: 11, store: store, now: 9)
        let marked = try await ShareBook.picture(of: key, options: race, store: store, now: 10, timeZone: utc)
        XCTAssertEqual(marked?.isCut, true, "a marked place stays hidden whatever the picture asks for")
    }

    func testASessionWithoutARouteAndOneThatIsAllHidden() async throws {
        let row = WorkoutRow(startTs: t0, endTs: t0 + 1_800, sport: "Strength Training", source: "manual", durationS: 1_800, energyKcal: nil, avgHr: 110, maxHr: 140, strain: 4,
                             distanceM: nil, zonesJSON: nil, notes: "x", steps: nil)
        let gym = ShareBook.picture(row: row, day: "2026-08-20", family: .strength, climbM: nil, track: nil, hiding: [], options: .init())
        XCTAssertEqual(gym.seconds, 1_800); XCTAssertEqual(gym.leftOut, [.distance, .pace, .climb]); XCTAssertNil(gym.note); XCTAssertFalse(gym.allHidden)

        let store = try await WhoopStore.inMemory(), key = try await run(store)
        _ = try await WayBook.savePlace(name: "Home", lat: 48, lon: 11, radiusM: 2_000, store: store, now: 9)
        _ = try await WayBook.savePlace(name: "Lake", lat: 48 + 3_000 / 111_195, lon: 11, radiusM: 2_000, store: store, now: 9)
        let p = try await ShareBook.picture(of: key, store: store, now: 10, timeZone: utc)
        XCTAssertEqual(p?.allHidden, true); XCTAssertEqual(p?.lines, []); XCTAssertEqual(p?.distanceM, 6_100); XCTAssertEqual(p?.note, WayText.nothingToShare)
    }

    func testThePlaceIsAskedForOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let key = try await run(store)
        for d in 1...3 { _ = try await run(store, daysAgo: d) }
        let early = try await ShareBook.placeQuestion(for: key, store: store, now: t0 + 9_000, timeZone: utc); XCTAssertNil(early)
        for d in 4...6 { _ = try await run(store, daysAgo: d) }
        let asked = try await ShareBook.placeQuestion(for: key, store: store, now: t0 + 9_000, timeZone: utc), q = try XCTUnwrap(asked)
        XCTAssertEqual(q.spot.lat, 48, accuracy: 0.001); XCTAssertEqual(q.spot.sessions, 7)
        try await ShareBook.notPrivate(lat: q.spot.lat, lon: q.spot.lon, store: store, now: 20)
        let other = WorkoutKey(deviceId: key.deviceId, startTs: t0 - 86_400, sport: key.sport)
        let after = try await ShareBook.placeQuestion(for: other, store: store, now: t0 + 9_000, timeZone: utc); XCTAssertNil(after)
    }
}
