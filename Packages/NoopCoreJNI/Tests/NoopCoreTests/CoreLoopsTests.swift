import StrandCore
import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore

@MainActor
final class CoreLoopsTests: XCTestCase {
    func testFromTheListToALoop() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("loops-\(UUID().uuidString)"), folder = home.appendingPathComponent("maps").path, file = home.appendingPathComponent("download")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try await WhoopStore.inMemory(), side = 41
        func call(_ op: String, _ args: [String: Any] = [:]) async throws -> Any {
            let out = await CoreLoops.run(op, ["now": 1_787_248_800, "timeZone": "UTC", "folder": folder].merging(args) { $1 }, store: store)
            return try JSONSerialization.jsonObject(with: Data(out.utf8), options: .fragmentsAllowed)
        }
        func object(_ op: String, _ args: [String: Any] = [:]) async throws -> [String: Any] { let o = try await call(op, args); return try XCTUnwrap(o as? [String: Any]) }

        let points = (0..<(side * side)).map { (i: Int) -> WayPoint in
            let lat: Double = 50.0 + Double(i / side) * 150.0 / 111_195.0, lon: Double = 8.0 + Double(i % side) * 150.0 / 71_474.0
            return WayPoint(lat, lon)
        }
        func street(_ a: Int, _ b: Int) -> WayRegion.Edge { .init(a: a, b: b, kind: .residential, surface: .paved, access: .foot, meters: 150) }
        let edges = points.indices.flatMap { n in (n % side + 1 < side ? [street(n, n + 1)] : []) + (n + side < points.count ? [street(n, n + side)] : []) }
        let data = WayRegionFile.encode(WayRegion(points: points, heights: points.map { _ in 0 }, edges: edges), id: "town", date: "2026-12-16")
        try data.write(to: file)
        let entry = RouteRegions.Entry(id: "town", names: ["en": "Town", "de": "Stadt"], country: "DE", box: try WayRegionFile(data).box, date: "2026-12-16", file: "town.ways", bytes: data.count,
                                       sha256: try ExerciseMediaPack.sha256(of: file), version: 2)
        let list = String(decoding: try JSONEncoder().encode(RouteRegions.List(regions: [entry])), as: UTF8.self), here: [String: Any] = ["lat": 50.027, "lon": 8.042]
        let wish: [String: Any] = ["here": here, "sport": "running", "meters": 5_000, "hills": "flat"]

        var page = try await object("loops.find", wish)
        XCTAssertEqual(page["missing"] as? String, "noRegion"); XCTAssertNotNil(page["missingText"] as? String); XCTAssertNotNil(page["creditText"] as? String)
        let own = try XCTUnwrap(page["own"] as? [String: Any]); XCTAssertEqual((own["routes"] as? [Any])?.count, 0); XCTAssertNotNil(own["missingText"] as? String)
        page = try await object("regions.list", ["list": list, "here": here, "language": "de"])
        let row = try XCTUnwrap((page["regions"] as? [[String: Any]])?.first)
        XCTAssertEqual(row["name"] as? String, "Stadt"); XCTAssertEqual((row["row"] as? [String: Any])?["state"] as? String, "notLoaded"); XCTAssertNotNil(row["askText"] as? String)
        page = try await object("regions.install", ["list": list, "id": "town", "file": file.path]); XCTAssertEqual((page["region"] as? [String: Any])?["id"] as? String, "town")
        page = try await object("loops.find", wish)
        let loop = try XCTUnwrap((page["loops"] as? [[String: Any]])?.first), line = try XCTUnwrap((loop["polyline"] as? String).flatMap(RouteMatch.decode))
        XCTAssertEqual(RouteMatch.length(line), 5_000, accuracy: 600); XCTAssertNotNil(loop["groundText"] as? String); XCTAssertEqual((loop["loop"] as? [String: Any])?["climbAboutM"] as? Int, 0); XCTAssertEqual(loop["climbText"] as? String, "Hardly any climb"); XCTAssertEqual(loop["terrainText"] as? String, "Flat")
        XCTAssertEqual(page["isUnfinished"] as? Bool, false); XCTAssertEqual((page["offers"] as? [Any])?.count, 0); XCTAssertEqual((page["brokenTexts"] as? [Any])?.count, 0)
        page = try await object("loops.find", wish.merging(["longer": true, "looser": true]) { $1 }); XCTAssertNil(page["missing"])
        page = try await object("loops.find", ["here": here, "kind": "easy", "family": "running", "minutes": 40]); XCTAssertEqual(page["missing"] as? String, "noPace")

        // Nothing is published. Whoever sets an address has to look at both pages first, and at this line.
        page = try await object("regions.host"); XCTAssertNil(page["address"]); XCTAssertNotNil(page["notYetText"] as? String); XCTAssertNil(page["servedByText"])
        XCTAssertTrue(RouteRegionHost.isOld("2025-12-01", today: "2026-12-27")); XCTAssertFalse(RouteRegionHost.isOld("2026-12-01", today: "2026-12-27")); XCTAssertFalse(RouteRegionHost.isOld(nil, today: "2026-12-27"))
        page = try await object("loops.choices"); XCTAssertEqual((page["hills"] as? [[String: Any]])?.count, 3)
        page = try await object("regions.credits"); XCTAssertEqual((page["sources"] as? [Any])?.count, RouteCredits.sources.count)
        let some = try await call("regions.installed") as? [[String: Any]]; XCTAssertEqual(some?.count, 1)
        try Data("other".utf8).write(to: file)
        page = try await object("regions.install", ["list": list, "id": "town", "file": file.path]); XCTAssertEqual(page["error"] as? String, "wrongFile"); XCTAssertNotNil(page["text"] as? String)
        page = try await object("regions.list", ["list": "no"]); XCTAssertEqual(page["error"] as? String, "notAList")
        try Data("broken".utf8).write(to: URL(fileURLWithPath: folder).appendingPathComponent("town.ways"))
        page = try await object("loops.find", wish.merging(["list": list, "language": "de"]) { $1 }); XCTAssertEqual(page["missing"] as? String, "noRegion"); XCTAssertEqual((page["brokenTexts"] as? [String])?.first?.contains("Stadt"), true)
        page = try await object("regions.remove", ["id": "town"]); XCTAssertEqual(page["ok"] as? Bool, true)
        for (op, bad) in [("loops.find", ["here": here]), ("loops.find", ["sport": "running", "meters": 5_000]), ("loops.find", ["here": ["lat": 95, "lon": 1], "sport": "running", "meters": 5_000]),
                          ("loops.find", ["here": here, "sport": "running", "meters": -1]), ("loops.find", ["here": here, "sport": "rowing", "meters": 5_000]), ("loops.find", wish.merging(["folder": "maps"]) { $1 }),
                          ("regions.install", ["list": list, "id": "other", "file": file.path])] as [(String, [String: Any])] {
            page = try await object(op, bad); XCTAssertEqual(page["error"] as? String, "args", op)
        }
        page = try await object("loops.other"); XCTAssertEqual(page["error"] as? String, "unknownOp")
    }
}
