import XCTest
@testable import StrandTraining

final class RouteStretchTests: XCTestCase {
    /// The daily way with its own warm-up before and a different way home.
    private func session(_ n: Int, mps: Double, common: Double = 2_000, noise: Double = 3) -> RouteTrack {
        let turn = Double(n) * 0.7
        // To the start of the common way from a different side each time.
        let lead = 600.0
        var points: [(x: Double, y: Double, t: Double)] = []
        for i in 0..<200 {
            let left: Double = lead * (1 - Double(i) / 200)
            points.append((sin(turn) * left, -cos(turn) * left - 1, MadeUpWay.t0 + Double(i)))
        }
        let way = MadeUpWay([(common, mps)], start: MadeUpWay.t0 + 200)
        points += way.points
        let end = way.points.last!
        for i in 1...250 { points.append((end.x + sin(turn + 2) * 3 * Double(i), end.y + cos(turn) * 3 * Double(i), end.t + Double(i))) }
        var out = way
        out.points = points
        return RouteTrack(out.fixes(noise: noise, seed: UInt64(n + 1)), family: .running)!
    }

    private func stretch(_ meters: Double = 2_000) -> RouteStretch {
        RouteStretch(id: "s", name: "River", family: .running, line: MadeUpWay([(meters, 3)]).line)!
    }

    func testEveryPassIsTimed() throws {
        for (n, mps) in [2.5, 3.0, 3.4, 4.1].enumerated() {
            let passes = stretch().passes(in: session(n, mps: mps))
            XCTAssertEqual(passes.count, 1, "\(mps)")
            XCTAssertEqual(try XCTUnwrap(passes.first).seconds, 2_000 / mps, accuracy: 2_000 / mps * 0.03, "\(mps)")
        }
        // The other direction, a part of it, and somewhere else are no passes.
        let s = stretch()
        let back = RouteTrack(MadeUpWay([(2_000, 3)]).fixes().enumerated().map { i, f in
            var g = f; g.ts = MadeUpWay.t0 + 5_000 - Double(i); return g
        }, family: .running)!
        XCTAssertEqual(s.passes(in: back), [])
        XCTAssertEqual(s.passes(in: session(1, mps: 3, common: 1_400)), [])
        XCTAssertEqual(s.passes(in: RouteTrack(MadeUpWay([(4_000, 3)], x: 300).fixes(), family: .running)!), [])
        XCTAssertEqual(s.passes(in: RouteTrack(line: MadeUpWay([(2_000, 3)]).line)!), [], "no times, no pass")
    }

    func testLapsAreSeveralPasses() {
        // Rounds of 1000 m, the stretch is the first 700 m of each.
        func circle(_ from: Double, _ to: Double, _ mps: (Int) -> Double) -> MadeUpWay {
            var w = MadeUpWay([(1, 1)]); w.points = []
            var a = from, t = MadeUpWay.t0
            while a <= to { w.points.append((159.15 * cos(a / 159.15), 159.15 * sin(a / 159.15), t)); let v = mps(Int(a / 1_000)); a += v; t += 1 }
            return w
        }
        let s = RouteStretch(id: "lap", family: .running, line: circle(0, 700) { _ in 5 }.line)!
        let laps = RouteTrack(circle(-300, 3_950) { [3.0, 3.5, 4.0, 3.2][min(3, max(0, $0))] }.fixes(noise: 2), family: .running)!
        let passes = s.passes(in: laps)
        XCTAssertEqual(passes.count, 4)
        for (p, v) in zip(passes, [3.0, 3.5, 4.0, 3.2]) { XCTAssertEqual(p.seconds, 700 / v, accuracy: 700 / v * 0.05) }
    }

    func testAStopInsideAPassCostsItsTime() throws {
        var w = MadeUpWay([(2_400, 3)])
        for i in w.points.indices where i > 300 { w.points[i].t += 200 }
        XCTAssertEqual(try XCTUnwrap(stretch().passes(in: RouteTrack(w.fixes(), family: .running)!).first).seconds, 2_000 / 3 + 200, accuracy: 20)
    }

    func testAWayUsedOftenIsFound() throws {
        let tracks = (0..<7).map { session($0, mps: 3 + Double($0) * 0.1) }
        let found = RouteStretch.find(tracks, family: .running)
        let best = try XCTUnwrap(found.first)
        XCTAssertEqual(best.meters, 2_000, accuracy: 350)
        XCTAssertEqual(tracks.filter { !best.passes(in: $0).isEmpty }.count, 7)
        XCTAssertEqual(found.count, 1, "the ways there and home differ: \(found.map(\.meters))")
        XCTAssertNil(best.name)
        // Three uses are not often; what the wearer named already is not offered twice.
        XCTAssertEqual(RouteStretch.find(Array(tracks.prefix(3)), family: .running), [])
        XCTAssertEqual(RouteStretch.find(tracks, family: .running, known: [stretch()]), [])
        XCTAssertEqual(RouteStretch.find(tracks, family: .running).map(\.id), found.map(\.id))
    }

    func testFindingStaysQuickOverManySessions() {
        let tracks = (0..<150).map { session($0, mps: 3, common: 5_000) }
        let start = Date()
        XCTAssertFalse(RouteStretch.find(tracks, family: .running).isEmpty)
        XCTAssertLessThan(Date().timeIntervalSince(start), 40, "a debug build on a slow machine")
    }

    func testTheHistoryRanksAndCompares() {
        let h = StretchHistory(stretch(), passes: [("a", "2026-01-01", .init(startTs: 10, seconds: 600, fromM: 0, toM: 1)),
                                                   ("b", "2026-02-01", .init(startTs: 30, seconds: 580.4, fromM: 0, toM: 1)),
                                                   ("c", "2026-01-15", .init(startTs: 20, seconds: 610, fromM: 0, toM: 1))])
        XCTAssertEqual(h.rows.map(\.sessionId), ["b", "c", "a"])
        XCTAssertEqual(h.rows.map(\.place), [1, 3, 2])
        XCTAssertEqual(h.secondsToPrevious, -30)
        XCTAssertNil(StretchHistory(stretch(), passes: []).secondsToPrevious)
        XCTAssertNil(RouteStretch(id: "x", family: .running, line: MadeUpWay([(200, 3)]).line), "too short to time")
    }
}
