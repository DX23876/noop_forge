import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// After a way was taken: which way it was, measured against the pace from before, and the best time on it.
final class WayAfterTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!, t0 = 1_787_248_800, day = 86_400
    /// 5 km north.
    private let line = (0...100).map { RouteFix(lat: 50 + Double($0) * 50 / 111_195, lon: 8) }

    @discardableResult
    private func run(_ start: Int, speed: Double, to store: WhoopStore) async throws -> WorkoutKey {
        let seconds = Int(5_000 / speed), key = WorkoutKey(deviceId: "strap", startTs: start, sport: "Running")
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: "Running", source: "manual", durationS: Double(seconds), energyKcal: nil, avgHr: nil,
                                                   maxHr: nil, strain: nil, distanceM: 5_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        let fixes = (0...seconds / 5).map { i in TimedFix(lat: 50 + Double(i * 5) * speed / 111_195, lon: 8, ts: Double(start + i * 5)) }
        let ok = try await RouteDigests.put(fixes, for: key, store: store, now: 1)
        XCTAssertTrue(ok)
        return key
    }

    func testThePlannedRouteIsFoundAndTheDayDoesNotMeasureItself() async throws {
        let store = try await WhoopStore.inMemory()
        let first = try await run(t0 - 9 * day, speed: 2.5, to: store)
        var found = try await WayAfter.read(first, store: store, timeZone: utc)
        var read = try XCTUnwrap(found)
        XCTAssertEqual(read.wayId, "session:" + RouteDigests.id(first)); XCTAssertNil(read.name)
        XCTAssertNil(try XCTUnwrap(read.review).usualSeconds, "no pace was known before the first run")
        XCTAssertEqual(try XCTUnwrap(read.review).seconds, 2_000, accuracy: 40)

        let plan = [line[0], line[50], line[100]].reduce(RoutePlan()) { $0.applying(.add($1)) }
        let saved = try await PlannedRouteBook.save(plan, name: "Canal", store: store, now: t0 - 5 * day)
        let second = try await run(t0 - 2 * day, speed: 3.2, to: store)
        found = try await WayAfter.read(second, store: store, timeZone: utc)
        read = try XCTUnwrap(found)
        XCTAssertEqual(read.wayId, "plan:" + saved.id); XCTAssertEqual(read.name, "Canal"); XCTAssertGreaterThan(read.line.count, 1)
        let best = await WayAfter.best(line, family: .running, store: store, timeZone: utc)
        XCTAssertEqual(best?.session, RouteDigests.id(second)); XCTAssertEqual(best?.seconds ?? 0, 1_562, accuracy: 40)
        let back = await WayAfter.best(line.reversed(), family: .running, store: store, timeZone: utc); XCTAssertNil(back, "the other direction is another route")
        let ride = await WayAfter.best(line, family: .cycling, store: store, timeZone: utc); XCTAssertNil(ride)
    }
}
