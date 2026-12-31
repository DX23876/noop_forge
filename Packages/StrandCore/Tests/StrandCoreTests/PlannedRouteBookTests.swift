import StrandImport
import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// Planned ways in the store and as files, ways out of map data on the phone, and what a file of a workout leaves out.
final class PlannedRouteBookTests: XCTestCase {
    private let now = 1_790_000_000, zone = TimeZone(identifier: "UTC")!
    private var folder: URL!
    override func setUpWithError() throws { folder = FileManager.default.temporaryDirectory.appendingPathComponent("planned-\(UUID().uuidString)") }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    private func at(_ x: Double, _ y: Double) -> RouteFix { RouteFix(lat: 50 + y / 111_195, lon: 8 + x / 71_474) }
    /// 41 by 41 streets, 150 m apart, from 50 north, 8 east.
    private func putTown() throws {
        let side = 41, points = (0..<(side * side)).map { n -> WayPoint in
            let f = at(Double(n % side) * 150, Double(n / side) * 150)
            return WayPoint(f.lat, f.lon)
        }
        func street(_ a: Int, _ b: Int) -> WayRegion.Edge { .init(a: a, b: b, kind: .residential, surface: .paved, access: .foot, meters: 150) }
        let edges = points.indices.flatMap { n in (n % side + 1 < side ? [street(n, n + 1)] : []) + (n + side < points.count ? [street(n, n + side)] : []) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try WayRegionFile.encode(WayRegion(points: points, heights: points.map { _ in 100 }, edges: edges), id: "town", date: "2026-12-16")
            .write(to: folder.appendingPathComponent("town.ways"))
    }
    private func plan(_ points: RouteFix..., shape: RoutePlan.Shape = .oneWay) -> RoutePlan { points.reduce(RoutePlan(shape: shape)) { $0.applying(.add($1)) } }

    func testTheMapDataFindsTheWaysAndLeavesTheRestOpen() async throws {
        let empty = await RoutePaths.fill(plan(at(300, 300), at(1_200, 900)), folder: folder)
        XCTAssertEqual(empty.gaps.count, 1, "no map data, nothing found and nothing made up")
        try putTown()
        XCTAssertTrue(RoutePaths.covers(at(300, 300), folder: folder)); XCTAssertFalse(RoutePaths.covers(RouteFix(lat: 10, lon: 10), folder: folder))
        let p = await RoutePaths.fill(plan(at(300, 300), at(1_200, 900), at(300, 1_500), shape: .loop), folder: folder)
        XCTAssertTrue(p.gaps.isEmpty); XCTAssertTrue(p.usesMapData)
        XCTAssertEqual(p.meters, 1_500 + 1_500 + 1_200, accuracy: 40, "along the streets")
        XCTAssertEqual(p.climb, 0); XCTAssertEqual(p.straightMeters, 0, accuracy: 1)
        // A point far outside the region stays open.
        let out = await RoutePaths.fill(plan(at(300, 300), at(300, 20_000)), folder: folder)
        XCTAssertEqual(out.gaps.count, 1)
        var ride = plan(at(300, 300), at(1_200, 900)).applying(.family(.cycling))
        ride = await RoutePaths.fill(ride, folder: folder)
        XCTAssertEqual(ride.gaps.count, 1, "the streets of this town are for walkers")
        let ground = await RoutePaths.ground(around: at(3_000, 3_000), reach: 1_000, folder: folder)
        XCTAssertGreaterThan(ground.ways.count, 50); XCTAssertTrue(ground.roads.isEmpty)
        let none = await RoutePaths.ground(around: RouteFix(lat: 10, lon: 10), reach: 1_000, folder: folder)
        XCTAssertEqual(none, RoutePaths.Ground())
    }

    func testAPlannedWayIsKeptChangedAndDeleted() async throws {
        let store = try await WhoopStore.inMemory()
        do { try await PlannedRouteBook.save(plan(at(0, 0)), name: "x", store: store, now: now); XCTFail("one point is no way") } catch { XCTAssertEqual(error as? PlannedRouteBook.Refusal, .notReady) }
        let first = try await PlannedRouteBook.save(plan(at(0, 0), at(0, 2_000)), name: "  Canal  ", store: store, now: now)
        XCTAssertEqual(first.name, "Canal"); XCTAssertTrue(first.plan.gaps.isEmpty)
        try await PlannedRouteBook.save(plan(at(0, 0), at(50, 0)), name: "", store: store, now: now + 10)
        var list = try await PlannedRouteBook.entries(store: store)
        XCTAssertEqual(list.map(\.name), ["", "Canal"]); XCTAssertEqual(list.map(\.canBeFollowed), [false, true])
        XCTAssertEqual(list[1].distanceM, 2_000, accuracy: 3); XCTAssertNil(list[1].climbAboutM); XCTAssertFalse(list[1].isLoop)
        try await PlannedRouteBook.save(first.plan.applying(.shape(.outAndBack)), name: "Canal twice", id: first.id, store: store, now: now + 20)
        list = try await PlannedRouteBook.entries(store: store)
        XCTAssertEqual(list.map(\.name), ["", "Canal twice"], "a change keeps its place in the list"); XCTAssertTrue(list[1].isLoop)
        let page = try await OwnRouteBook.page(store: store, now: now, timeZone: zone)
        XCTAssertEqual(page.planned.count, 2); XCTAssertTrue(page.routes.isEmpty)
        // One that cannot be read is left out and not lost.
        try await store.upsertRaceRecord(.plannedRoute, RaceRecord(id: "new", json: "{}", updatedAt: now))
        list = try await PlannedRouteBook.entries(store: store); XCTAssertEqual(list.count, 2)
        let stored = try await store.raceRecords(.plannedRoute); XCTAssertEqual(stored.count, 3)
        try await PlannedRouteBook.delete(first.id, store: store)
        list = try await PlannedRouteBook.entries(store: store); XCTAssertEqual(list.count, 1)
    }

    func testAWayGoesOutAsAFileAndComesBackOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let r = try await PlannedRouteBook.save(plan(at(0, 0), at(0, 3_000), at(2_000, 3_000)), name: "Bridge & back", store: store, now: now)
        let whole = try await PlannedRouteBook.gpx(r.id, whole: true, title: "Run", store: store, now: now, timeZone: zone)
        let data = try XCTUnwrap(whole), text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("Bridge &amp; back")); XCTAssertFalse(text.contains("<time>")); XCTAssertFalse(text.contains("OpenStreetMap"))
        let same = try await PlannedRouteBook.bring(data, fileName: "Bridge.gpx", family: .running, store: store, now: now + 5)
        XCTAssertEqual(same.id, r.id, "the same way twice is one")
        // For others: without what lies around the start and the end.
        let shared = try await PlannedRouteBook.gpx(r.id, whole: false, title: "Run", store: store, now: now, timeZone: zone)
        let cut = try XCTUnwrap(CourseFile.read(XCTUnwrap(shared)))
        for end in [at(0, 0), at(2_000, 3_000)] { for p in cut.points { XCTAssertGreaterThan(RouteMatch.length([RouteFix(lat: p.lat, lon: p.lon), end]), 100) } }
        try await PlannedRouteBook.delete(r.id, store: store)
        let back = try await PlannedRouteBook.bring(data, fileName: "My_way.gpx", family: .walking, store: store, now: now + 9)
        XCTAssertEqual(back.name, "My way"); XCTAssertEqual(back.plan.family, .walking); XCTAssertEqual(back.plan.meters, 5_000, accuracy: 15)
        let before = try await PlannedRouteBook.all(store: store).count
        let again = try await PlannedRouteBook.bring(data, fileName: "again.gpx", family: .walking, store: store, now: now + 10); XCTAssertEqual(again.id, back.id)
        let ride = try await PlannedRouteBook.bring(data, fileName: "ride.gpx", family: .cycling, store: store, now: now + 11)
        XCTAssertNotEqual(ride.id, back.id, "the same way as a ride is a route of its own"); XCTAssertEqual(ride.plan.family, .cycling)
        let after = try await PlannedRouteBook.all(store: store).count; XCTAssertEqual(after, before + 1)
        for bad in ["", "hello", "<gpx></gpx>"] {
            do { _ = try await PlannedRouteBook.bring(Data(bad.utf8), fileName: "a", family: .running, store: store, now: now); XCTFail(bad) } catch { XCTAssertEqual(error as? PlannedRouteBook.Refusal, .file) }
        }
        do { _ = try await PlannedRouteBook.gpx("gone", whole: true, title: "", store: store, now: now, timeZone: zone); XCTFail("gone") } catch { XCTAssertEqual(error as? PlannedRouteBook.Refusal, .notFound) }
        XCTAssertEqual(PlannedRouteBook.fileName("Öder Weg / 12"), "forge-route-der-weg-12.gpx"); XCTAssertEqual(PlannedRouteBook.fileName("散歩"), "forge-route.gpx")
    }

    func testALineOfApplesStaysOutOfTheStoreAndOutOfFiles() async throws {
        let store = try await WhoopStore.inMemory(), secret = at(400, 1_500)
        var p = plan(at(0, 0), at(0, 3_000), at(2_000, 3_000))
        p.fill(p.gaps[0], path: [at(0, 0), secret, at(0, 3_000)], source: .apple)
        let r = try await PlannedRouteBook.save(p, name: "Lake", store: store, now: now)
        XCTAssertGreaterThan(PlannedRouteBook.Entry(r).line.count, 3, "what was just planned is still shown")
        XCTAssertEqual(PlannedRouteBook.Entry(r).keptLine.count, 3)
        let row = try await store.raceRecord(.plannedRoute, id: r.id)
        let written = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(XCTUnwrap(row).json.utf8)) as? [String: Any])
        let legs = try XCTUnwrap((written["plan"] as? [String: Any])?["legs"] as? [[String: Any]])
        XCTAssertEqual(legs.map { RouteMatch.decode($0["line"] as? String ?? "")?.count }, [2, 2])
        let list = try await PlannedRouteBook.entries(store: store), e = try XCTUnwrap(list.first)
        XCTAssertTrue(e.isBare && e.usesApple); XCTAssertEqual(e.line, e.keptLine); XCTAssertEqual(e.distanceM, r.plan.meters, accuracy: 2)
        XCTAssertTrue(RoutePlanText.notes(r.plan.kept).contains(RoutePlanText.bare)); XCTAssertFalse(RoutePlanText.notes(r.plan).contains(RoutePlanText.bare))
        let whole = try await PlannedRouteBook.gpx(r.id, whole: true, title: "", store: store, now: now, timeZone: zone)
        XCTAssertEqual(try XCTUnwrap(CourseFile.read(XCTUnwrap(whole))).points.count, 3)
    }

    func testAFileWithMapDataNamesItsMakers() {
        let text = RouteExporter.plannedGpx(name: "a", type: "running", parts: [[RoutePoint(lat: 1, lon: 2), RoutePoint(lat: 1.1, lon: 2)], [], [RoutePoint(lat: 3, lon: 2)]],
                                            credit: .init(author: "OpenStreetMap contributors", license: "https://example.org"))
        XCTAssertTrue(text.contains("<copyright author=\"OpenStreetMap contributors\">")); XCTAssertEqual(text.components(separatedBy: "<trkseg>").count, 3)
    }

    func testAFileOfAWorkoutLeavesOutThePrivatePlacesUntilTheWearerSaysNo() async throws {
        let store = try await WhoopStore.inMemory()
        let points = (0...100).map { at(0, Double($0) * 30) }
        let way = RouteFiles.Way(route: points.map { RoutePoint(lat: $0.lat, lon: $0.lon) }, heights: (0...100).map { Double($0) }, starts: [0])
        var out = try await RouteFiles.cut(way, from: now, to: now + 1_000, store: store)
        XCTAssertEqual(out, way, "nothing marked, nothing cut")
        _ = try await WayBook.savePlace(name: "Home", lat: points[0].lat, lon: points[0].lon, radiusM: 500, store: store, now: now)
        out = try await RouteFiles.cut(way, from: now, to: now + 1_000, store: store)
        XCTAssertTrue(out.isCut); XCTAssertLessThan(out.route.count, 88); XCTAssertGreaterThan(out.route.count, 78)
        XCTAssertEqual(out.times?.last, now + 1_000); XCTAssertEqual(out.heights?.count, out.route.count); XCTAssertEqual(out.times?.count, out.route.count)
        XCTAssertGreaterThan(try XCTUnwrap(out.times?.first), now + 130, "the times stay where they were")
        try await RouteFiles.setHides(false, store: store, now: now)
        out = try await RouteFiles.cut(way, from: now, to: now + 1_000, store: store); XCTAssertEqual(out, way)
        try await RouteFiles.setHides(true, store: store, now: now)
        try await store.upsertRaceRecord(.privacyPlace, RaceRecord(id: "x", json: "{}", updatedAt: now))
        do { _ = try await RouteFiles.cut(way, from: now, to: now + 1_000, store: store); XCTFail("a place nobody can read") } catch { XCTAssertEqual(error as? WayBook.PlaceRefusal, .unreadable) }
    }
}
