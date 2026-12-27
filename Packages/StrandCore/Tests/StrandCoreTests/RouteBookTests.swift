import StrandTraining
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// Best times and stretches over a real store: sources, copies, deleted workouts, the rebuild.
final class RouteBookTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let t0 = 1_790_000_000

    /// A winding way of `meters` at `mps`, second by second.
    private func points(_ meters: Double, _ mps: Double, start: Int, shift: Double = 0) -> [TimedFix] {
        var x = shift, y = 0.0, a = 0.0, t = Double(start)
        var out = [TimedFix(lat: 48, lon: 11 + x / 74_400, ts: t)]
        while a < meters {
            let h = 0.8 * sin(a / 310)
            x += mps * sin(h); y += mps * cos(h); a += mps; t += 1
            out.append(TimedFix(lat: 48 + y / 111_195, lon: 11 + x / 74_400, ts: t))
        }
        return out
    }

    @discardableResult
    private func add(_ start: Int, _ meters: Double, _ mps: Double, device: String = "strap", sport: String = "Running", line: Bool = true,
                     shift: Double = 0, to store: WhoopStore) async throws -> WorkoutKey {
        let seconds = Int(meters / mps)
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: sport, source: "manual", durationS: Double(seconds),
                                                   energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: meters, zonesJSON: nil, notes: nil, steps: nil)], deviceId: device)
        let key = WorkoutKey(deviceId: device, startTs: start, sport: sport)
        if line {
            let text = RouteMatch.encode(points(meters, mps, start: start, shift: shift).map { RouteFix(lat: $0.lat, lon: $0.lon) })
            try await store.registryWriter.write { db in
                try db.execute(sql: "UPDATE workout SET routePolyline = ? WHERE deviceId = ? AND startTs = ? AND sport = ?",
                               arguments: [text, device, start, sport])
            }
        }
        return key
    }

    func testTheBestSourceWinsAndCopiesAreOneSession() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await add(t0, 6_000, 3, to: store)
        // The same run again out of a file, with its measured speed; it must not take a second place.
        let copy = try await add(t0 + 4, 6_000, 3, device: "activity-file", to: store)
        try await store.saveSessionSeries([SessionSeries(kind: .speed, source: .file, grid: SecondGrid(firstTs: t0 + 4, values: Array(repeating: 3, count: 2_000)))], for: copy)
        let b = try await add(t0 + 86_400, 6_000, 3.5, to: store)
        let c = try await add(t0 + 2 * 86_400, 5_500, 2.5, to: store)

        var left = try await RouteDigests.refresh(store: store, limit: 3, now: 1)
        XCTAssertEqual(left, 1)
        left = try await RouteDigests.refresh(store: store, limit: 3, now: 1)
        XCTAssertEqual(left, 0)
        var due = try await RouteDigests.due(store: store)
        XCTAssertEqual(due, [c, b, copy, a])
        var bests = try await RouteBook.bests(.running, store: store, timeZone: utc)
        XCTAssertEqual(bests.withoutTimes, 2, "two runs with a line only")
        XCTAssertEqual(bests.boards.map(\.distanceM), [1_000, 1_609.344, 5_000])
        XCTAssertEqual(bests.boards[2].places.count, 1)
        XCTAssertEqual(bests.boards[2].places[0].seconds, 1_667, accuracy: 20)

        for (key, mps, m) in [(b, 3.5, 6_000.0), (c, 2.5, 5_500)] {
            let ok = try await RouteDigests.put(points(m, mps, start: key.startTs), for: key, store: store, now: 2)
            XCTAssertTrue(ok)
        }
        // The phone has nothing for the first run: it is not asked again and keeps what it has.
        try await RouteDigests.put([], for: a, store: store, now: 2)
        due = try await RouteDigests.due(store: store)
        XCTAssertEqual(due, [copy])
        bests = try await RouteBook.bests(.running, store: store, timeZone: utc)
        XCTAssertEqual(bests.withoutTimes, 0)
        XCTAssertEqual(bests.boards[2].places.map(\.sessionId), [RouteDigests.id(b), bests.boards[2].places[1].sessionId, RouteDigests.id(c)])
        XCTAssertEqual(bests.boards[2].places.map(\.place), [1, 2, 3])
        XCTAssertEqual(bests.boards[2].places[0].seconds, 5_000 / 3.5, accuracy: 20)
        for key in [a, copy] {
            let own = try await RouteBook.bests(in: key, store: store, timeZone: utc)
            XCTAssertEqual(own.map(\.place), [2, 2, 2], "whichever copy is asked for")
            XCTAssertEqual(own.map(\.sessions), [3, 3, 3])
            let line = try XCTUnwrap(RouteBook.headline(own))
            XCTAssertEqual(line.mark.distanceM, 5_000, "the longest of the equal places")
            XCTAssertEqual(RouteText.headline(line, distance: "5 km")?.key, "%@ in %@, your second fastest")
        }
        let unknown = try await RouteDigests.put([], for: WorkoutKey(deviceId: "x", startTs: 1, sport: "Running"), store: store, now: 2)
        XCTAssertFalse(unknown)
    }

    func testAWayHasItsMetresAndOneRunIsNoRecord() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await add(t0, 6_000, 3, to: store)
        try await RouteDigests.refresh(store: store, now: 1)
        var way = try await RouteBook.way(a, store: store, timeZone: utc)
        XCTAssertNil(way, "a line without times holds no stretch")
        try await RouteDigests.put(points(6_000, 3, start: t0), for: a, store: store, now: 2)
        way = try await RouteBook.way(a, store: store, timeZone: utc)
        let w = try XCTUnwrap(way)
        XCTAssertEqual(w.meters, 6_000, accuracy: 120)
        XCTAssertLessThanOrEqual(w.points.count, 802)
        XCTAssertEqual(w.points.last?.m ?? 0, w.meters, accuracy: 1)
        XCTAssertTrue(w.part(from: 1_000, to: 2_000).allSatisfy { (1_000...2_000).contains($0.m) })
        let own = try await RouteBook.bests(in: a, store: store, timeZone: utc)
        XCTAssertEqual(own.last?.place, 1)
        XCTAssertNil(RouteBook.headline(own), "there is nothing to be faster than")
    }

    func testLinesOfThePhoneCountAndABrokenOneIsNotTriedForever() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await add(t0, 6_000, 3, line: false, to: store)
        let none = try await RouteDigests.refresh(store: store, now: 1)
        XCTAssertEqual(none, 0)
        var due = try await RouteDigests.due(store: store)
        XCTAssertEqual(due, [], "a workout without a route is not asked for")
        let line = RouteMatch.encode(points(6_000, 3, start: t0).map { RouteFix(lat: $0.lat, lon: $0.lon) })
        try await add(t0 + 9_000, 6_000, 3, line: false, to: store)
        try await RouteDigests.refresh(store: store, files: ["\(t0)|Running": line, "\(t0 + 9_000)|Running": "not a line \u{1}"], now: 1)
        due = try await RouteDigests.due(store: store)
        XCTAssertEqual(due.count, 2)
        XCTAssertTrue(due.contains(a))
        let left = try await RouteDigests.refresh(store: store, files: ["\(t0 + 9_000)|Running": "not a line \u{1}"], limit: 1, now: 1)
        XCTAssertEqual(left, 0)
        let sessions = try await RouteDigests.sessions(store: store, tracks: true, timeZone: utc)
        XCTAssertEqual(sessions.map(\.key), [a])
    }

    func testDeletingADevicesDataTakesItsRoutesAlong() async throws {
        let store = try await WhoopStore.inMemory()
        try await add(t0, 6_000, 3, to: store)
        let other = try await add(t0 + 86_400, 6_000, 3, device: "phone", to: store)
        try await RouteDigests.refresh(store: store, now: 1)
        try await store.deleteAllData(deviceId: "strap")
        // Read from the table itself: a refresh would tidy up what the delete had left behind.
        let rows = try await store.routeDigests(tracks: true)
        XCTAssertEqual(rows.map(\.key), [other])
    }

    func testACorrectedSportFollowsAndADeletedWorkoutGoes() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await add(t0, 6_000, 3, to: store)
        let b = try await add(t0 + 86_400, 6_000, 3, to: store)
        for k in [a, b] {
            try await RouteDigests.refresh(store: store, now: 1)
            try await RouteDigests.put(points(6_000, 3, start: k.startTs), for: k, store: store, now: 1)
        }
        try await store.registryWriter.write { db in
            try db.execute(sql: "UPDATE workout SET sport = 'Walking' WHERE startTs = ?", arguments: [a.startTs])
            try db.execute(sql: "DELETE FROM workout WHERE startTs = ?", arguments: [b.startTs])
        }
        try await RouteDigests.refresh(store: store, now: 2)
        let rows = try await store.routeDigests(tracks: false)
        XCTAssertEqual(rows.map(\.key), [WorkoutKey(deviceId: "strap", startTs: t0, sport: "Walking")])
        let due = try await RouteDigests.due(store: store)
        XCTAssertEqual(due.count, 1, "its points are read again as the other sport")
        let bests = try await RouteBook.bests(.running, store: store, timeZone: utc)
        XCTAssertEqual(bests.boards, [])
    }

    /// A ride stored as a run, or the other way round, on a phone whose point files are gone.
    func testACorrectedSportWithoutItsPointsGivesNoFalseBestTime() async throws {
        for (wrong, right, mps) in [("Cycling", "Running", 9.0), ("Running", "Cycling", 5.5)] {
            let store = try await WhoopStore.inMemory()
            let k = try await add(t0, 12_000, mps, sport: wrong, to: store)
            try await RouteDigests.refresh(store: store, now: 1)
            try await RouteDigests.put(points(12_000, mps, start: k.startTs), for: k, store: store, now: 1)
            try await store.registryWriter.write { db in try db.execute(sql: "UPDATE workout SET sport = ?", arguments: [right]) }
            try await RouteDigests.refresh(store: store, now: 2)
            let now = WorkoutKey(deviceId: k.deviceId, startTs: k.startTs, sport: right)
            try await RouteDigests.put([], for: now, store: store, now: 2)
            let due = try await RouteDigests.due(store: store)
            XCTAssertEqual(due, [])
            let runs = try await RouteBook.bests(.running, store: store, timeZone: utc), rides = try await RouteBook.bests(.cycling, store: store, timeZone: utc)
            XCTAssertTrue(runs.boards.isEmpty, "\(wrong) to \(right)")
            if right == "Cycling" { XCTAssertFalse(rides.boards.isEmpty) } else { XCTAssertTrue(rides.boards.isEmpty) }
            // The way is still on the map.
            let ways = try await RouteDigests.sessions(store: store, tracks: true, timeZone: utc)
            XCTAssertEqual(ways.count, 1)
        }
    }

    func testTheRebuildLosesNothing() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await add(t0, 6_000, 3, to: store)
        let b = try await add(t0 + 86_400, 6_000, 3, to: store)
        try await RouteDigests.refresh(store: store, now: 1)
        try await RouteDigests.put(points(6_000, 3, start: a.startTs), for: a, store: store, now: 1)
        let before = try await RouteBook.bests(.running, store: store, timeZone: utc)
        try await RouteDigests.rebuild(store: store, now: 5)
        let rows = try await store.routeDigests(tracks: true)
        XCTAssertEqual(rows.map(\.key), [b, a])
        XCTAssertEqual(rows.map(\.source), ["line", "points"])
        XCTAssertEqual(rows.map(\.version), [RouteDigests.version, 0], "the points of a restored phone may be gone, the row serves on")
        let due = try await RouteDigests.due(store: store)
        XCTAssertEqual(due, [b, a])
        let after = try await RouteBook.bests(.running, store: store, timeZone: utc)
        XCTAssertEqual(after, before)
        // The phone has no points any more: the old times stay and are current.
        try await RouteDigests.put([], for: a, store: store, now: 6)
        let kept = try await RouteBook.bests(.running, store: store, timeZone: utc)
        XCTAssertEqual(kept, before)
        let asked = try await RouteDigests.due(store: store)
        XCTAssertEqual(asked, [b])
    }

    func testStretchesAreFoundNamedAndForgotten() async throws {
        let store = try await WhoopStore.inMemory()
        var keys: [WorkoutKey] = []
        for i in 0..<5 {
            let k = try await add(t0 + i * 86_400, 3_000, 3 + Double(i) * 0.2, to: store)
            keys.append(k)
            try await RouteDigests.refresh(store: store, now: 1)
            try await RouteDigests.put(points(3_000, 3 + Double(i) * 0.2, start: k.startTs), for: k, store: store, now: 1)
        }
        var s = try await RouteBook.stretches(.running, store: store, timeZone: utc)
        XCTAssertEqual(s.named, [])
        let found = try XCTUnwrap(s.found.first)
        XCTAssertEqual(found.rows.count, 5)
        XCTAssertEqual(found.rows.map(\.place), [1, 2, 3, 4, 5], "faster every day, newest first")
        XCTAssertLessThan(try XCTUnwrap(found.secondsToPrevious), 0)

        let named = try await RouteBook.name(found.stretch, "  Along the river ", store: store, now: 10)
        XCTAssertEqual(named.name, "Along the river")
        XCTAssertFalse(named.id.hasPrefix("found-"))
        s = try await RouteBook.stretches(.running, store: store, timeZone: utc)
        XCTAssertEqual(s.named.map(\.stretch.name), ["Along the river"])
        XCTAssertEqual(s.named.first?.rows.count, 5)
        XCTAssertEqual(s.found, [], "not offered a second time")

        let marked = try await RouteBook.mark("Hill", in: keys[0], fromM: 500, toM: 1_300, store: store, timeZone: utc, now: 11)
        XCTAssertEqual(marked.meters, 800, accuracy: 5)
        s = try await RouteBook.stretches(.running, store: store, timeZone: utc)
        XCTAssertEqual(s.named.map(\.stretch.name), ["Hill", "Along the river"])
        XCTAssertEqual(s.named[0].rows.count, 5)
        do { _ = try await RouteBook.mark("x", in: keys[0], fromM: 0, toM: 100, store: store, timeZone: utc, now: 1); XCTFail("too short") }
        catch { XCTAssertEqual(error as? RouteBook.StretchRefusal, .length) }
        do { _ = try await RouteBook.name(found.stretch, "  ", store: store, now: 1); XCTFail("no name") }
        catch { XCTAssertEqual(error as? RouteBook.StretchRefusal, .noName) }
        try await RouteBook.forget(marked.id, store: store)
        let names = try await RouteBook.named(store: store).map(\.name)
        XCTAssertEqual(names, ["Along the river"])
    }

    func testTheMapAndThePrivatePlaces() async throws {
        let store = try await WhoopStore.inMemory()
        for i in 0..<3 { try await add(t0 + i * 86_400, 4_000, 3, to: store) }
        try await add(t0 + 400 * 86_400, 12_000, 8, sport: "Cycling", shift: 3_000, to: store)
        try await RouteDigests.refresh(store: store, now: 1)
        var page = try await WayBook.page(store: store, now: 5, timeZone: utc)
        XCTAssertEqual(page.map.sessions, 4)
        XCTAssertEqual(page.map.maxUses, 3)
        XCTAssertEqual(page.years, [2027, 2026])
        page = try await WayBook.page(store: store, families: [.cycling], year: 2026, now: 5, timeZone: utc)
        XCTAssertEqual(page.map.lines, [])
        XCTAssertEqual(page.years, [2027, 2026], "the filters stay when a choice is empty")

        let start = RouteFix(lat: 48, lon: 11)
        let home = try await WayBook.savePlace(name: " Home ", lat: 48, lon: 11, store: store, now: 5)
        XCTAssertEqual(home.name, "Home")
        func nearest(_ lines: [[RouteFix]]) -> Double { lines.joined().map { RouteMatch.length([start, $0]) }.min() ?? .infinity }
        let own = try await WayBook.page(store: store, now: 5, timeZone: utc)
        XCTAssertLessThan(nearest(own.map.lines.compactMap { RouteMatch.decode($0.polyline) }), 30, "the wearer sees everything")
        let out = try await WayBook.page(store: store, forSharing: true, now: 5, timeZone: utc)
        XCTAssertGreaterThan(nearest(out.map.lines.compactMap { RouteMatch.decode($0.polyline) }), 420)
        let line = points(3_000, 3, start: t0).map { RouteFix(lat: $0.lat, lon: $0.lon) }
        var shown = try await WayBook.shared(line, store: store, now: t0 + 86_400, timeZone: utc)
        XCTAssertGreaterThan(nearest(shown), 420)
        XCTAssertLessThan(WayBook.shownMeters(shown), RouteMatch.length(line) - 400)
        shown = try await WayBook.shared(Array(line.prefix(60)), store: store, now: t0 + 86_400, timeZone: utc)
        XCTAssertEqual(shown, [])

        // A new name or size and a small correction keep the hidden middle; another house is drawn anew.
        let bigger = try await WayBook.savePlace(id: home.id, name: "Home", lat: 48.0001, lon: 11, radiusM: 1_000, store: store, now: 6)
        XCTAssertEqual(bigger.middle, home.middle); XCTAssertEqual(bigger.lat, 48.0001); XCTAssertEqual(bigger.radiusM, 1_000)
        let moved = try await WayBook.savePlace(id: home.id, name: "Home", lat: 48.1, lon: 11, store: store, now: 7)
        XCTAssertEqual(moved.lat, 48.1); XCTAssertNotEqual(moved.middle, home.middle)
        let places = try await WayBook.places(store: store)
        XCTAssertEqual(places, [moved])
        // Deleted and marked again, and back at the first house: the middles they had.
        try await WayBook.deletePlace(home.id, store: store, now: 7)
        let again = try await WayBook.savePlace(name: "Home", lat: 48.1, lon: 11.0001, store: store, now: 7)
        XCTAssertEqual(again.middle, moved.middle)
        let back = try await WayBook.savePlace(name: "Old home", lat: 48, lon: 11, store: store, now: 7)
        XCTAssertEqual(back.middle, home.middle)

        // A place that cannot be read stops sharing instead of showing the door.
        try await store.upsertRaceRecord(.privacyPlace, RaceRecord(id: "broken", json: "{}", updatedAt: 8))
        do { _ = try await WayBook.shared(line, store: store, now: t0 + 86_400, timeZone: utc); XCTFail("shared without the places") }
        catch { XCTAssertEqual(error as? WayBook.PlaceRefusal, .unreadable) }
        let broken = try await WayBook.unreadablePlaces(store: store), rest = try await WayBook.readablePlaces(store: store)
        XCTAssertEqual(broken, ["broken"]); XCTAssertEqual(rest.count, 2)
        for id in broken + rest.map(\.id) { try await WayBook.deletePlace(id, store: store, now: 8) }
        let none = try await WayBook.places(store: store)
        XCTAssertEqual(none, [])
    }
}
