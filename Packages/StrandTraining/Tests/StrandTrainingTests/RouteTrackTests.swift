import XCTest
@testable import StrandTraining

/// A seeded generator, so a failing track fails again.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state &* 0x2545_F491_4F6C_DD1D
    }
    mutating func normal(_ sigma: Double) -> Double {
        let u = Double.random(in: 1e-9...1, using: &self), v = Double.random(in: 0...1, using: &self)
        return sigma * (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

/// A made-up session whose true way and times are known.
struct MadeUpWay {
    static let t0 = 1_780_000_000.0
    /// Metres east and north of the start, second by second.
    var points: [(x: Double, y: Double, t: Double)] = []
    var lat = 48.0, lon = 11.0

    /// A winding way: `speeds` are (metres, metres per second) one after the other.
    init(_ speeds: [(meters: Double, mps: Double)], turn: Double = 0, x: Double = 0, y: Double = 0, start: Double = t0) {
        var (px, py, t, along) = (x, y, start, 0.0)
        points = [(px, py, t)]
        for part in speeds {
            var left = part.meters
            while left > 0.001 {
                let step = min(left, part.mps)
                // Bends of 300 to 700 m, as a river path has them.
                let heading = turn + 0.8 * sin(along / 310) + 0.5 * sin(along / 97)
                px += step * sin(heading); py += step * cos(heading)
                along += step; left -= step; t += step / part.mps
                points.append((px, py, t))
            }
        }
    }

    func fix(_ x: Double, _ y: Double) -> RouteFix {
        RouteFix(lat: lat + y / 111_195, lon: lon + x / (111_195 * cos(lat * .pi / 180)))
    }

    func fixes(noise: Double = 0, seed: UInt64 = 1, every: Int = 1) -> [TimedFix] {
        var r = SeededRandom(seed), (ex, ey) = (0.0, 0.0)
        return points.enumerated().compactMap { i, p in
            // The error of a phone wanders: most of it stays from one second to the next.
            ex = 0.9 * ex + r.normal(noise * 0.436); ey = 0.9 * ey + r.normal(noise * 0.436)
            guard i % every == 0 || i == points.count - 1 else { return nil }
            let f = fix(p.x + ex, p.y + ey)
            return TimedFix(lat: f.lat, lon: f.lon, ts: p.t, accuracyM: noise * 2)
        }
    }
    var line: [RouteFix] { points.map { fix($0.x, $0.y) } }
}

final class RouteTrackTests: XCTestCase {
    private func best(_ fixes: [TimedFix], _ d: Double, _ family: PlannedDay.Family = .running) -> Double? {
        RouteTrack(fixes, family: family).flatMap { BestTimes.mark($0, distanceM: d, family: family) }?.seconds
    }

    /// 12 km, the fast kilometre from 5 to 6 km.
    private let speeds: [(meters: Double, mps: Double)] = [(5_000, 3), (1_000, 4), (6_000, 2.8)]
    private var trueKm: Double { 1_000 / 4.0 }
    /// The best 5 km hold the fast kilometre and four at 3 m/s.
    private var true5: Double { 250 + 4_000 / 3.0 }

    /// Never faster than the truth by more than half a percent and four times the error of the position, which the two
    /// ends of any stretch keep; never much slower.
    private func check(_ fixes: [TimedFix], _ what: String, slack: Double = 0.025, noise: Double = 0, line: UInt = #line) {
        for (d, truth) in [(1_000.0, trueKm), (5_000, true5)] {
            guard let s = best(fixes, d) else { XCTFail("\(what): no time over \(d)", line: line); continue }
            XCTAssertGreaterThan(s, truth * (0.995 - 4 * noise / d), "\(what): too fast over \(d)", line: line)
            XCTAssertLessThan(s, truth * (1 + slack + 4 * noise / d), "\(what): too slow over \(d)", line: line)
        }
    }

    func testTheFastestStretchIsFoundInsideASession() {
        check(MadeUpWay(speeds).fixes(), "clean")
        XCTAssertNil(best(MadeUpWay(speeds).fixes(), 21_097.5))
        // Where it began.
        let track = RouteTrack(MadeUpWay(speeds).fixes(), family: .running)!
        XCTAssertEqual(BestTimes.mark(track, distanceM: 1_000, family: .running)!.startTs, MadeUpWay.t0 + 5_000 / 3, accuracy: 25)
    }

    func testNoiseOfEverySizeMakesNobodyFaster() {
        for seed in 1...6 as ClosedRange<UInt64> {
            for noise in [2.0, 4, 6] {
                check(MadeUpWay(speeds).fixes(noise: noise, seed: seed), "noise \(noise) seed \(seed)", noise: noise)
            }
            // A phone that does not say how good its positions are.
            check(MadeUpWay(speeds).fixes(noise: 2.5, seed: seed).map { var f = $0; f.accuracyM = nil; return f }, "unstated, seed \(seed)", noise: 2.5)
        }
        // A watch that writes every five seconds.
        for seed in 1...4 as ClosedRange<UInt64> { check(MadeUpWay(speeds).fixes(noise: 4, seed: seed, every: 5), "every 5 s, seed \(seed)", noise: 4) }
    }

    func testJumpsMakeNobodyFaster() {
        for seed in 1...6 as ClosedRange<UInt64> {
            var r = SeededRandom(seed)
            // Single fixes far off, some of them two in a row.
            for size in [30.0, 80, 400, 5_000] {
                var f = MadeUpWay(speeds).fixes(noise: 3, seed: seed)
                for _ in 0..<40 {
                    let i = Int.random(in: 10..<(f.count - 10), using: &r)
                    for k in 0...Int.random(in: 0...1, using: &r) { f[i + k].lat += size / 111_195; f[i + k].lon += size / 111_195 }
                }
                check(f, "jumps of \(size) m, seed \(seed)", slack: 0.05, noise: 3)
            }
            // The whole position sits beside the way for a minute, then comes back.
            var f = MadeUpWay(speeds).fixes(noise: 3, seed: seed)
            for start in stride(from: 300, to: f.count - 100, by: 700) { for k in 0..<60 { f[start + k].lat += 250 / 111_195.0 } }
            check(f, "offset for a minute, seed \(seed)", slack: 0.12, noise: 3)
            // The same with a fix every ten seconds, where the jump is no faster than a sprint.
            var s = MadeUpWay(speeds).fixes(noise: 3, seed: seed, every: 10)
            for i in stride(from: 20, to: s.count - 5, by: 23) { s[i].lon += 90 / (111_195 * 0.67) }
            check(s, "sparse jumps, seed \(seed)", slack: 0.05, noise: 3)
        }
    }

    func testPausesAndGapsCostTheirTime() throws {
        let way = MadeUpWay([(3_000, 3), (3_000, 3)])
        let clean = try XCTUnwrap(best(way.fixes(), 5_000))
        XCTAssertEqual(clean, 5_000 / 3.0, accuracy: 25)
        // Paused for ten minutes in the middle, with and without the phone saying so.
        for marked in [true, false] {
            var f = way.fixes()
            for i in f.indices where f[i].ts > MadeUpWay.t0 + 1_000 { f[i].ts += 600; if marked { f[i].segment = 1 } }
            XCTAssertEqual(try XCTUnwrap(best(f, 5_000)), clean + 600, accuracy: 25)
            XCTAssertEqual(try XCTUnwrap(best(f, 1_000)), 1_000 / 3.0, accuracy: 8, "a kilometre beside the pause is not touched")
        }
        // Two kilometres by train while paused are not run.
        var f = way.fixes()
        for i in f.indices where f[i].ts > MadeUpWay.t0 + 1_000 { f[i].ts += 300; f[i].lat += 2_000 / 111_195.0; f[i].segment = 1 }
        XCTAssertGreaterThan(try XCTUnwrap(best(f, 5_000)), clean + 270)
        // The signal is gone for two minutes and comes back 1.5 km further on.
        f = way.fixes().filter { $0.ts < MadeUpWay.t0 + 900 || $0.ts > MadeUpWay.t0 + 1_020 }
        for i in f.indices where f[i].ts > MadeUpWay.t0 + 1_000 { f[i].lat += 1_140 / 111_195.0 }
        XCTAssertGreaterThan(try XCTUnwrap(best(f, 5_000)), clean)
    }

    func testDriftingWhileStandingIsNoWay() throws {
        for seed in 1...6 as ClosedRange<UInt64> {
            for spread in [4.0, 8, 15] {
                // Ten minutes at a red light: the position walks around the place.
                var r = SeededRandom(seed), (x, y) = (0.0, 0.0)
                let still = MadeUpWay([(1, 1)])
                let f = (0..<600).map { i -> TimedFix in
                    x += r.normal(spread / 6) - x * 0.02; y += r.normal(spread / 6) - y * 0.02
                    let p = still.fix(x, y)
                    return TimedFix(lat: p.lat, lon: p.lon, ts: MadeUpWay.t0 + Double(i))
                }
                XCTAssertLessThan(RouteTrack(f, family: .running)?.meters ?? 0, 600, "slower than a stroll, spread \(spread)")
                XCTAssertNil(best(f, 1_000))
            }
            // Standing in the middle of a run: the kilometres around it do not gain.
            var r = SeededRandom(seed + 50)
            let first = MadeUpWay([(2_500, 3)]), end = first.points.last!
            let after = MadeUpWay([(2_600, 3)], turn: 0.4, x: end.x, y: end.y, start: end.t + 400)
            var (dx, dy) = (0.0, 0.0)
            let stand = (1..<400).map { i -> TimedFix in
                dx += r.normal(1.2) - dx * 0.03; dy += r.normal(1.2) - dy * 0.03
                let p = first.fix(end.x + dx, end.y + dy)
                return TimedFix(lat: p.lat, lon: p.lon, ts: end.t + Double(i))
            }
            let s = try XCTUnwrap(best(first.fixes(noise: 3, seed: seed) + stand + after.fixes(noise: 3, seed: seed + 9), 5_000))
            XCTAssertGreaterThan(s, 5_000 / 3.0 + 400 * 0.8, "seed \(seed)")
        }
    }

    func testTheDriveHomeIsNoRecord() throws {
        let run = MadeUpWay([(4_000, 3)]), end = run.points.last!
        for mps in [9.0, 13, 25] {
            let car = MadeUpWay([(8_000, mps)], x: end.x, y: end.y, start: end.t + 1)
            let s = try XCTUnwrap(best(run.fixes(noise: 2) + car.fixes(noise: 2), 1_000))
            XCTAssertGreaterThan(s, 1_000 / 3.0 * 0.97, "\(mps) m/s")
            XCTAssertNil(best(car.fixes(), 1_000), "a car alone at \(mps) m/s")
        }
        // On the bike the same speed is a ride.
        XCTAssertEqual(try XCTUnwrap(best(MadeUpWay([(8_000, 9)]).fixes(), 5_000, .cycling)), 5_000 / 9.0, accuracy: 10)
        XCTAssertNil(best(MadeUpWay([(30_000, 25)]).fixes(), 20_000, .cycling), "90 km/h for 20 km is a car")
    }

    func testAMeasuredRaceThatReadsShortKeepsItsDistance() throws {
        let nearly = try XCTUnwrap(best(MadeUpWay([(9_920, 4)]).fixes(), 10_000))
        XCTAssertEqual(nearly, 2_500, accuracy: 15, "scaled to the full distance")
        XCTAssertNil(best(MadeUpWay([(9_700, 4)]).fixes(), 10_000))
    }

    func testALineTakesItsTimesFromTheMeasuredSpeed() throws {
        let way = MadeUpWay(speeds), end = way.points.last!.t
        var speed: [Double?] = (0..<Int(end - MadeUpWay.t0)).map { i in i < 1_667 ? 3 : (i < 1_917 ? 4 : 2.8) }
        let t = try XCTUnwrap(RouteTrack(line: way.line, speed: SecondGrid(firstTs: Int(MadeUpWay.t0), values: speed)))
        XCTAssertEqual(try XCTUnwrap(BestTimes.mark(t, distanceM: 1_000, family: .running)).seconds, 250, accuracy: 5)
        // The speed of another session, or one with holes, cannot be laid on it.
        XCTAssertNil(RouteTrack(line: way.line, speed: SecondGrid(firstTs: 0, values: speed.map { $0.map { $0 * 1.2 } })))
        for i in stride(from: 0, to: speed.count, by: 3) { speed[i] = nil }
        XCTAssertNil(RouteTrack(line: way.line, speed: SecondGrid(firstTs: 0, values: speed)))
        // Without times there is a line for the map, and no best time.
        let plain = try XCTUnwrap(RouteTrack(line: way.line))
        XCTAssertFalse(plain.isTimed)
        XCTAssertEqual(BestTimes.marks(plain, family: .running), [])
    }

    func testDamagedPointsAreSurvived() {
        XCTAssertNil(RouteTrack([], family: .running))
        XCTAssertNil(RouteTrack([TimedFix(lat: .nan, lon: 0, ts: 1), TimedFix(lat: 91, lon: 0, ts: 2)], family: .running))
        XCTAssertNil(RouteTrack(line: [RouteFix(lat: 1, lon: 1)]))
        let same = (0..<50).map { TimedFix(lat: 48, lon: 11, ts: Double(100 + $0 / 10)) }
        XCTAssertNil(RouteTrack(same, family: .running))
        check(Array(MadeUpWay(speeds).fixes(noise: 2).shuffled()), "out of order")
    }

    func testPlacesHoldOneTimePerSession() {
        func entry(_ id: String, _ day: String, _ s: Double, _ family: PlannedDay.Family = .running, start: Int = 0) -> BestTimes.Entry {
            .init(id: id, day: day, startTs: start, family: family, marks: [.init(distanceM: 5_000, seconds: s, startTs: 1)])
        }
        let all = [entry("a", "2026-01-01", 1_500.4, start: 1), entry("b", "2026-02-01", 1_400, start: 2),
                   entry("c", "2026-03-01", 1_499.6, start: 3), entry("d", "2026-04-01", 1_600, start: 4), entry("ride", "2026-04-02", 600, .cycling)]
        let board = BestTimes.boards(all, family: .running)
        XCTAssertEqual(board.count, 1)
        XCTAssertEqual(board[0].places.map(\.sessionId), ["b", "a", "c"])
        XCTAssertEqual(board[0].places.map(\.place), [1, 2, 2], "the same second is the same place")
        XCTAssertEqual(board[0].sessions, 4)
        XCTAssertEqual(BestTimes.boards(all, family: .cycling)[0].places.map(\.sessionId), ["ride"])
        XCTAssertEqual(BestTimes.boards(all, family: .swimming), [])
    }

    func testTheStoredFormKeepsEverything() throws {
        let t = try XCTUnwrap(RouteTrack(MadeUpWay(speeds).fixes(noise: 3), family: .running))
        XCTAssertEqual(try JSONDecoder().decode(RouteTrack.self, from: JSONEncoder().encode(t)), t)
        XCTAssertEqual(RouteMatch.decode(RouteMatch.encode(t.fixes))?.count, t.fixes.count)
        for (a, b) in zip(RouteMatch.decode(RouteMatch.encode(t.fixes))!, t.fixes) { XCTAssertLessThan(RouteMatch.distance(a, b), 1) }
    }
}
