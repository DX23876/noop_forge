import XCTest
@testable import StrandTraining

final class TrackLapsTests: XCTestCase {
    typealias R = RouteFollowerTests

    /// A place on a standard track, metres along a lap of lane 1 length 400 with the start on the straight.
    static func oval(_ s: Double, lane: Double) -> (Double, Double) {
        let straight = 84.39, r = 36.5 + 0.3 + 1.22 * (lane - 1), bend = .pi * r, lap = 2 * straight + 2 * bend
        var d = s.truncatingRemainder(dividingBy: lap)
        if d < straight { return (d, 0) }
        d -= straight
        if d < bend { let a = d / r; return (straight + r * sin(a), r - r * cos(a)) }
        d -= bend
        if d < straight { return (straight - d, 2 * r) }
        d -= straight
        let a = d / r
        return (-r * sin(a), r + r * cos(a))
    }

    /// Laps at `speed`, a position a second, after some seconds of standing at the start.
    static func laps(_ n: Double, speed: Double, lane: Int = 1, noise: Double = 2, drift: Double = 3, seed: UInt64, standing: Int = 10, after: Int = 12) -> [TimedFix] {
        var g = R.Rng(s: seed), dx = 0.0, dy = 0.0, out: [TimedFix] = []
        let total = n * TrackLane(lane: lane).meters
        for t in 0..<(standing + Int(total / speed) + after) {
            dx = 0.97 * dx + g.normal() * drift * 0.24; dy = 0.97 * dy + g.normal() * drift * 0.24
            let p = oval(max(0, Double(t - standing)) * speed, lane: Double(lane))
            let f = R.at(p.0 + 20 + dx + g.normal() * noise, p.1 + dy + g.normal() * noise)
            out.append(TimedFix(lat: f.lat, lon: f.lon, ts: 5_000 + Double(t), accuracyM: 5))
        }
        return out
    }

    func testTheLengthOfALane() {
        // The published lengths of the lanes of a standard track.
        for (lane, m) in [(1, 400.0), (2, 407.04), (3, 414.70), (4, 422.37), (5, 430.03), (6, 437.70), (7, 445.37), (8, 453.03)] {
            XCTAssertEqual(TrackLane(lane: lane).meters, m, accuracy: 0.02)
        }
        XCTAssertEqual(TrackLane(lane: 99).lane, 8)
        XCTAssertEqual(TrackLane(lane: 1, lapM: 200).meters, 200)
    }

    func testLapsAreCountedAndTimed() {
        for lane in [1, 4, 8] {
            for seed in 1...12 {
                var t = TrackLaps(TrackLane(lane: lane))
                t.begin(at: 5_010)
                let e = Self.laps(5, speed: 3.6, lane: lane, seed: UInt64(seed)).compactMap { t.step($0) }
                XCTAssertEqual(e.count, 5, "lane \(lane) seed \(seed)")
                XCTAssertEqual(t.state, .counting)
                let true_ = TrackLane(lane: lane).meters / 3.6
                for l in t.laps { XCTAssertEqual(l.seconds, true_, accuracy: 6, "lane \(lane) seed \(seed)"); XCTAssertEqual(l.how, .loop) }
                XCTAssertEqual(t.lastPace(5)!, 1_000 / 3.6, accuracy: 4)
                XCTAssertEqual(t.meters, 5 * TrackLane(lane: lane).meters + 12 * 3.6, accuracy: 45)
            }
        }
    }

    func testDifferentSpeedsAreToldApart() {
        for speed in [2.4, 3.2, 4.5, 5.6] {
            var t = TrackLaps(TrackLane())
            t.begin(at: 5_010)
            for f in Self.laps(4, speed: speed, seed: 7) { _ = t.step(f) }
            XCTAssertEqual(t.lastPace(4)!, 1_000 / speed, accuracy: 1_000 / speed * 0.02)
        }
    }

    func testAMissedClosingBecomesTwoLaps() {
        var t = TrackLaps(TrackLane())
        t.begin(at: 5_010)
        // The signal is gone for most of the time around the first closing.
        for f in Self.laps(3, speed: 4, seed: 3) where !(5_060...5_130).contains(f.ts) { _ = t.step(f) }
        XCTAssertEqual(t.laps.map(\.how), [.halved, .halved, .loop])
        XCTAssertEqual(t.laps.map(\.number), [1, 2, 3])
        for l in t.laps { XCTAssertEqual(l.seconds, 100, accuracy: 6) }
    }

    func testAShortGapOnTheLineKeepsTheLap() {
        var t = TrackLaps(TrackLane())
        t.begin(at: 5_010)
        for f in Self.laps(3, speed: 4, seed: 3) where !(5_100...5_120).contains(f.ts) { _ = t.step(f) }
        XCTAssertEqual(t.laps.map(\.how), [.loop, .loop, .loop])
        for l in t.laps { XCTAssertEqual(l.seconds, 100, accuracy: 8) }
    }

    func testStoppingOnTheLineCountsTheLastLap() {
        for seed in 1...8 {
            var t = TrackLaps(TrackLane())
            t.begin(at: 5_010)
            let fixes = Self.laps(3, speed: 4, seed: UInt64(seed), after: 0)
            for f in fixes { _ = t.step(f) }
            _ = t.finish(at: 5_310)
            XCTAssertEqual(t.laps.count, 3, "seed \(seed)")
            // Half a lap on, nothing is added.
            var half = TrackLaps(TrackLane())
            half.begin(at: 5_010)
            for f in Self.laps(2.5, speed: 4, seed: UInt64(seed), after: 0) { _ = half.step(f) }
            XCTAssertNil(half.finish(at: 5_260)); XCTAssertEqual(half.laps.count, 2)
        }
    }

    func testWithoutALoopOnlyTapsCount() {
        var t = TrackLaps(TrackLane(lane: 2))
        let road = R.run([(0, 0), (3_000, 0)], seed: 6, from: 5_000)
        let e = road.compactMap { t.step($0) }
        XCTAssertEqual(e, [.noLoop])
        XCTAssertEqual(t.state, .tapOnly)
        XCTAssertEqual(t.meters, 0)
        // The run began at its first position.
        XCTAssertNotNil(t.tap(at: 5_100)); XCTAssertNotNil(t.tap(at: 5_202))
        XCTAssertEqual(t.laps.map(\.seconds), [100, 102])
        XCTAssertEqual(t.laps.map(\.how), [.tap, .tap])
        XCTAssertEqual(t.meters, 2 * 407.04, accuracy: 0.1)
        t.undo()
        XCTAssertEqual(t.laps.count, 1)
        XCTAssertNotNil(t.tap(at: 5_204))
        XCTAssertEqual(t.laps[1].seconds, 104)
    }

    func testATapAndAClosingLoopAreOneLap() {
        for offset in [-5.0, 4.0] {
            var t = TrackLaps(TrackLane())
            t.begin(at: 5_010)
            for f in Self.laps(3, speed: 4, seed: 11) {
                _ = t.step(f)
                if f.ts == 5_110 + offset { XCTAssertNotNil(t.tap(at: f.ts + 0.5)) }
            }
            XCTAssertEqual(t.laps.count, 3, "offset \(offset)")
            XCTAssertEqual(t.laps[0].how, .tap)
            XCTAssertEqual(t.laps[0].seconds, 100.5 + offset, accuracy: 0.01)
        }
    }

    func testAnotherLaneCountsAnewWithItsOwnLength() {
        var t = TrackLaps(TrackLane(lane: 1))
        t.begin(at: 0)
        XCTAssertNotNil(t.tap(at: 100))
        t.change(to: TrackLane(lane: 1), at: 120)
        XCTAssertNotNil(t.tap(at: 200), "the same lane is no change")
        t.change(to: TrackLane(lane: 4), at: 250)
        t.undo()
        XCTAssertEqual(t.laps.count, 2, "a lap of the lane before is not taken back into this one")
        XCTAssertNotNil(t.tap(at: 370))
        XCTAssertEqual(t.laps.map(\.seconds), [100, 100, 120])
        XCTAssertEqual(t.laps.map(\.number), [1, 2, 3])
        XCTAssertEqual(t.laps[2].meters, 422.37, accuracy: 0.02)
        // Before the start nothing begins by choosing a lane.
        var early = TrackLaps(TrackLane())
        early.change(to: TrackLane(lane: 2), at: 5)
        XCTAssertEqual(early.state, .waiting)
        XCTAssertNil(early.tap(at: 10))
    }

    func testTapsBeforeAnyPosition() {
        var t = TrackLaps(TrackLane())
        XCTAssertNil(t.tap(at: 10)); XCTAssertEqual(t.state, .counting)
        XCTAssertNil(t.tap(at: 12), "nobody runs 400 m in two seconds")
        XCTAssertNotNil(t.tap(at: 110))
        XCTAssertEqual(t.lastPace()!, 250, accuracy: 0.01)
    }
}
