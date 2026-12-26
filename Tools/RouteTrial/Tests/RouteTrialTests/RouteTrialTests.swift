import StrandTraining
import XCTest
@testable import RoutePlan
@testable import RouteTrial

/// The trial on an invented town: streets every 150 metres, bent a little, a main road every tenth street.
final class RouteTrialTests: XCTestCase {
    private static let side = 81
    private static func id(_ x: Int, _ y: Int) -> UInt64 { UInt64(y * 1_000 + x) }
    private static func point(_ x: Int, _ y: Int) -> WayPoint {
        let bend = Double((x * 7 + y * 13) % 5 - 2) * 12
        return WayPoint(50 + (Double(y) * 150 + bend) / 111_195, 8 + (Double(x) * 150 - bend) / (111_195 * cos(50 * .pi / 180)))
    }
    private static func town(kind: (Int) -> WayKind = { $0 % 10 == 0 ? .primary : .residential }, surface: WaySurface = .paved, access: WayAccess = [.foot, .ride, .rideBack]) -> [RawWay] {
        var out: [RawWay] = []
        for y in 0..<side { for x in 0..<side {
            if x + 1 < side { out.append(RawWay(a: id(x, y), b: id(x + 1, y), kind: kind(y), surface: surface, access: access, line: [point(x, y), point(x + 1, y)])) }
            if y + 1 < side { out.append(RawWay(a: id(x, y), b: id(x, y + 1), kind: kind(x), surface: surface, access: access, line: [point(x, y), point(x, y + 1)])) }
        } }
        return out
    }
    private static let flat = RegionBuilder.build(town()) { _ in 100 }.region
    private let middle = RouteTrialTests.point(41, 41)

    // MARK: The file

    func testARegionSurvivesItsFile() throws {
        // A hill, a bend in a street and a footway only for walkers.
        var ways = Self.town()
        ways[0].line.insert(WayPoint(lat: ways[0].line[0].lat + 60, lon: ways[0].line[0].lon + 90), at: 1)
        ways[5].access = .foot; ways[5].kind = .path; ways[5].surface = .gravel
        let made = RegionBuilder.build(ways) { 100 + 40 * sin(Double($0.lat) / 90) }.region, read = try Region(made.encoded())
        XCTAssertEqual(read.points, made.points)
        XCTAssertEqual(read.heights, made.heights)
        XCTAssertEqual(read.turns, made.turns)
        XCTAssertFalse(read.turns.isEmpty)
        XCTAssertEqual(read.first, made.first)
        XCTAssertEqual(read.out, made.out)
        XCTAssertEqual(read.access, made.access)
        XCTAssertEqual(read.kinds, made.kinds)
        XCTAssertEqual(read.surfaces, made.surfaces)
        for (a, b) in zip(read.meters, made.meters) { XCTAssertEqual(a, b, accuracy: 0.051) }
        for e in 0..<Int32(made.edgeCount) { XCTAssertEqual(read.shape(e << 1), made.shape(e << 1)) }
        XCTAssertEqual(made.shape(3), made.shape(2).reversed())
        XCTAssertEqual(read.encoded(), made.encoded())
    }

    func testADamagedFileIsRefusedAndNeverCrashes() throws {
        let good = Self.flat.encoded()
        XCTAssertThrowsError(try Region(Data("something else".utf8)))
        XCTAssertThrowsError(try Region(Data()))
        XCTAssertThrowsError(try Region(good.prefix(good.count / 2)))
        XCTAssertThrowsError(try Region(good + Data([0])))
        for i in stride(from: 8, to: good.count, by: good.count / 200) {
            var bad = good
            bad[i] ^= 0x91
            // Refused or read as another region: never a crash, also when it is searched.
            if let region = try? Region(bad), region.nodeCount > 0 { _ = LoopFinder(region, sport: .running).nearest(middle) }
        }
    }

    func testAlikeWaysAreJoinedIslandsAndDeadEndsLeftOut() {
        func p(_ m: Double) -> WayPoint { WayPoint(50 + m / 111_195, 8) }
        // Three pieces in a row to a crossing, one of them another surface; and a small network of its own.
        var ways = Self.town()
        let far = Self.id(0, 0)
        ways.append(RawWay(a: 900_001, b: 900_002, kind: .path, line: [p(-300), p(-200)]))
        ways.append(RawWay(a: 900_003, b: 900_002, kind: .path, access: [.foot], line: [p(-100), p(-200)]))
        ways.append(RawWay(a: 900_003, b: far, kind: .path, access: [.foot], line: [p(-100), Self.point(0, 0)]))
        ways.append(RawWay(a: 800_001, b: 800_002, kind: .residential, line: [WayPoint(51, 9), WayPoint(51.01, 9)]))
        let (all, report) = RegionBuilder.build(ways) { _ in 0 }
        XCTAssertEqual(report.islands, 1)
        // The path's piece, the two walkers' pieces as one, and the corner they reach, which is a crossing now.
        XCTAssertEqual(all.edgeCount, Self.flat.edgeCount + 3)
        let (short, cut) = RegionBuilder.build(ways, withoutDeadEnds: true) { _ in 0 }
        XCTAssertEqual(cut.deadEnds, 3)
        XCTAssertEqual(short.edgeCount, Self.flat.edgeCount)
    }

    func testTheTurningHeightsKeepTheClimb() {
        for seed in 1...40 {
            let k = Double(seed)
            let ground = (0...60).map { 200 + 14 * sin(Double($0) * k / 23) + 5 * sin(Double($0) * k / 7) }
            let kept = [ground[0]] + RegionBuilder.turning(ground) + [ground[60]]
            XCTAssertEqual(Climb.total(kept), Climb.total(ground), accuracy: max(6, Climb.total(ground) * 0.12), "seed \(seed)")
        }
        XCTAssertEqual(RegionBuilder.turning([10, 11, 10, 12, 11]), [])
        XCTAssertEqual(RegionBuilder.turning([10, 30, 10]), [30])
        XCTAssertEqual(Climb.total([10, 12, 10, 12, 10]), 0, "less than a step is noise")
        XCTAssertEqual(Climb.total([10, 20, 15, 25]), 20)
    }

    // MARK: Loops

    func testLoopsCloseFitTheLengthAndDoNotRepeatThemselves() throws {
        for (sport, km) in [(LoopSport.running, 5.0), (.running, 10), (.cycling, 20)] {
            let finder = LoopFinder(Self.flat, sport: sport), loops = finder.loops(from: middle, LoopWish(sport, meters: km * 1_000))
            XCTAssertEqual(loops.count, 3)
            for l in loops {
                let line = finder.line(l)
                XCTAssertEqual(line.first, line.last)
                XCTAssertEqual(line.first, middle)
                for (a, b) in zip(l.steps, l.steps.dropFirst()) { XCTAssertEqual(Self.flat.end(a), Self.flat.start(b), "no jump") }
                XCTAssertEqual(RegionBuilder.length(line), l.meters, accuracy: l.meters * 0.01)
                XCTAssertEqual(l.meters, km * 1_000, accuracy: km * 60)
                XCTAssertLessThan(l.twice, 0.05)
                XCTAssertLessThan(l.beside, 0.1)
                XCTAssertLessThan(l.bigRoad, 0.05, "a main road is crossed, not followed")
                XCTAssertEqual(l.climb, 0)
                XCTAssertEqual(l.firm, 1)
            }
            XCTAssertEqual(loops.map(\.score), loops.map(\.score).sorted())
            XCTAssertEqual(finder.loops(from: middle, LoopWish(sport, meters: km * 1_000)).map(\.steps), loops.map(\.steps), "the same wish, the same loops")
        }
    }

    func testAWishedClimbMovesTheLoop() throws {
        // Flat in the west, waves of 60 metres in the east.
        let edge = Self.point(41, 0).lon
        let region = RegionBuilder.build(Self.town()) { p in p.lon < edge ? 100 : 100 + 30 * (1 - cos(Double(p.lon - edge) / 500)) }.region
        let finder = LoopFinder(region, sport: .running)
        let low = try XCTUnwrap(finder.loops(from: middle, LoopWish(.running, meters: 8_000, climb: 0)).first)
        let high = try XCTUnwrap(finder.loops(from: middle, LoopWish(.running, meters: 8_000, climb: 150)).first)
        XCTAssertLessThan(low.climb, 40)
        XCTAssertEqual(high.climb, 150, accuracy: 45)
        XCTAssertEqual(high.meters, 8_000, accuracy: 640)
    }

    func testGroundOneWaysAndClosedWays() throws {
        // Every street north to south is gravel; the wish for firm ground still needs some of them.
        let mixed = Self.town().map { w -> RawWay in
            var w = w
            if w.b - w.a == 1_000, w.a % 3 != 0 { w.surface = .gravel }
            return w
        }
        let finder = LoopFinder(RegionBuilder.build(mixed) { _ in 0 }.region, sport: .cycling)
        let firm = try XCTUnwrap(finder.loops(from: middle, LoopWish(.cycling, meters: 12_000, ground: .firm)).first)
        let soft = try XCTUnwrap(finder.loops(from: middle, LoopWish(.cycling, meters: 12_000, ground: .soft)).first)
        XCTAssertGreaterThan(firm.firm, soft.firm)

        // One-way streets are ridden one way, and walked both ways.
        let oneWay = Self.town(access: [.foot, .ride]), region = RegionBuilder.build(oneWay) { _ in 0 }.region
        let rider = LoopFinder(region, sport: .cycling)
        for l in rider.loops(from: Self.point(41, 41), LoopWish(.cycling, meters: 10_000)) {
            for s in l.steps { XCTAssertTrue(WayAccess(rawValue: region.access[Int(s >> 1)]).contains(s & 1 == 0 ? .ride : .rideBack)) }
        }
        XCTAssertFalse(LoopFinder(region, sport: .running).loops(from: middle, LoopWish(.running, meters: 5_000)).isEmpty)
        let closed = RegionBuilder.build(Self.town(access: [.foot])) { _ in 0 }.region
        XCTAssertTrue(LoopFinder(closed, sport: .cycling).loops(from: middle, LoopWish(.cycling, meters: 10_000)).isEmpty)
    }

    func testNothingIsFoundWhereThereIsNoRegionAndTheTimeLimitHolds() {
        let finder = LoopFinder(Self.flat, sport: .running)
        XCTAssertTrue(finder.loops(from: WayPoint(52, 13), LoopWish(.running, meters: 5_000)).isEmpty)
        XCTAssertTrue(finder.loops(from: middle, LoopWish(.running, meters: 5_000), until: Date.distantPast).isEmpty)
    }

    func testAWayOutAndBackIsNotSoldAsALoop() {
        // A single road of ten kilometres with a small square at its end.
        func p(_ north: Double, _ east: Double) -> WayPoint { WayPoint(50 + north / 111_195, 8 + east / 71_474) }
        var ways: [RawWay] = []
        for i in 0..<20 {
            let from = p(Double(i) * 500, 0), to = p(Double(i + 1) * 500, 0)
            ways.append(RawWay(a: UInt64(i), b: UInt64(i + 1), kind: .residential, surface: i % 2 == 0 ? .paved : .stones, line: [from, to]))
        }
        ways.append(RawWay(a: 20, b: 21, kind: .path, line: [p(10_000, 0), p(10_300, 0)]))
        ways.append(RawWay(a: 21, b: 22, kind: .track, line: [p(10_300, 0), p(10_300, 300)]))
        ways.append(RawWay(a: 22, b: 20, kind: .path, line: [p(10_300, 300), p(10_000, 0)]))
        let finder = LoopFinder(RegionBuilder.build(ways) { _ in 0 }.region, sport: .running)
        XCTAssertNotNil(finder.nearest(p(5_000, 0)))
        XCTAssertTrue(finder.loops(from: p(5_000, 0), LoopWish(.running, meters: 10_000)).isEmpty)
    }

    func testStretches() {
        let level = (0...50).map { (at: Double($0) * 100, height: 100.0) }
        XCTAssertEqual(LoopFinder.features(level).flat, 5_000)
        XCTAssertEqual(LoopFinder.features(level).hill, 0)
        // Six percent for 400 metres, then level.
        let hill = (0...20).map { (at: Double($0) * 100, height: 100 + min(400, Double($0) * 100) * 0.06) }
        XCTAssertEqual(LoopFinder.features(hill).hill, 600, accuracy: 1, "the level bit after it until the mean falls under four percent")
        XCTAssertEqual(LoopFinder.features(hill).flat, 1_600, accuracy: 100)
    }

    // MARK: The session of the day

    private func session(_ family: PlannedDay.Family, _ steps: [StudioStep], effort: StudioEffort = .easy, reasons: [StudioReason] = []) -> StudioSession {
        StudioSession(family: family, effort: effort, title: "x", weekday: .monday, minutes: 60, content: .endurance(.init(steps: steps)), reasons: reasons)
    }
    private func step(_ role: StudioStep.Role, _ minutes: Double, _ effort: StudioEffort, cue: String? = nil) -> StudioStep {
        StudioStep(role: role, length: .seconds(Int(minutes * 60)), target: .effort(effort), cue: cue)
    }
    private func group(_ n: Int, _ children: [StudioStep]) -> StudioStep { StudioStep(role: .work, length: .seconds(0), children: children, repeats: n) }

    func testTheSessionOfTheDayBecomesAWish() throws {
        let easy = 2.8   // metres a second, about six minutes a kilometre
        let calm = try XCTUnwrap(SessionRoute.wish(for: session(.running, [step(.steady, 45, .easy)]), easyMetersPerSecond: easy))
        XCTAssertEqual(calm.meters, 45 * 60 * easy, accuracy: 1)
        XCTAssertEqual(calm.ground, .soft)
        XCTAssertEqual(try XCTUnwrap(calm.climb), calm.meters * 0.006, accuracy: 0.1)

        let long = session(.running, [step(.steady, 110, .easy)], reasons: [.keyLongSession])
        XCTAssertEqual(SessionRoute.kind(of: long), .long)
        XCTAssertEqual(SessionRoute.wish(for: long, easyMetersPerSecond: easy)?.ground, .any)

        let fast = session(.running, [step(.warmup, 15, .easy), group(5, [step(.work, 3, .hard), step(.recover, 2, .easy)]), step(.cooldown, 10, .easy)], effort: .hard)
        XCTAssertEqual(SessionRoute.kind(of: fast), .intervals)
        let intervals = try XCTUnwrap(SessionRoute.wish(for: fast, easyMetersPerSecond: easy))
        XCTAssertEqual(intervals.meters, (15 + 10 + 10) * 60 * easy + 15 * 60 * easy * 1.32, accuracy: 1)
        XCTAssertEqual(intervals.feature, .flat(800))
        XCTAssertEqual(intervals.ground, .firm)

        // Ten times a minute up: the hill has to be long enough for one, and the repeats make the loop no longer.
        let up = session(.running, [step(.warmup, 15, .easy), group(10, [step(.work, 1, .hard, cue: StudioCue.uphill), step(.recover, 2, .easy)]), step(.cooldown, 10, .easy)], effort: .hard)
        let hills = try XCTUnwrap(SessionRoute.wish(for: up, easyMetersPerSecond: easy))
        XCTAssertEqual(SessionRoute.kind(of: up), .hills)
        XCTAssertEqual(hills.meters, 25 * 60 * easy, accuracy: 1)
        guard case .hill(let need) = hills.feature else { return XCTFail("\(hills.feature)") }
        XCTAssertEqual(need, 60 * easy * 1.32 / 2, accuracy: 1)

        let even = session(.cycling, [step(.warmup, 15, .easy), group(3, [step(.work, 12, .threshold), step(.recover, 5, .easy)]), step(.cooldown, 10, .easy)], effort: .threshold)
        XCTAssertEqual(SessionRoute.kind(of: even), .steady)
        XCTAssertEqual(SessionRoute.wish(for: even, easyMetersPerSecond: 7)?.sport, .cycling)

        XCTAssertNil(SessionRoute.wish(for: session(.swimming, [step(.steady, 45, .easy)]), easyMetersPerSecond: easy))
        XCTAssertNil(SessionRoute.wish(for: StudioRuns.onTreadmill(session(.running, [step(.steady, 45, .easy)])), easyMetersPerSecond: easy))
        XCTAssertNil(SessionRoute.wish(for: session(.running, [step(.work, 45, .hard)], reasons: [.raceDay]), easyMetersPerSecond: easy))
    }
}
