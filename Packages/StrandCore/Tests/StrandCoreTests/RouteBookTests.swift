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
        }
        let unknown = try await RouteDigests.put([], for: WorkoutKey(deviceId: "x", startTs: 1, sport: "Running"), store: store, now: 2)
        XCTAssertFalse(unknown)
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
}
