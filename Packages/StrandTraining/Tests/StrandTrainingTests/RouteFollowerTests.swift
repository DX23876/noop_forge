import XCTest
@testable import StrandTraining

/// Made-up runs with positions that wander the way a phone's do: a slow drift, noise on every fix and now and then a jump.
final class RouteFollowerTests: XCTestCase {

    struct Rng: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 { s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return s ^ (s >> 31) }
        mutating func normal() -> Double {
            let u = Double.random(in: 1e-9..<1, using: &self), v = Double.random(in: 0..<1, using: &self)
            return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
        }
    }

    static let home = RouteFix(lat: 48.1, lon: 11.5)
    static func at(_ x: Double, _ y: Double) -> RouteFix {
        RouteFix(lat: home.lat + y / 111_195, lon: home.lon + x / (111_195 * cos(home.lat * .pi / 180)))
    }

    /// Corner points in metres become a line with a point about every 20 m.
    static func line(_ corners: [(Double, Double)]) -> [RouteFix] {
        var out: [RouteFix] = []
        for (a, b) in zip(corners, corners.dropFirst()) {
            let d = hypot(b.0 - a.0, b.1 - a.1), n = max(1, Int(d / 20))
            for i in 0..<n { let t = Double(i) / Double(n); out.append(at(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)) }
        }
        out.append(at(corners.last!.0, corners.last!.1))
        return out
    }

    /// Somebody running along corners at 3 m/s, a position a second. `noise` metres on every fix, `drift` metres of slow
    /// wandering.
    static func run(_ corners: [(Double, Double)], noise: Double = 4, drift: Double = 8, seed: UInt64, from ts: Double = 1_000_000, jumps: Bool = false) -> [TimedFix] {
        var g = Rng(s: seed), dx = 0.0, dy = 0.0, out: [TimedFix] = [], t = ts
        for (a, b) in zip(corners, corners.dropFirst()) {
            let d = hypot(b.0 - a.0, b.1 - a.1), n = max(1, Int(d / 3))
            for i in 0..<n {
                dx = 0.97 * dx + g.normal() * drift * 0.24; dy = 0.97 * dy + g.normal() * drift * 0.24
                let k = Double(i) / Double(n)
                var x = a.0 + (b.0 - a.0) * k + dx + g.normal() * noise, y = a.1 + (b.1 - a.1) * k + dy + g.normal() * noise
                if jumps, Int.random(in: 0..<60, using: &g) == 0 { x += 120; y -= 90 }
                let f = at(x, y)
                out.append(TimedFix(lat: f.lat, lon: f.lon, ts: t, accuracyM: noise + drift / 2))
                t += 1
            }
        }
        return out
    }

    @discardableResult
    func follow(_ f: inout RouteFollower, _ fixes: [TimedFix]) -> [RouteFollower.Event] { fixes.compactMap { f.step($0) } }

    let square: [(Double, Double)] = [(0, 0), (600, 0), (600, 500), (0, 500), (0, 0)]

    func testTheArrowPointsBackToTheRoute() throws {
        // East along the route, then off to the north: the route lies behind; turning west, it lies to the left.
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line([(0, 0), (1_500, 0)]))))
        follow(&f, Self.run([(0, 0), (600, 0)], noise: 0, drift: 0, seed: 1))
        XCTAssertNil(f.reading.turn, "nothing to point at while on the route")
        follow(&f, Self.run([(600, 0), (600, 150)], noise: 0, drift: 0, seed: 1, from: 1_000_200))
        XCTAssertEqual(f.state, .off)
        XCTAssertEqual(abs(try XCTUnwrap(f.reading.turn)), 180, accuracy: 12)
        follow(&f, Self.run([(600, 150), (500, 150)], noise: 0, drift: 0, seed: 1, from: 1_000_300))
        XCTAssertEqual(try XCTUnwrap(f.reading.turn), -90, accuracy: 12)
    }

    func testANoisyRunAlongARouteNeverAlarms() throws {
        for seed in 1...40 {
            var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
            let e = follow(&f, Self.run(square, noise: 5, drift: 10, seed: UInt64(seed), jumps: seed % 2 == 0))
            XCTAssertEqual(e, [.started, .finished], "seed \(seed)")
        }
    }

    func testTheStartOfALoopIsNotItsFinish() throws {
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        follow(&f, Array(Self.run(square, seed: 3).prefix(60)))
        XCTAssertEqual(f.state, .on)
        XCTAssertGreaterThan(f.reading.leftM, 1_900)
        XCTAssertEqual(f.reading.skippedM, 0)
    }

    func testDistanceLeftFollowsTheRunner() throws {
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        let all = Self.run(square, seed: 9)
        for (i, x) in all.enumerated() {
            _ = f.step(x)
            if i > 20, i < all.count - 20 { XCTAssertEqual(f.reading.leftM, 2_200 - 3 * Double(i), accuracy: 70, "second \(i)") }
        }
    }

    func testAWrongTurnIsToldOnceAfterAWhileAndSoIsTheWayBack() throws {
        // Straight on for 300 m at the first corner, and back again.
        let wrong: [(Double, Double)] = [(0, 0), (600, 0), (900, 0), (600, 0), (600, 500), (0, 500), (0, 0)]
        for seed in 1...20 {
            var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
            var left: Double?, back: Double?, events: [RouteFollower.Event] = []
            for x in Self.run(wrong, seed: UInt64(seed)) {
                guard let e = f.step(x) else { continue }
                events.append(e)
                if case .leftRoute(let m) = e { left = x.ts - 1_000_000; XCTAssertGreaterThan(m, 30) }
                if e == .backOnRoute { back = x.ts - 1_000_000 }
            }
            XCTAssertEqual(events.count, 4, "seed \(seed): \(events)")
            XCTAssertEqual(events.first, .started); XCTAssertEqual(events.last, .finished)
            // The corner is passed at second 200; 35 m further it counts, and it has to stay so for a while.
            XCTAssertTrue((208...250).contains(try XCTUnwrap(left)), "seed \(seed): \(left ?? 0)")
            XCTAssertTrue((385...425).contains(try XCTUnwrap(back)), "seed \(seed): \(back ?? 0)")
        }
    }

    func testRunningALoopBackwardsIsTheWrongWay() throws {
        for seed in 1...20 {
            var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
            // 300 m the right way, 200 m back, then on again.
            let e = follow(&f, Self.run([(0, 0), (300, 0), (100, 0), (600, 0), (600, 500), (0, 500), (0, 0)], seed: UInt64(seed)))
            XCTAssertEqual(e, [.started, .wrongWay, .rightWay, .finished], "seed \(seed)")
        }
    }

    func testAFigureOfEightIsFollowedThroughItsCrossing() throws {
        let eight: [(Double, Double)] = [(0, 0), (400, 400), (800, 400), (800, 0), (400, 0), (0, 400), (-300, 400), (-300, 0), (0, 0)]
        for seed in 1...20 {
            var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(eight))))
            var last = 0.0
            for x in Self.run(eight, seed: UInt64(seed)) {
                let e = f.step(x)
                XCTAssertTrue(e == nil || e == .started || e == .finished, "seed \(seed) \(String(describing: e))")
                if let d = f.done { XCTAssertGreaterThan(d, last - 60, "seed \(seed)"); XCTAssertLessThan(d, last + 60 + (last == 0 ? 60 : 0), "seed \(seed)"); last = d }
            }
            XCTAssertEqual(f.state, .finished)
        }
    }

    func testOutAndBackOnTheSameStreet() throws {
        let way: [(Double, Double)] = [(0, 0), (1_000, 0), (0, 0)]
        for seed in 1...20 {
            var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(way))))
            XCTAssertEqual(follow(&f, Self.run(way, seed: UInt64(seed))), [.started, .finished], "seed \(seed)")
        }
        // Turned round 300 m early: the way back, not the wrong way, and the rest was left out.
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(way))))
        XCTAssertEqual(follow(&f, Self.run([(0, 0), (700, 0), (0, 0)], seed: 5)), [.started, .finished])
        XCTAssertEqual(f.reading.skippedM, 600, accuracy: 120)
    }

    func testFourLapsOfOneLoop() throws {
        let lap: [(Double, Double)] = [(0, 0), (300, 0), (300, 200), (0, 200)]
        var four: [(Double, Double)] = []
        for _ in 0..<4 { four += lap }
        four.append((0, 0))
        for seed in 1...10 {
            var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(four))))
            let all = Self.run(four, seed: UInt64(seed))
            XCTAssertEqual(follow(&f, Array(all.prefix(all.count / 2))), [.started], "seed \(seed)")
            XCTAssertEqual(f.reading.leftM, 2_000, accuracy: 60)
            XCTAssertEqual(follow(&f, Array(all.dropFirst(all.count / 2))), [.finished], "seed \(seed)")
        }
    }

    func testAShortCutIsCountedAsLeftOut() throws {
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        // Across the middle from the bottom to the top side.
        let e = follow(&f, Self.run([(0, 0), (300, 0), (300, 500), (0, 500), (0, 0)], seed: 8))
        XCTAssertEqual(e.count, 4); XCTAssertEqual(e.last, .finished)
        XCTAssertEqual(f.reading.skippedM, 600, accuracy: 120)
    }

    func testWithoutASignalNothingIsClaimed() throws {
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        let all = Self.run(square, seed: 4)
        follow(&f, Array(all.prefix(100)))
        XCTAssertNil(f.tick(now: all[99].ts + 10))
        XCTAssertEqual(f.tick(now: all[99].ts + 26), .signalLost)
        XCTAssertNil(f.tick(now: all[99].ts + 40))
        XCTAssertEqual(f.state, .noSignal)
        // A tunnel of 80 seconds; the runner comes out 240 m further on the way.
        XCTAssertEqual(follow(&f, Array(all.dropFirst(180))), [.signalBack, .finished])
        // Positions the phone itself calls bad move nothing.
        var g = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        follow(&g, Array(all.prefix(50)))
        let before = g.reading
        let far = Self.at(300, 300)
        XCTAssertNil(g.step(TimedFix(lat: far.lat, lon: far.lon, ts: all[49].ts + 1, accuracyM: 80)))
        XCTAssertEqual(g.reading, before)
    }

    func testJoiningOnTheRoadAndTheWayToTheStart() throws {
        var f = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        follow(&f, Array(Self.run([(-400, -300), (-50, -40)], seed: 2).suffix(20)))
        XCTAssertEqual(f.state, .toStart)
        XCTAssertGreaterThan(f.reading.offM ?? 0, 40)
        XCTAssertNotNil(f.reading.backTo)
        var g = RouteFollower(try XCTUnwrap(RouteToFollow(Self.line(square))))
        XCTAssertEqual(follow(&g, Self.run([(800, 300), (600, 300), (600, 500), (0, 500), (0, 0)], seed: 2)), [.started, .finished])
        XCTAssertEqual(g.reading.skippedM, 900, accuracy: 40)
    }

    func testLinesThatAreNoRoute() {
        XCTAssertNil(RouteToFollow([]))
        XCTAssertNil(RouteToFollow([Self.at(0, 0), Self.at(50, 0)]))
        XCTAssertNil(RouteToFollow([RouteFix(lat: .nan, lon: 0), Self.at(0, 0)]))
        XCTAssertEqual(RouteToFollow(Self.line(square))?.isLoop, true)
        XCTAssertEqual(RouteToFollow(Self.line([(0, 0), (500, 0)]))?.isLoop, false)
    }
}
