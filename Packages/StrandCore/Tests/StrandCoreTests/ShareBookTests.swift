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
        let early = try await ShareBook.placeQuestion(for: .workout(key), store: store, now: t0 + 9_000, timeZone: utc); XCTAssertNil(early)
        for d in 4...6 { _ = try await run(store, daysAgo: d) }
        let asked = try await ShareBook.placeQuestion(for: .workout(key), store: store, now: t0 + 9_000, timeZone: utc), q = try XCTUnwrap(asked)
        XCTAssertEqual(q.spot.lat, 48, accuracy: 0.001); XCTAssertEqual(q.spot.sessions, 7)
        try await ShareBook.notPrivate(lat: q.spot.lat, lon: q.spot.lon, store: store, now: 20)
        let other = WorkoutKey(deviceId: key.deviceId, startTs: t0 - 86_400, sport: key.sport)
        let after = try await ShareBook.placeQuestion(for: .workout(other), store: store, now: t0 + 9_000, timeZone: utc); XCTAssertNil(after)
    }

    // MARK: One rule for every line that leaves the app

    private func metersNorth(_ f: RouteFix) -> Double { (f.lat - 48) * 111_195 }
    private func far(_ a: RouteFix, _ b: RouteFix) -> Double { RouteMatch.length([a, b]) }

    /// Every function that hands out a line for a picture. A new one belongs in here.
    private func everyLine(_ key: WorkoutKey, _ line: [RouteFix], _ store: WhoopStore) async throws -> [(String, [[RouteFix]])] {
        let picture = try await ShareBook.picture(of: key, store: store, now: t0, timeZone: utc)
        let other = try await WayBook.shared(line, store: store, now: t0, timeZone: utc)
        let map = try await WayBook.page(store: store, forSharing: true, now: t0, timeZone: utc)
        let closer = try await WayBook.page(store: store, families: [.running], year: 2026, detailM: 1, forSharing: true, now: t0, timeZone: utc)
        return [("picture", picture?.lines ?? []), ("line", other), ("map", map.map.lines.compactMap { RouteMatch.decode($0.polyline) }),
                ("map in detail", closer.map.lines.compactMap { RouteMatch.decode($0.polyline) })]
    }

    func testNoFunctionShowsAnUnmarkedDoor() async throws {
        // Whichever is asked first, the others hide the same ground.
        for first in 0..<3 {
            let store = try await WhoopStore.inMemory(), key = try await run(store)
            for d in 1...3 { _ = try await run(store, daysAgo: d) }
            let line = (0...200).map { i in RouteFix(lat: 48 + Double(min(i, 200 - i) * 30) / 111_195, lon: 11) }, door = line[0]
            switch first {
            case 0: _ = try await WayBook.page(store: store, forSharing: true, now: t0, timeZone: utc)
            case 1: _ = try await WayBook.shared(line, store: store, now: t0, timeZone: utc)
            default: break
            }
            for (name, lines) in try await everyLine(key, line, store) {
                XCTAssertFalse(lines.isEmpty, name)
                for f in lines.joined() { XCTAssertGreaterThan(far(f, door), 120, name) }
            }
            let middles = try await store.raceRecordIds(.formerPrivacyMiddle); XCTAssertEqual(middles.count, 1, "one door, one middle for all of them")
            // The wearer's own screen shows everything.
            let own = try await WayBook.page(store: store, now: t0, timeZone: utc)
            XCTAssertLessThan(own.map.lines.compactMap { RouteMatch.decode($0.polyline) }.joined().map { far($0, door) }.min()!, 30)
            // A place that cannot be read stops all of them.
            try await store.upsertRaceRecord(.privacyPlace, RaceRecord(id: "broken", json: "{}", updatedAt: 8))
            func refused(_ work: () async throws -> Void) async { do { try await work(); XCTFail("shared without the places") } catch { XCTAssertEqual(error as? WayBook.PlaceRefusal, .unreadable) } }
            await refused { _ = try await ShareBook.picture(of: key, store: store, now: t0, timeZone: utc) }
            await refused { _ = try await WayBook.shared(line, store: store, now: t0, timeZone: utc) }
            await refused { _ = try await WayBook.page(store: store, forSharing: true, now: t0, timeZone: utc) }
        }
    }

    func testTwoPicturesAtOnceDrawOneCircle() async throws {
        let store = try await WhoopStore.inMemory(), key = try await run(store), utc = utc, t0 = t0
        try await withThrowingTaskGroup(of: Void.self) { g in
            for _ in 0..<12 { g.addTask { _ = try await ShareBook.picture(of: key, store: store, now: t0, timeZone: utc) } }
            try await g.waitForAll()
        }
        let middles = try await store.raceRecordIds(.formerPrivacyMiddle); XCTAssertEqual(middles.count, 1)
    }

    /// From work (3 km north) past home, where the wearer stops, to a lake (3 km south).
    private func ride(_ store: WhoopStore, stop: Double, broken: Bool) async throws -> WorkoutKey {
        let start = t0 + 20_000, key = WorkoutKey(deviceId: "strap", startTs: start, sport: "Cycling")
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 1_200 + Int(stop), sport: "Cycling", source: "manual", durationS: 1_200, energyKcal: 1, avgHr: 120, maxHr: 150,
                                                   strain: 5, distanceM: 6_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        try await RouteDigests.put((0...200).map { i in
            TimedFix(lat: 48 + Double(3_000 - i * 30) / 111_195, lon: 11, ts: Double(start + i * 6) + (i > 100 ? stop : 0), segment: broken && i > 100 ? 1 : 0)
        }, for: key, store: store, now: 1)
        return key
    }

    func testAStopAtHomeOnTheWayIsHidden() async throws {
        for broken in [false, true] {
            let store = try await WhoopStore.inMemory(), key = try await ride(store, stop: 600, broken: broken)
            let shown = try await ShareBook.picture(of: key, store: store, now: t0, timeZone: utc), p = try XCTUnwrap(shown)
            XCTAssertEqual(p.lines.count, 2)
            for f in p.lines.joined() { XCTAssertGreaterThan(abs(metersNorth(f)), 95) }
            // Also when start and end may be seen.
            var o = ShareBook.Options(); o.showsEnds = true
            let race = try await ShareBook.picture(of: key, options: o, store: store, now: t0, timeZone: utc)
            XCTAssertEqual(race?.lines.count, 2)
            for f in try XCTUnwrap(race).lines.joined() { XCTAssertGreaterThan(abs(metersNorth(f)), 95) }
            XCTAssertGreaterThan(try XCTUnwrap(race?.lines.joined().map(metersNorth).max()), 2_900)
        }
        // Rides past without stopping: a home known from six other runs is hidden and asked about, also here.
        let store = try await WhoopStore.inMemory(), key = try await ride(store, stop: 0, broken: false)
        let plain = try await ShareBook.picture(of: key, store: store, now: t0 + 90_000, timeZone: utc)
        XCTAssertEqual(plain?.lines.count, 1, "nothing is known about this spot")
        for d in 0...6 { _ = try await run(store, daysAgo: d) }
        let asked = try await ShareBook.placeQuestion(for: .workout(key), store: store, now: t0 + 90_000, timeZone: utc)
        XCTAssertEqual(try XCTUnwrap(asked).spot.lat, 48, accuracy: 0.001)
        let onMap = try await ShareBook.placeQuestion(for: .map, store: store, now: t0 + 90_000, timeZone: utc); XCTAssertEqual(onMap?.spot, asked?.spot)
        let far = try await ShareBook.placeQuestion(for: .line([RouteFix(lat: 49, lon: 11), RouteFix(lat: 49.01, lon: 11)]), store: store, now: t0 + 90_000, timeZone: utc); XCTAssertNil(far)
        let now = try await ShareBook.picture(of: key, store: store, now: t0 + 90_000, timeZone: utc)
        XCTAssertEqual(now?.lines.count, 2)
        for f in try XCTUnwrap(now).lines.joined() { XCTAssertGreaterThan(abs(metersNorth(f)), 95) }
        // "No, it is not" for the lake: not asked again, and start and end stay hidden all the same.
        try await ShareBook.notPrivate(lat: 48, lon: 11, store: store, now: t0)
        let after = try await ShareBook.placeQuestion(for: .map, store: store, now: t0 + 90_000, timeZone: utc); XCTAssertNil(after)
    }

    func testATypedSportAndTheDistanceLeftOut() async throws {
        func picture(_ sport: String, _ o: ShareBook.Options = .init(), _ track: RouteTrack? = nil) -> ShareBook.Picture {
            ShareBook.picture(row: WorkoutRow(startTs: t0, endTs: t0 + 2_000, sport: sport, source: "manual", durationS: 2_000, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                                              distanceM: 6_100, zonesJSON: nil, notes: nil, steps: nil),
                              day: "2026-08-20", family: .running, climbM: 40, track: track, hiding: [], options: o)
        }
        XCTAssertEqual(picture("Running").sport, "Running")
        XCTAssertEqual(picture("Morning run Seaside").sport, "Running")
        let own = picture("Anna and me"); XCTAssertNil(own.sport); XCTAssertTrue(own.leftOut.contains(.sport))

        // The whole distance was chosen, then switched off: time and pace must not tell it.
        let store = try await WhoopStore.inMemory(), key = try await run(store)
        var o = ShareBook.Options(); o.distance = .whole; o.fields = [.time, .pace, .climb]
        let p = try await ShareBook.picture(of: key, options: o, store: store, now: t0, timeZone: utc), q = try XCTUnwrap(p)
        XCTAssertNil(q.distanceM); XCTAssertNil(q.climbM); XCTAssertEqual(q.note, ShareText.drawnOnly)
        XCTAssertLessThan(try XCTUnwrap(q.seconds) / XCTUnwrap(q.secondsPerKm), 5.9)
    }
}
