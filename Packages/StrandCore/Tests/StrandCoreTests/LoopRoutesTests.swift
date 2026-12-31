import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// Regions on the phone and loops out of them, on an invented town of 81 by 81 streets around 50.05 north, 8.08 east.
final class LoopRoutesTests: XCTestCase {
    private static let side = 81, t0 = 1_787_248_800
    private static func town(id: String = "town", date: String = "2026-12-16", access: WayAccess = [.foot, .ride, .rideBack], height: (WayPoint) -> Int = { _ in 100 }) -> Data {
        let points = (0..<(side * side)).map { n -> WayPoint in
            let x = n % side, y = n / side, bend = Double((x * 7 + y * 13) % 5 - 2) * 12
            return WayPoint(50 + (Double(y) * 150 + bend) / 111_195, 8 + (Double(x) * 150 - bend) / 71_474)
        }
        func street(_ a: Int, _ b: Int) -> WayRegion.Edge { .init(a: a, b: b, kind: .residential, surface: .paved, access: access, meters: points[a].meters(to: points[b])) }
        let edges = points.indices.flatMap { n in (n % side + 1 < side ? [street(n, n + 1)] : []) + (n + side < points.count ? [street(n, n + side)] : []) }
        return WayRegionFile.encode(WayRegion(points: points, heights: points.map(height), edges: edges), id: id, date: date)
    }
    private static let flat = town()
    private let middle = RouteFix(lat: 50.054, lon: 8.084)
    private var folder: URL!

    override func setUpWithError() throws { folder = FileManager.default.temporaryDirectory.appendingPathComponent("regions-\(UUID().uuidString)/maps") }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

    private func loaded(_ data: Data, _ change: (inout RouteRegions.Entry) -> Void = { _ in }) throws -> (URL, RouteRegions.Entry) {
        let at = folder.deletingLastPathComponent().appendingPathComponent("download"), file = try? WayRegionFile(data)
        try FileManager.default.createDirectory(at: at.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: at)
        var e = RouteRegions.Entry(id: file?.id ?? "town", names: ["en": "Invented town", "de": "Erfundene Stadt"], country: "DE", box: file?.box ?? .init(south: 50, west: 8, north: 51, east: 9),
                                   date: file?.date ?? "2026-12-16", file: "town.ways", bytes: data.count, sha256: try ExerciseMediaPack.sha256(of: at), version: 2)
        change(&e)
        return (at, e)
    }
    private func put(_ data: Data) throws { let (file, e) = try loaded(data); try RouteRegions.install(file, as: e, folder: folder) }

    func testTheListIsReadAndAStrangeOneRefused() throws {
        let (_, e) = try loaded(Self.flat), data = try JSONEncoder().encode(RouteRegions.List(regions: [e]))
        XCTAssertEqual(try RouteRegions.list(data).regions, [e])
        XCTAssertEqual(e.name("de-AT"), "Erfundene Stadt"); XCTAssertEqual(e.name("fr"), "Invented town")
        func refused(_ d: Data) -> RouteRegions.Refusal? { do { _ = try RouteRegions.list(d); return nil } catch { return error as? RouteRegions.Refusal } }
        XCTAssertEqual(refused(Data("x".utf8)), .notAList); XCTAssertEqual(refused(Data(#"{"format":2,"other":1}"#.utf8)), .listTooNew)
        for change in [{ $0.id = "../x" }, { $0.file = "a/b" }, { $0.sha256 = "1" }, { $0.names = [:] }, { $0.bytes = 0 }] as [(inout RouteRegions.Entry) -> Void] {
            var bad = e; change(&bad)
            XCTAssertEqual(refused(try JSONEncoder().encode(RouteRegions.List(regions: [bad]))), .notAList)
        }
        XCTAssertEqual(refused(try JSONEncoder().encode(RouteRegions.List(regions: [e, e]))), .notAList)
    }

    func testARegionIsCheckedBeforeItReplacesTheOldOne() throws {
        let (file, e) = try loaded(Self.flat), list = RouteRegions.List(regions: [e])
        XCTAssertEqual(RouteRegions.rows(list, folder: folder, here: middle).map(\.state), [.notLoaded])
        XCTAssertEqual(try RouteRegions.install(file, as: e, folder: folder).date, "2026-12-16")
        let row = try XCTUnwrap(RouteRegions.rows(list, folder: folder, here: middle).first)
        XCTAssertEqual(row.state, .loaded); XCTAssertTrue(row.isHere); XCTAssertEqual(row.loadedDate, "2026-12-16"); XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

        func refused(_ data: Data, _ change: (inout RouteRegions.Entry) -> Void = { _ in }) throws -> RouteRegions.Refusal? {
            let (f, e) = try loaded(data, change)
            do { try RouteRegions.install(f, as: e, folder: folder); return nil } catch { return error as? RouteRegions.Refusal }
        }
        var bent = Self.flat; bent[bent.count / 2] ^= 1
        XCTAssertEqual(try refused(bent), .damaged); XCTAssertEqual(try refused(bent) { $0.sha256 = e.sha256 }, .wrongFile); XCTAssertEqual(try refused(Self.flat.dropLast(9)) { $0.bytes = e.bytes }, .wrongFile)
        XCTAssertEqual(try refused(Data("a page that says not found".utf8)), .notARegion); XCTAssertEqual(try refused(Self.flat) { $0.version = 3 }, .tooNew)
        XCTAssertEqual(try refused(Self.town(id: "elsewhere")) { $0.id = "town" }, .wrongFile)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["town.ways"], "nothing half done stays, and the good file does"); XCTAssertEqual(RouteRegions.installed(in: folder).map(\.problem), [nil])

        var newer = e; newer.date = "2027-01-20"
        XCTAssertEqual(RouteRegions.rows(.init(regions: [newer]), folder: folder).map(\.state), [.update])
        newer.version = 3
        XCTAssertEqual(RouteRegions.rows(.init(regions: [newer]), folder: folder).map(\.state), [.loaded], "the one on the phone still works")
        newer.id = "other"
        XCTAssertEqual(RouteRegions.rows(.init(regions: [newer, e]), folder: folder, here: RouteFix(lat: 1, lon: 1)).map(\.state), [.loaded, .needsNewerApp])
        try put(Self.town(date: "2027-01-20")); XCTAssertEqual(RouteRegions.installed(in: folder).map(\.date), ["2027-01-20"])

        try Data("broken".utf8).write(to: folder.appendingPathComponent("town.ways"))
        XCTAssertEqual(RouteRegions.rows(list, folder: folder).map(\.state), [.broken])
        try RouteRegions.remove("../download", folder: folder); XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        try RouteRegions.remove("town", folder: folder); try RouteRegions.remove("town", folder: folder); XCTAssertTrue(RouteRegions.installed(in: folder).isEmpty)
    }

    func testLoopsForAChoiceAndForToday() async throws {
        try put(Self.town { Int(100 + 25 * (1 - cos(Double($0.lon) / 300))) })
        let store = try await WhoopStore.inMemory()
        func read(_ ask: LoopRoutes.Ask, _ at: RouteFix? = nil) async throws -> LoopRoutes.Result {
            try await LoopRoutes.read(ask, from: at ?? middle, folder: folder, store: store, now: Self.t0, timeZone: TimeZone(identifier: "UTC")!)
        }
        let own = try await read(.own(.running, meters: 8_000, seconds: nil, .any, .any))
        XCTAssertNil(own.missing); XCTAssertEqual(own.region, "town"); XCTAssertEqual(own.date, "2026-12-16"); XCTAssertEqual(own.loops.count, 3)
        for l in own.loops {
            XCTAssertEqual(l.meters, 8_000, accuracy: 800); XCTAssertEqual(l.line.first, l.line.last); XCTAssertEqual(RouteMatch.length(l.line), l.meters, accuracy: 100)
            XCTAssertEqual(l.ground, .firm); XCTAssertNil(l.seconds, "no pace is known"); XCTAssertGreaterThan(l.climbAboutM, 0); XCTAssertEqual(l.climbAboutM % 10, 0)
        }
        // Today's session decides ground and hills by itself.
        let hills = try await read(.kind(.hills, .running, meters: 8_000, seconds: nil)), easy = try await read(.kind(.easy, .cycling, meters: 12_000, seconds: nil))
        XCTAssertEqual(hills.wish?.hills, .hilly); XCTAssertEqual(easy.wish, LoopWish(.cycling, meters: 12_000)); XCTAssertFalse(easy.loops.isEmpty)
        let climbs = easy.loops.map { Double($0.climbAboutM) / $0.meters }; for (a, b) in zip(climbs, climbs.dropFirst()) { XCTAssertLessThan(a, b + 0.002, "the gentlest first") }
        // A time needs a pace. It comes from recorded ways.
        let blind = try await read(.own(.running, meters: nil, seconds: 3_000, .any, .any)); XCTAssertEqual(blind.missing, .noPace)
        let start = Self.t0 - 900_000
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 3_000, sport: "Running", source: "manual", durationS: 3_000, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                                                   distanceM: 9_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        _ = try await RouteDigests.put((0...600).map { .init(lat: 48 + Double($0) * 15 / 111_195, lon: 11, ts: Double(start + $0 * 5)) }, for: WorkoutKey(deviceId: "strap", startTs: start, sport: "Running"), store: store, now: 1)
        let timed = try await read(.own(.running, meters: nil, seconds: 3_000, .any, .any)), first = try XCTUnwrap(timed.loops.first)
        XCTAssertEqual(try XCTUnwrap(timed.wish).meters, 9_000, accuracy: 300); XCTAssertEqual(try XCTUnwrap(first.seconds), 3_000 * first.meters / 9_000, accuracy: 120)
    }

    func testWithoutMapDataTheOwnWaysAnswer() async throws {
        let store = try await WhoopStore.inMemory(), start = Self.t0 - 900_000
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 3_000, sport: "Running", source: "manual", durationS: 3_000, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                                                   distanceM: 9_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        let ok = try await RouteDigests.put((0...600).map { .init(lat: middle.lat + Double($0) * 15 / 111_195, lon: middle.lon, ts: Double(start + $0 * 5)) },
                                            for: WorkoutKey(deviceId: "strap", startTs: start, sport: "Running"), store: store, now: 1)
        XCTAssertTrue(ok)
        func own(_ meters: Double?, _ seconds: Double?) async throws -> LoopRoutes.Own {
            let r = try await LoopRoutes.read(.own(.running, meters: meters, seconds: seconds, .any, .any), from: middle, folder: folder, store: store, now: Self.t0, timeZone: TimeZone(identifier: "UTC")!)
            XCTAssertEqual(r.missing, .noRegion)
            return try XCTUnwrap(r.own)
        }
        let whole = try await own(nil, 3_000); XCTAssertEqual(whole.routes.count, 1); XCTAssertTrue(whole.turned.isEmpty, "the same way is not offered twice"); XCTAssertNil(whole.missing)
        let back = try await own(5_000, nil); XCTAssertTrue(back.routes.isEmpty); XCTAssertEqual(try XCTUnwrap(back.turned.first).turnsAtM, 2_500); XCTAssertNil(back.missing)
        let far = try await own(24_000, nil); XCTAssertTrue(far.isEmpty); XCTAssertEqual(far.missing, .noneThisLong)
        XCTAssertNotEqual(LoopText.missingOwn(.noneThisLong, forToday: false).id, LoopText.missingOwn(.noneThisLong, forToday: true).id)
        XCTAssertEqual([0, 0.04, 0.42, 0.97, 1].map { LoopText.known($0).id }, ["loops.known.none", "loops.known.none", "loops.known.about", "loops.known.all", "loops.known.all"])
    }

    func testTheReasonWhenThereIsNone() async throws {
        let store = try await WhoopStore.inMemory()
        func missing(_ ask: LoopRoutes.Ask, _ at: RouteFix? = nil) async throws -> LoopRoutes.Result {
            let r = try await LoopRoutes.read(ask, from: at ?? middle, folder: folder, store: store, now: Self.t0, timeZone: TimeZone(identifier: "UTC")!)
            XCTAssertTrue(r.loops.isEmpty)
            return r
        }
        let run = LoopRoutes.Ask.own(.running, meters: 8_000, seconds: nil, .any, .any)
        var r = try await missing(run); XCTAssertEqual(r.missing, .noRegion)
        XCTAssertEqual(r.own, LoopRoutes.Own(routes: [], turned: [], missing: .noRoutes))
        try put(Self.town(access: .foot))
        r = try await missing(run, RouteFix(lat: 52, lon: 13)); XCTAssertEqual(r.missing, .noRegion)
        r = try await missing(.own(.cycling, meters: 12_000, seconds: nil, .any, .any)); XCTAssertEqual(r.missing, .noWays)
        r = try await missing(.own(.running, meters: 90_000, seconds: nil, .any, .any)); XCTAssertEqual(r.missing, .length); XCTAssertEqual(r.longestM, 25_000)
        r = try await missing(.kind(.easy, .strength, meters: 5_000, seconds: nil)); XCTAssertEqual(r.missing, .noSession); XCTAssertNil(r.own)
        // One road of ten kilometres without a turn, once at the edge of its region and once with other places all around.
        func road(_ around: [WayPoint]) -> Data {
            let points = (0...20).map { WayPoint(50 + Double($0) * 500 / 111_195, 8) } + around
            let edges = (points.indices.dropFirst().filter { $0 <= 20 || $0 % 2 == 0 }).map { WayRegion.Edge(a: $0 - 1, b: $0, kind: .path, surface: .unknown, access: .foot, meters: points[$0 - 1].meters(to: points[$0])) }
            return WayRegionFile.encode(WayRegion(points: points, heights: points.map { _ in 0 }, edges: edges), id: "town", date: "2026-12-16")
        }
        try put(road([])); r = try await missing(run, RouteFix(lat: 50.045, lon: 8)); XCTAssertEqual(r.missing, .regionEnds)
        try put(road([WayPoint(49.8, 7.7), WayPoint(49.801, 7.7), WayPoint(50.3, 8.3), WayPoint(50.301, 8.3)])); r = try await missing(run, RouteFix(lat: 50.045, lon: 8)); XCTAssertEqual(r.missing, .noLoop)
        try Data("NFWAYS".utf8).write(to: folder.appendingPathComponent("town.ways"))
        // Where an unreadable file lies is not known, so it is no reason for this place. It is named beside it.
        r = try await missing(run); XCTAssertEqual(r.missing, .noRegion); XCTAssertEqual(r.brokenRegions, ["town"]); XCTAssertEqual(r.offers, [])
        var bent = Self.flat
        for i in stride(from: bent.count / 8, to: bent.count, by: bent.count / 50) { bent[i] ^= 1 }
        try bent.write(to: folder.appendingPathComponent("town.ways"))
        r = try await missing(run); XCTAssertEqual(r.missing, .broken); XCTAssertEqual(r.brokenRegions, ["town"])
        try put(Self.town(id: "other")); let found = LoopRoutes.find(LoopWish(.running, meters: 8_000), from: middle, folder: folder, metersPerSecond: nil)
        XCTAssertNil(found.missing); XCTAssertEqual(found.region, "other", "a damaged neighbour does not stand in the way")
    }

    func testRunningOutOfTimeIsNotNoLoop() throws {
        try put(Self.flat)
        let wish = LoopWish(.running, meters: 8_000)
        func find(_ s: LoopRoutes.Search = .init(), seconds: Double? = nil) -> LoopRoutes.Result { LoopRoutes.find(wish, from: middle, search: s, folder: folder, metersPerSecond: nil, seconds: seconds) }
        let stopped = find(seconds: 0)
        XCTAssertEqual(stopped.missing, .notFinished); XCTAssertTrue(stopped.isUnfinished); XCTAssertEqual(stopped.offers, [.longer, .looser])
        let again = find(.init(longer: true), seconds: 0); XCTAssertEqual(again.missing, .notFinished); XCTAssertEqual(again.offers, [.looser])
        XCTAssertEqual(find(.init(longer: true, looser: true), seconds: 0).offers, [], "nothing is offered twice")
        let done = find(); XCTAssertNil(done.missing); XCTAssertFalse(done.isUnfinished); XCTAssertEqual(done.offers, [])
        XCTAssertGreaterThan(LoopRoutes.Search(longer: true).seconds, LoopRoutes.Search().seconds)
        // Two regions hold the start and neither gets the time to answer: still not a word about the area.
        try put(Self.town(id: "other")); XCTAssertEqual(find(seconds: 0).missing, .notFinished)
    }

    func testLooserShowsWhatFitsLessAndSaysSo() throws {
        // A square of 9.2 km and nothing else: too short for 11 km, unless the wearer asks for less.
        func p(_ n: Double, _ e: Double) -> WayPoint { WayPoint(50 + n / 111_195, 8 + e / 71_474) }
        let ring = (0..<20).map { i -> WayPoint in let s = Double(i % 5) * 460; return [p(0, s), p(s, 2_300), p(2_300, 2_300 - s), p(2_300 - s, 0)][i / 5] }
        // A short dead end at every corner makes it a junction.
        let points = ring + ring.map { WayPoint(lat: $0.lat - 40, lon: $0.lon - 40) }
        let edges = ring.indices.flatMap { i in [WayRegion.Edge(a: i, b: (i + 1) % 20, kind: .path, surface: .unknown, access: .foot, meters: 460), .init(a: i, b: i + 20, kind: .path, surface: .unknown, access: .foot, meters: 53)] }
        try put(WayRegionFile.encode(WayRegion(points: points, heights: points.map { _ in 0 }, edges: edges), id: "town", date: "2026-12-16"))
        func find(_ s: LoopRoutes.Search) -> LoopRoutes.Result { LoopRoutes.find(LoopWish(.running, meters: 11_000), from: ring[0].fix, search: s, folder: folder, metersPerSecond: nil) }
        let strict = find(.init()); XCTAssertTrue(strict.loops.isEmpty); XCTAssertTrue(strict.offers.contains(.looser)); XCTAssertFalse(strict.offers.contains(.longer), "more time would not help")
        let loose = find(.init(looser: true)), loop = try XCTUnwrap(loose.loops.first); XCTAssertEqual(loop.meters, 9_200, accuracy: 60); XCTAssertEqual(loop.notes, [.fitsLess], "it is only shorter"); XCTAssertFalse(loose.offers.contains(.looser))
    }

    func testTheClimbIsRoundedAndNeverBare() {
        XCTAssertEqual([0, 4, 6, 61, 194, 212, 238, 1_349].map(LoopRoutes.about), [0, 0, 10, 60, 190, 200, 250, 1_350])
        XCTAssertEqual([0, 6, 12, 40].map(LoopRoutes.terrain), [.flat, .flat, .rolling, .hilly])
        func text(_ m: Int) -> String { LoopText.climb(.init(meters: 1, climbAboutM: m, terrain: .flat, seconds: nil, ground: .firm, firmShare: 1, softShare: 0, mainRoadShare: 0, twiceShare: 0, notes: [], line: [])).english }
        XCTAssertEqual(text(60), "About 60 m of climb"); XCTAssertEqual(text(0), "Hardly any climb")
    }

    /// What the tool wrote (`Tools/RouteRegions/example`), read by the app from the list to a loop.
    func testTheExampleOfTheToolGoesAllTheWay() throws {
        let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../Tools/RouteRegions/example").standardizedFileURL
        let entry = try XCTUnwrap(try RouteRegions.list(Data(contentsOf: example.appendingPathComponent("regions.json"))).regions.first)
        XCTAssertEqual(entry.name("de"), "Erfundene Stadt"); XCTAssertEqual(entry.attribution, RouteCredits.sources, "the names in the list are those the app shows")
        let done = try RouteRegions.install(example.appendingPathComponent(entry.file), as: entry, folder: folder)
        XCTAssertNil(done.problem); XCTAssertEqual(done.box, entry.box); XCTAssertEqual(done.date, entry.date)
        let here = RouteFix(lat: 1.127, lon: 1.127), loops = LoopRoutes.find(LoopWish(.running, meters: 5_000), from: here, folder: folder, metersPerSecond: nil).loops
        XCTAssertFalse(loops.isEmpty); for l in loops { XCTAssertEqual(l.meters, 5_000, accuracy: 500) }
        // Three kilometres to the street that is closed at night: some way over it is found and says so.
        let night = LoopRoutes.find(LoopWish(.running, meters: 3_000), from: RouteFix(lat: 1.1 + 2_700 / 111_195, lon: 1.127), folder: folder, metersPerSecond: nil).loops
        XCTAssertTrue(night.contains { $0.notes.contains(.closedAtTimes) })
    }

    func testCopiesLeftBehindAreSweptAway() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("half".utf8).write(to: folder.appendingPathComponent(".new-1"))
        try put(Self.flat); XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["town.ways"])
    }

    func testNotesTellWhatTheLandDoesNotGive() async throws {
        try put(Self.flat)
        let flat = LoopRoutes.find(LoopWish(.running, meters: 8_000, hills: .hilly), from: middle, folder: folder, metersPerSecond: nil)
        XCTAssertEqual(flat.loops.first?.notes, [.notHillier]); XCTAssertEqual(flat.loops.first?.climbAboutM, 0); XCTAssertEqual(flat.loops.first?.terrain, .flat)
        try put(Self.town { Int(200 + 100 * sin(Double($0.lat) / 60) * cos(Double($0.lon) / 60)) })
        let steep = LoopRoutes.find(LoopWish(.running, meters: 8_000, hills: .flat), from: middle, folder: folder, metersPerSecond: nil)
        XCTAssertEqual(steep.loops.first?.notes, [.notFlatter]); XCTAssertEqual(steep.loops.first?.terrain, .hilly)
    }

    func testEveryTextIsPlain() throws {
        let (_, e) = try loaded(Self.flat)
        let all = [LoopText.title, LoopText.method, LoopText.care, LoopText.climbMethod, LoopText.unfinished, LoopText.broken("Town"), LoopText.missing(.notFinished, .running, longer: true), RouteCredits.line, RouteCredits.license, RouteRegionText.title, RouteRegionText.intro, RouteRegionText.ask(e, language: "en")]
            + LoopRoutes.Ground.allCases.map(LoopText.ground) + LoopRoutes.Note.allCases.map(LoopText.note) + LoopRoutes.Missing.allCases.map { LoopText.missing($0, .cycling) }
            + LoopRoutes.Terrain.allCases.map(LoopText.terrain) + LoopRoutes.Offer.allCases.map(LoopText.offer)
            + LoopWish.Ground.allCases.map(LoopText.choice) + LoopWish.Hills.allCases.map(LoopText.choice) + RouteRegions.State.allCases.map(RouteRegionText.state) + RouteRegions.Refusal.allCases.map(RouteRegionText.refusal)
        for t in all { XCTAssertFalse(t.english.contains(" - ") || t.english.contains("–") || t.english.contains("—") || t.english.contains("%"), t.english) }
        XCTAssertEqual(LoopText.missing(.length, .running).english, "Loops can be 3 to 25 km long for this sport."); XCTAssertTrue(RouteRegionText.ask(e, language: "de").english.contains("Erfundene Stadt (1 MB)"))
    }
}
