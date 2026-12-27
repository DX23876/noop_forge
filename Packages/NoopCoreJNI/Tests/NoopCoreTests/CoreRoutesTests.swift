import XCTest
import StrandCore
import StrandTraining
import WhoopStore
@testable import NoopCore

/// Best times and stretches through the operations Android calls.
@MainActor
final class CoreRoutesTests: XCTestCase {
    private let t0 = 1_790_000_000

    private func json(_ op: String, _ args: [String: Any], _ store: WhoopStore) async throws -> Any {
        let out = await CoreRoutes.run(op, args.merging(["now": t0 + 9_000_000, "timeZone": "UTC"]) { a, _ in a }, store: store)
        return try JSONSerialization.jsonObject(with: Data(out.utf8))
    }

    func testFromTheHandedPointsToANamedStretch() async throws {
        let store = try await WhoopStore.inMemory()
        var last: [String: Any] = [:]
        for i in 0..<4 {
            let start = t0 + i * 86_400, mps = 3 + 0.2 * Double(i), seconds = Int(2_500 / mps)
            try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: "Running", source: "manual", durationS: Double(seconds),
                                                       energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: 2_500, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
            let points = (0...seconds).map { ["lat": 48 + Double($0) * mps / 111_195, "lon": 11.0, "ts": Double(start + $0)] }
            // A straight line of two points is enough for the store to know there is a route.
            let line = ["\(start)|Running": "_ocsBgfgbA????"]
            _ = try await json("routes.refresh", ["files": line], store)
            last = ["deviceId": "strap", "startTs": start, "sport": "Running"]
            let ok = try await json("routes.put", last.merging(["points": points]) { a, _ in a }, store) as? [String: Any]
            XCTAssertEqual(ok?["ok"] as? Bool, true)
        }
        let best = try await json("routes.best", ["family": "running"], store) as? [String: Any]
        let boards = try XCTUnwrap(best?["boards"] as? [[String: Any]])
        XCTAssertEqual(boards.map { $0["title"] as? String }, ["1 km", "1 mile"])
        XCTAssertEqual(((boards[0]["board"] as? [String: Any])?["places"] as? [Any])?.count, 3)
        XCTAssertNil(best?["emptyText"])
        let own = try await json("routes.session", last, store) as? [[String: Any]]
        XCTAssertEqual((own?.first?["best"] as? [String: Any])?["place"] as? Int, 1)
        XCTAssertEqual(own?.compactMap { $0["headline"] as? String }.count, 1, "one line on the workout's page")
        let way = try await json("routes.way", last, store) as? [String: Any]
        XCTAssertGreaterThan((way?["points"] as? [Any])?.count ?? 0, 90, "one point about every 25 m")
        XCTAssertEqual(way?["shortest"] as? Double, RouteStretch.minMeters)

        let found = try await json("routes.stretches", ["family": "running"], store) as? [String: Any]
        let list = try XCTUnwrap((found?["stretches"] as? [String: Any])?["found"] as? [[String: Any]])
        let stretch = try XCTUnwrap(list.first?["stretch"])
        XCTAssertEqual((found?["texts"] as? [String: Any])?.count, list.count)
        let named = try await json("routes.nameStretch", ["stretch": stretch, "name": "Canal"], store) as? [String: Any]
        XCTAssertEqual(named?["name"] as? String, "Canal")
        let refused = try await json("routes.markStretch", last.merging(["fromM": 0, "toM": 50, "name": "x"]) { a, _ in a }, store) as? [String: Any]
        XCTAssertEqual(refused?["error"] as? String, "length")
        XCTAssertNotNil(refused?["text"])
        let gone = try await json("routes.forgetStretch", ["id": try XCTUnwrap(named?["id"])], store) as? [String: Any]
        XCTAssertEqual(gone?["ok"] as? Bool, true)

        let empty = try await json("routes.best", ["family": "cycling"], store) as? [String: Any]
        XCTAssertNotNil(empty?["emptyText"])
        let bad = try await json("routes.best", ["family": "chess"], store) as? [String: Any]
        XCTAssertEqual(bad?["error"] as? String, "args")
    }

    func testAPrivatePlaceNeverGivesItsShiftAway() async throws {
        let store = try await WhoopStore.inMemory()
        func run(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
            let out = await CoreWays.run(op, args, store: store)
            XCTAssertFalse(out.contains("shift") || out.contains("bearing"), out)
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
        }
        let map = try await run("ways.map", [:])
        XCTAssertNotNil(map["emptyText"])
        let saved = try await run("ways.savePlace", ["name": "Home", "lat": 48.0, "lon": 11.0])
        XCTAssertEqual(saved["radiusM"] as? Double, 500)
        let list = try await run("ways.places", [:])
        XCTAssertEqual((list["places"] as? [Any])?.count, 1)
        // Two points around the door, 100 m apart.
        let near = try await run("ways.shareLine", ["polyline": "_ocsBgfgbA_@_@"])
        XCTAssertEqual((near["polylines"] as? [String])?.count, 0, "start and end are hidden without any mark"); XCTAssertNotNil(near["emptyText"])
        let long = (0...100).map { RouteFix(lat: 40 + Double($0) * 0.0003, lon: 9) }, far = try await run("ways.shareLine", ["polyline": RouteMatch.encode(long)])
        XCTAssertEqual((far["polylines"] as? [String])?.count, 1); XCTAssertLessThan(try XCTUnwrap(far["shownMeters"] as? Double), RouteMatch.length(long) - 250)
        let open = try await run("ways.shareLine", ["polyline": RouteMatch.encode(long), "showEnds": true])
        XCTAssertEqual(try XCTUnwrap(open["shownMeters"] as? Double), RouteMatch.length(long), accuracy: 20)
        // Nothing usual is known, so there is nothing to ask.
        for what: [String: Any] in [["polyline": RouteMatch.encode(long)], ["map": true]] {
            let out = await CoreShare.run("share.workout.place", what, store: store)
            let ask = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
            XCTAssertEqual(ask["ask"] as? Bool, false)
        }
        // One that cannot be read is named, so that it can be removed.
        try await store.upsertRaceRecord(.privacyPlace, RaceRecord(id: "torn", json: "{", updatedAt: 1))
        let torn = try await run("ways.places", [:])
        XCTAssertEqual(torn["unreadableIds"] as? [String], ["torn"]); XCTAssertEqual((torn["places"] as? [Any])?.count, 1)
        _ = try await run("ways.deletePlace", ["id": "torn"])
        let bad = try await run("ways.savePlace", ["name": "x", "lat": 148.0, "lon": 11.0])
        XCTAssertEqual(bad["error"] as? String, "position")
        let gone = try await run("ways.deletePlace", ["id": try XCTUnwrap(saved["id"])])
        XCTAssertEqual(gone["ok"] as? Bool, true)
    }
}
