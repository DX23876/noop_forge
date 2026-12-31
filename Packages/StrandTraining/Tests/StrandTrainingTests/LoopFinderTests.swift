import XCTest
@testable import StrandTraining

/// Loops and region files on an invented town: streets every 150 metres, bent a little, a main road every tenth street. It is 12 km wide, so the file has several blocks.
final class LoopFinderTests: XCTestCase {
    private static let side = 81
    private static func id(_ x: Int, _ y: Int) -> Int { y * side + x }
    private static func point(_ x: Int, _ y: Int) -> WayPoint {
        let bend = Double((x * 7 + y * 13) % 5 - 2) * 12
        return WayPoint(50 + (Double(y) * 150 + bend) / 111_195, 8 + (Double(x) * 150 - bend) / (111_195 * cos(50 * .pi / 180)))
    }
    private static func street(_ a: Int, _ b: Int, _ kind: WayKind, _ surface: WaySurface = .paved, _ access: WayAccess = [.foot, .ride, .rideBack]) -> WayRegion.Edge {
        func p(_ n: Int) -> WayPoint { point(n % side, n / side) }
        return .init(a: a, b: b, kind: kind, surface: surface, access: access, meters: p(a).meters(to: p(b)))
    }
    private static func town(_ surface: (Int, Bool) -> WaySurface = { _, _ in .paved }, access: WayAccess = [.foot, .ride, .rideBack], height: (WayPoint) -> Int = { _ in 100 }) -> WayRegion {
        var out: [WayRegion.Edge] = []
        for y in 0..<side { for x in 0..<side {
            if x + 1 < side { out.append(street(id(x, y), id(x + 1, y), y % 10 == 0 ? .primary : .residential, surface(y, false), access)) }
            if y + 1 < side { out.append(street(id(x, y), id(x, y + 1), x % 10 == 0 ? .primary : .residential, surface(x, true), access)) }
        } }
        let points = (0..<(side * side)).map { point($0 % side, $0 / side) }
        return WayRegion(points: points, heights: points.map(height), edges: out)
    }
    private static let flat = town()
    private let middle = LoopFinderTests.point(41, 41)

    // MARK: The file

    /// A bend in a street, a footway only for walkers, and a hill in between two crossings.
    private func varied() -> WayRegion {
        let points = (0..<(Self.side * Self.side)).map { Self.point($0 % Self.side, $0 / Self.side) }
        var edges: [WayRegion.Edge] = []
        for n in 0..<(Self.side * Self.side) where n % Self.side + 1 < Self.side { edges.append(Self.street(n, n + 1, .residential)) }
        for n in 0..<(Self.side * (Self.side - 1)) { edges.append(Self.street(n, n + Self.side, .track, .gravel, .foot)) }
        edges[0].line = [WayPoint(lat: points[0].lat + 60, lon: points[0].lon + 90)]
        edges[5].turns = [130, 90]
        edges[7].access.insert(.closedAtTimes)
        return WayRegion(points: points, heights: points.map { Int(100 + 40 * sin(Double($0.lat) / 90)) }, edges: edges)
    }

    func testARegionSurvivesItsFile() throws {
        let made = varied(), data = WayRegionFile.encode(made, id: "town", date: "2026-12-16"), file = try WayRegionFile(data), read = try file.region()
        try file.check()
        XCTAssertEqual(file.id, "town"); XCTAssertEqual(file.date, "2026-12-16"); XCTAssertGreaterThan(file.blockCount, 3)
        XCTAssertTrue(file.box.contains(middle.fix)); XCTAssertGreaterThan(file.box.room(middle.fix), 5_000); XCTAssertLessThan(file.box.room(RouteFix(lat: 52, lon: 13)), 0)
        XCTAssertEqual(read.points, made.points); XCTAssertEqual(read.heights, made.heights); XCTAssertEqual(read.turns, made.turns); XCTAssertEqual(read.turns.count, 2)
        XCTAssertEqual(read.first, made.first); XCTAssertEqual(read.out, made.out); XCTAssertEqual(read.access, made.access); XCTAssertEqual(read.kinds, made.kinds); XCTAssertEqual(read.surfaces, made.surfaces)
        for (a, b) in zip(read.meters, made.meters) { XCTAssertEqual(a, b, accuracy: 0.051) }
        for e in 0..<Int32(made.edgeCount) { XCTAssertEqual(read.shape(e << 1), made.shape(e << 1)); XCTAssertEqual(made.shape(e << 1 | 1), made.shape(e << 1).reversed()) }
        XCTAssertEqual(WayRegionFile.encode(read, id: "town", date: "2026-12-16"), data)
    }

    func testOnlyTheBlocksAroundTheStartAreRead() throws {
        let file = try WayRegionFile(WayRegionFile.encode(Self.flat, id: "t", date: "d")), all = try file.region(), part = try file.region(around: Self.point(5, 5), reach: 1_000)
        XCTAssertGreaterThan(part.nodeCount, 100); XCTAssertLessThan(part.nodeCount, all.nodeCount * 3 / 4)
        let known = Set(all.points); XCTAssertTrue(part.points.allSatisfy(known.contains))
        // Every way between two junctions that were read is there.
        let mine = Set(part.points), whole = (0..<all.edgeCount).filter { mine.contains(all.points[Int(all.from[$0])]) && mine.contains(all.points[Int(all.to[$0])]) }.count
        XCTAssertEqual(part.edgeCount, whole)
        XCTAssertEqual(try file.region(around: WayPoint(10, 10), reach: 1_000).nodeCount, 0)
        XCTAssertTrue(LoopFinder(try file.region(around: WayPoint(10, 10), reach: 1_000), sport: .running).loops(from: WayPoint(10, 10), LoopWish(.running, meters: 5_000)).isEmpty)
        // The part is enough for the same loops.
        let wish = LoopWish(.running, meters: 5_000), near = try file.region(around: middle, reach: wish.reach)
        let a = LoopFinder(all, sport: .running), b = LoopFinder(near, sport: .running)
        XCTAssertEqual(a.loops(from: middle, wish).map { a.line($0) }, b.loops(from: middle, wish).map { b.line($0) })
    }

    func testADamagedOrStrangeFileIsRefusedWithItsReason() throws {
        let good = WayRegionFile.encode(Self.flat, id: "t", date: "d")
        func problem(_ d: Data) -> WayRegionFile.Problem? { do { try WayRegionFile(d).check(); return nil } catch { return error as? WayRegionFile.Problem } }
        XCTAssertNil(problem(good)); XCTAssertEqual(problem(Data()), .notARegion); XCTAssertEqual(problem(Data("something else".utf8)), .notARegion)
        for n in [8, 10, 40, good.count / 2, good.count - 1] { XCTAssertEqual(problem(good.prefix(n)), .damaged) }
        XCTAssertEqual(problem(good + Data([0])), .damaged)
        var other = good; other[6] = 3; XCTAssertEqual(problem(other), .tooNew); other[6] = 1; XCTAssertEqual(problem(other), .tooOld)
        XCTAssertEqual(problem(Data("NFWAYS1\n1234".utf8)), .tooOld)
        for i in stride(from: 8, to: good.count, by: good.count / 300) { var bad = good; bad[i] ^= 0x91; XCTAssertEqual(problem(bad), .damaged, "byte \(i)") }
        // Also with a data slice, whose first index is not zero.
        XCTAssertNil(problem((Data([1, 2, 3]) + good).dropFirst(3)))
    }

    /// The checksum guards against damage. A file that was made wrong on purpose must still not crash.
    func testAForgedBlockNeverCrashes() throws {
        let good = WayRegionFile.encode(varied(), id: "t", date: "d"), file = try WayRegionFile(good), b = file.blocks[0]
        var random = SystemRandomNumberGenerator(), refused = 0
        for _ in 0..<300 {
            var bytes = Array(good[b.at..<(b.at + b.bytes)])
            for _ in 0..<Int.random(in: 1...4, using: &random) { bytes[Int.random(in: 0..<bytes.count, using: &random)] = UInt8.random(in: 0...255, using: &random) }
            // The header names the new checksum, and its own is made to fit.
            func four(_ v: UInt32) -> [UInt8] { var w = ByteWriter(); w.four(v); return w.bytes }
            var all = [UInt8](good)
            all.replaceSubrange(b.at..<(b.at + b.bytes), with: bytes)
            let length = file.blocks[0].at - 16, old = four(b.checksum), at = try XCTUnwrap((12..<(12 + length)).first { Array(all[$0..<($0 + 4)]) == old })
            all.replaceSubrange(at..<(at + 4), with: four(Checksum.of(bytes)))
            all.replaceSubrange((12 + length)..<(16 + length), with: four(Checksum.of(Array(all[12..<(12 + length)]))))
            do {
                let region = try WayRegionFile(Data(all)).region()
                _ = LoopFinder(region, sport: .running).loops(from: middle, LoopWish(.running, meters: 3_000), headings: 2)
            } catch { refused += 1 }
        }
        XCTAssertGreaterThan(refused, 20)
    }

    // MARK: Loops

    func testLoopsCloseFitTheLengthAndDoNotRepeatThemselves() throws {
        for (sport, km) in [(LoopWish.Sport.running, 5.0), (.running, 10), (.cycling, 20)] {
            let finder = LoopFinder(Self.flat, sport: sport), loops = finder.loops(from: middle, LoopWish(sport, meters: km * 1_000))
            XCTAssertEqual(loops.count, 3)
            for l in loops {
                let line = finder.line(l)
                XCTAssertEqual(line.first, line.last); XCTAssertEqual(line.first, middle)
                for (a, b) in zip(l.steps, l.steps.dropFirst()) { XCTAssertEqual(Self.flat.end(a), Self.flat.start(b), "no jump") }
                XCTAssertEqual(WayPoint.length(line), l.meters, accuracy: l.meters * 0.01); XCTAssertEqual(l.meters, km * 1_000, accuracy: km * 60)
                XCTAssertLessThan(l.twice, 0.05); XCTAssertLessThan(l.beside, 0.1); XCTAssertLessThan(l.bigRoad, 0.05, "a main road is crossed, not followed")
                XCTAssertEqual(l.climb, 0); XCTAssertEqual(l.firm, 1)
            }
            XCTAssertEqual(loops.map(\.score), loops.map(\.score).sorted())
            XCTAssertEqual(finder.loops(from: middle, LoopWish(sport, meters: km * 1_000)).map(\.steps), loops.map(\.steps), "the same wish, the same loops")
        }
    }

    func testFlatAndHillyMoveTheLoop() throws {
        // Flat in the west, waves of 60 metres in the east.
        let edge = Self.point(41, 0).lon
        let finder = LoopFinder(Self.town { p in p.lon < edge ? 100 : Int(100 + 30 * (1 - cos(Double(p.lon - edge) / 500))) }, sport: .running)
        let low = try XCTUnwrap(finder.loops(from: middle, LoopWish(.running, meters: 8_000, hills: .flat)).first), high = try XCTUnwrap(finder.loops(from: middle, LoopWish(.running, meters: 8_000, hills: .hilly)).first)
        XCTAssertLessThan(low.climbPerKm, 6); XCTAssertGreaterThan(high.climbPerKm, 10); XCTAssertEqual(high.meters, 8_000, accuracy: 800)
        // Where there is no hill, the wish still gets loops, and the true climb.
        XCTAssertEqual(LoopFinder(Self.flat, sport: .running).loops(from: middle, LoopWish(.running, meters: 8_000, hills: .hilly)).first?.climb, 0)
    }

    func testGroundOneWaysAndClosedWays() throws {
        // Two of three streets north to south are gravel; the wish for firm ground still needs some of them.
        let finder = LoopFinder(Self.town({ n, north in north && n % 3 != 0 ? .gravel : .paved }), sport: .cycling)
        let firm = try XCTUnwrap(finder.loops(from: middle, LoopWish(.cycling, meters: 12_000, ground: .firm)).first), soft = try XCTUnwrap(finder.loops(from: middle, LoopWish(.cycling, meters: 12_000, ground: .soft)).first)
        XCTAssertGreaterThan(firm.firm, soft.firm)
        // One-way streets are ridden one way, and walked both ways.
        let region = Self.town(access: [.foot, .ride])
        for l in LoopFinder(region, sport: .cycling).loops(from: middle, LoopWish(.cycling, meters: 10_000)) {
            for s in l.steps { XCTAssertTrue(WayAccess(rawValue: region.access[Int(s >> 1)]).contains(s & 1 == 0 ? .ride : .rideBack)) }
        }
        XCTAssertFalse(LoopFinder(region, sport: .running).loops(from: middle, LoopWish(.running, meters: 5_000)).isEmpty)
        XCTAssertTrue(LoopFinder(Self.town(access: .foot), sport: .cycling).loops(from: middle, LoopWish(.cycling, meters: 10_000)).isEmpty)
    }

    func testNothingIsFoundWhereThereIsNoRegionAndTheTimeLimitHolds() {
        let finder = LoopFinder(Self.flat, sport: .running)
        XCTAssertTrue(finder.loops(from: WayPoint(52, 13), LoopWish(.running, meters: 5_000)).isEmpty); XCTAssertTrue(finder.loops(from: middle, LoopWish(.running, meters: 5_000), until: Date.distantPast).isEmpty)
        XCTAssertTrue(finder.wasStopped, "nothing found because the time was up, which is not the same as nothing there")
        XCTAssertFalse(finder.loops(from: middle, LoopWish(.running, meters: 5_000)).isEmpty); XCTAssertFalse(finder.wasStopped)
        XCTAssertTrue(finder.loops(from: WayPoint(.nan, .infinity), LoopWish(.running, meters: 5_000)).isEmpty); XCTAssertTrue(finder.loops(from: middle, LoopWish(.running, meters: .nan)).isEmpty)
    }

    func testAWayClosedAtTimesIsKnown() {
        for (access, closed) in [([.foot], false), ([.foot, .closedAtTimes], true)] as [(WayAccess, Bool)] {
            let finder = LoopFinder(Self.town(access: access), sport: .running), loops = finder.loops(from: middle, LoopWish(.running, meters: 5_000))
            XCTAssertFalse(loops.isEmpty); XCTAssertTrue(loops.allSatisfy { finder.isClosedAtTimes($0) == closed })
        }
        XCTAssertEqual(WayAccess([.ride, .closedAtTimes]).reversed, [.rideBack, .closedAtTimes])
    }

    func testAWayOutAndBackIsNotSoldAsALoop() {
        // A single road of ten kilometres with a small square at its end.
        func p(_ north: Double, _ east: Double) -> WayPoint { WayPoint(50 + north / 111_195, 8 + east / 71_474) }
        let points = (0...20).map { p(Double($0) * 500, 0) } + [p(10_300, 0), p(10_300, 300)]
        let edges = zip(points.indices, points.indices.dropFirst()).map { WayRegion.Edge(a: $0, b: $1, kind: .path, surface: .unknown, access: .foot, meters: points[$0].meters(to: points[$1])) }
            + [.init(a: 22, b: 20, kind: .path, surface: .unknown, access: .foot, meters: 424)]
        let finder = LoopFinder(WayRegion(points: points, heights: points.map { _ in 0 }, edges: edges), sport: .running)
        XCTAssertNotNil(finder.nearest(p(5_000, 0))); XCTAssertTrue(finder.loops(from: p(5_000, 0), LoopWish(.running, meters: 10_000)).isEmpty)
    }

    // MARK: The session of the day

    func testTheSessionOfTheDayBecomesAWish() throws {
        func wish(_ k: SessionWay.Kind, _ f: PlannedDay.Family = .running) -> LoopWish? { SessionWay(k, f, meters: 8_000).flatMap(LoopWish.init) }
        XCTAssertEqual(wish(.recovery), LoopWish(.running, meters: 8_000, ground: .soft, hills: .flat)); XCTAssertEqual(wish(.easy), LoopWish(.running, meters: 8_000, ground: .soft))
        XCTAssertEqual(wish(.intervals), LoopWish(.running, meters: 8_000, ground: .firm, hills: .flat)); XCTAssertEqual(wish(.hills)?.hills, .hilly)
        XCTAssertEqual(wish(.recovery, .cycling)?.ground, .firm); XCTAssertEqual(wish(.long), LoopWish(.running, meters: 8_000))
        XCTAssertNil(try XCTUnwrap(SessionWay(.easy, .running, seconds: 1_800)).meters); XCTAssertNil(SessionWay(.easy, .running, seconds: 1_800).flatMap(LoopWish.init), "a time without a pace is no length")
    }

    // MARK: The way between two places

    func testAWayBeginsAndEndsOnAWayAndNotOnlyAtJunctions() throws {
        let finder = LoopFinder(Self.flat, sport: .running)
        // In the middle of a street, some metres beside it.
        func between(_ a: WayPoint, _ b: WayPoint) -> WayPoint { WayPoint(lat: (a.lat + b.lat) / 2 + 8, lon: (a.lon + b.lon) / 2) }
        let a = between(Self.point(33, 33), Self.point(34, 33)), b = between(Self.point(37, 36), Self.point(38, 36))
        let way = try XCTUnwrap(finder.way(from: a, to: b))
        XCTAssertLessThan(way.startAwayM, 20); XCTAssertLessThan(way.endAwayM, 20)
        let line = way.line
        XCTAssertLessThan(try XCTUnwrap(line.first.map { WayPoint($0.lat, $0.lon).meters(to: a) }), 20)
        XCTAssertLessThan(try XCTUnwrap(line.last.map { WayPoint($0.lat, $0.lon).meters(to: b) }), 20)
        let straight = a.meters(to: b), length = RouteMatch.length(line)
        XCTAssertGreaterThan(length, straight); XCTAssertLessThan(length, 1.6 * straight, "no way round")
        // Every step stays on a street: no jump longer than one.
        for (p, q) in zip(line, line.dropFirst()) { XCTAssertLessThan(RouteMatch.distance(p, q), 220) }
        XCTAssertEqual(Set(way.heights), [100])
        // The same way back.
        let back = try XCTUnwrap(finder.way(from: b, to: a))
        XCTAssertEqual(RouteMatch.length(back.line), length, accuracy: 0.15 * length)
    }

    func testAWayOnOneStreetIsThePartBetweenTheTwoPlaces() throws {
        let finder = LoopFinder(Self.flat, sport: .running), a = Self.point(33, 33), b = Self.point(34, 33)
        func share(_ f: Double) -> WayPoint { WayPoint(lat: a.lat + Int32(Double(b.lat - a.lat) * f), lon: a.lon + Int32(Double(b.lon - a.lon) * f)) }
        let way = try XCTUnwrap(finder.way(from: share(0.2), to: share(0.7)))
        XCTAssertEqual(RouteMatch.length(way.line), a.meters(to: b) / 2, accuracy: 6)
        let back = try XCTUnwrap(finder.way(from: share(0.7), to: share(0.2)))
        XCTAssertEqual(back.line.first, way.line.last); XCTAssertEqual(back.line.last, way.line.first)
    }

    func testAWayLeadsAroundAHillWhenAskedTo() throws {
        func p(_ north: Double, _ east: Double) -> WayPoint { WayPoint(50 + north / 111_195, 8 + east / 71_474) }
        // Straight over a hill of forty metres, or a sixth farther around it.
        let points = [p(0, 0), p(500, 0), p(1_000, 0), p(500, 300)]
        let edges = [(0, 1), (1, 2), (0, 3), (3, 2)].map { a, b in WayRegion.Edge(a: a, b: b, kind: .path, surface: .unknown, access: .foot, meters: points[a].meters(to: points[b])) }
        let finder = LoopFinder(WayRegion(points: points, heights: [0, 40, 0, 0], edges: edges), sport: .running)
        XCTAssertEqual(RouteMatch.length(try XCTUnwrap(finder.way(from: points[0], to: points[2])).line), 1_000, accuracy: 10)
        XCTAssertEqual(RouteMatch.length(try XCTUnwrap(finder.way(from: points[0], to: points[2], avoidsSteep: true)).line), 1_166, accuracy: 12)
    }

    func testARideKeepsOffWaysItMayNotTake() throws {
        // Every street open to walkers only: no way for a bike anywhere.
        let walkers = Self.town(access: .foot), a = Self.point(33, 33), b = Self.point(36, 35)
        XCTAssertNil(LoopFinder(walkers, sport: .cycling).way(from: a, to: b))
        XCTAssertNotNil(LoopFinder(walkers, sport: .running).way(from: a, to: b))
        XCTAssertNil(LoopFinder(WayRegion(points: [], heights: [], edges: []), sport: .running).way(from: a, to: b))
    }

    func testTheHeightsAlongAWayAreItsClimb() throws {
        let west = Self.point(30, 40).lon
        let hill = Self.town(height: { p in 100 + Int(Double(p.lon - west) / 40) })
        let way = try XCTUnwrap(LoopFinder(hill, sport: .running).way(from: Self.point(31, 40), to: Self.point(39, 40)))
        let up = Double(Self.point(39, 40).lon - Self.point(31, 40).lon) / 40
        XCTAssertEqual(CourseRoute.climb(way.heights), up, accuracy: up * 0.3)
        // Each height has its place along the way, and the even ones run from the same start to the same end.
        XCTAssertEqual(way.heightsAtM.count, way.heights.count); XCTAssertEqual(way.heightsAtM, way.heightsAtM.sorted())
        let length = RouteMatch.length(way.line), even = way.evenHeights
        XCTAssertEqual(try XCTUnwrap(way.heightsAtM.last), length, accuracy: 0.02 * length)
        XCTAssertEqual(even.first, way.heights.first); XCTAssertEqual(try XCTUnwrap(even.last), try XCTUnwrap(way.heights.last), accuracy: 0.5)
        XCTAssertEqual(even.count, Int((try XCTUnwrap(way.heightsAtM.last) / 25).rounded()) + 1)
        XCTAssertEqual(even[even.count / 2], (even[0] + even[even.count - 1]) / 2, accuracy: 4, "an even slope is half way up in the middle")
    }

    func testTheGroundUnderAPlanIsLimited() {
        let d = Self.flat.drawing(around: middle, reach: 1_000)
        XCTAssertGreaterThan(d.roads.count, 5); XCTAssertGreaterThan(d.ways.count, 50)
        XCTAssertEqual(Self.flat.drawing(around: middle, reach: 5_000, most: 40).roads.count + Self.flat.drawing(around: middle, reach: 5_000, most: 40).ways.count, 40)
    }
}
