import XCTest
@testable import StrandTraining

final class WayMapTests: XCTestCase {
    private func way(_ parts: MadeUpWay, noise: Double = 0, seed: UInt64 = 1, day: String = "2026-05-01", family: PlannedDay.Family = .running) -> WayMap.Way {
        WayMap.Way(family: family, day: day, track: RouteTrack(parts.fixes(noise: noise, seed: seed), family: family)!)
    }
    private func meters(_ m: WayMap, _ keep: (WayMap.Line) -> Bool = { _ in true }) -> Double {
        m.lines.filter(keep).reduce(0) { $0 + RouteMatch.length(RouteMatch.decode($1.polyline) ?? []) }
    }

    func testOnePathUsedOftenIsOneLine() {
        for uses in [1, 2, 5, 12] {
            let ways = (0..<uses).map { way(MadeUpWay([(4_000, 3)]), noise: 3, seed: UInt64($0 + 1)) }
            let m = WayMap.build(ways)
            XCTAssertEqual(m.sessions, uses)
            XCTAssertEqual(m.maxUses, uses)
            XCTAssertEqual(meters(m), 4_000, accuracy: 4_000 * 0.2, "drawn once, not \(uses) times")
            let level = WayMap.level(uses)
            XCTAssertGreaterThan(meters(m) { $0.level >= max(0, level - 1) }, 3_300, "\(uses) uses")
        }
        XCTAssertEqual([1, 2, 3, 4, 7, 8, 16].map(WayMap.level), [0, 1, 1, 2, 2, 3, 4])
    }

    func testACommonPartIsCountedAndTheRestIsNot() {
        // Two kilometres together, then apart by turning away.
        let trunk = MadeUpWay([(2_000, 3)]), end = trunk.points.last!
        func branch(_ turn: Double) -> WayMap.Way {
            var w = trunk
            w.points += MadeUpWay([(1_500, 3)], turn: turn, x: end.x, y: end.y, start: end.t + 1).points
            return way(w)
        }
        let m = WayMap.build([branch(0.9), branch(-0.9), branch(-0.9), branch(-0.9)])
        XCTAssertEqual(m.maxUses, 4)
        XCTAssertEqual(meters(m) { $0.uses == 4 }, 2_000, accuracy: 150)
        XCTAssertEqual(meters(m) { $0.uses == 3 }, 1_500, accuracy: 150)
        XCTAssertEqual(meters(m) { $0.uses == 1 }, 1_500, accuracy: 150)
        XCTAssertEqual(m.lines.last?.uses, 4, "drawn last, on top")
        // Out and back in one session is one use.
        var back = trunk
        back.points += trunk.points.reversed().enumerated().map { ($1.x, $1.y, end.t + Double($0) + 1) }
        XCTAssertEqual(WayMap.build([way(back)]).maxUses, 1)
    }

    func testFiltersAndDetail() {
        let ways = [way(MadeUpWay([(3_000, 3)]), day: "2025-05-01"), way(MadeUpWay([(9_000, 8)], turn: 1), day: "2026-05-01", family: .cycling),
                    way(MadeUpWay([(3_000, 3)]), day: "2026-06-01")]
        XCTAssertEqual(WayMap.build(ways, families: [.running]).maxUses, 2)
        XCTAssertEqual(WayMap.build(ways, families: [.running], year: 2026).maxUses, 1)
        XCTAssertEqual(WayMap.build(ways, families: [.cycling], year: 2025), WayMap(lines: [], sessions: 0, maxUses: 0, bounds: nil))
        let f = WayMap.filters(ways)
        XCTAssertEqual(f.years, [2026, 2025])
        XCTAssertEqual(Set(f.families), [.running, .cycling])
        func points(_ d: Double) -> Int { WayMap.build(ways, detailM: d).lines.reduce(0) { $0 + (RouteMatch.decode($1.polyline)?.count ?? 0) } }
        XCTAssertGreaterThan(points(2), 2 * points(100))
        XCTAssertGreaterThan(points(5_000), -1)
        XCTAssertEqual(WayMap.build(ways, detailM: .nan).sessions, 3)
    }

    func testGapsAreNotDrawn() throws {
        var f = MadeUpWay([(4_000, 3)]).fixes()
        for i in f.indices where i > 600 { f[i].segment = 1; f[i].ts += 900; f[i].lat += 5_000 / 111_195.0 }
        let m = WayMap.build([.init(family: .running, day: "2026-05-01", track: try XCTUnwrap(RouteTrack(f, family: .running)))])
        XCTAssertEqual(meters(m), 4_000, accuracy: 200)
        XCTAssertEqual(m.lines.count, 2)
    }

    func testARoundIsClosed() {
        var w = MadeUpWay([(1, 1)])
        w.points = (0...700).map { (i: Int) -> (Double, Double, Double) in
            let turn = Double(i) / 100
            let x: Double = 200 * cos(turn), y: Double = 200 * sin(turn)
            return (x, y, MadeUpWay.t0 + Double(i))
        }
        XCTAssertEqual(meters(WayMap.build([way(w)])), 2 * .pi * 200, accuracy: 120)
    }

    func testThousandsOfKilometresStayQuick() {
        let ways = (0..<200).map { way(MadeUpWay([(10_000, 5)], turn: Double($0 % 8) * 0.8), noise: 3, seed: UInt64($0 + 1)) }
        let start = Date()
        let m = WayMap.build(ways)
        XCTAssertLessThan(Date().timeIntervalSince(start), 60, "a debug build on a slow machine")
        XCTAssertGreaterThan(m.maxUses, 20)
    }
}

final class RoutePrivacyTests: XCTestCase {
    private let home = RouteFix(lat: 48, lon: 11)
    private func place(_ seed: UInt64, radius: Double = 500) -> PrivacyPlace {
        var r = SeededRandom(seed)
        return PrivacyPlace(id: "h", name: "Home", lat: home.lat, lon: home.lon, radiusM: radius, using: &r)!
    }
    private func at(_ x: Double, _ y: Double) -> RouteFix { MadeUpWay([(1, 1)]).fix(x, y) }

    func testNothingNearThePlaceIsEverShown() {
        for seed in 1...20 as ClosedRange<UInt64> {
            for radius in [200.0, 500, 1_500] {
                let p = place(seed, radius: radius)
                // From the door, back to the door, and past it in the middle.
                let out = MadeUpWay([(5_000, 3)], turn: Double(seed)).line
                for line in [out, out.reversed(), Array(out.reversed()) + MadeUpWay([(4_000, 3)], turn: Double(seed) + 2).line,
                             [at(-9_000, 60), at(9_000, -40)]] {
                    for shown in [RoutePrivacy.visible(line, places: [p]), RoutePrivacy.forSharing(line, places: [p], toleranceM: 30)] {
                        XCTAssertFalse(shown.isEmpty)
                        for (a, b) in shown.flatMap({ zip($0, $0.dropFirst()) }) {
                            XCTAssertGreaterThan(RouteMatch.distance(home, toSegment: a, b), radius * 0.49, "seed \(seed)")
                            XCTAssertGreaterThan(RouteMatch.distance(p.center, toSegment: a, b), radius * 0.99)
                        }
                    }
                }
            }
        }
    }

    func testManyPicturesDoNotRevealTheMiddle() {
        for seed in 1...12 as ClosedRange<UInt64> {
            let p = place(seed)
            // Runs in every direction: the cuts lie on a circle; its middle is what somebody could work out.
            let cuts = (0..<36).compactMap { i -> RouteFix? in
                let a = Double(i) * .pi / 18
                return RoutePrivacy.visible([home, at(3_000 * sin(a), 3_000 * cos(a))], places: [p]).first?.first
            }
            XCTAssertEqual(cuts.count, 36)
            for c in cuts { XCTAssertEqual(RouteMatch.distance(c, p.center), 500, accuracy: 2) }
            // Far enough from the door to give no house away, near enough that the smallest circle still covers it well.
            let off = RouteMatch.distance(p.center, home)
            XCTAssertGreaterThan(off, 30); XCTAssertLessThan(off, 80)
        }
        // Drawn differently for every place, and the same for every picture of one place.
        XCTAssertNotEqual(place(1).center, place(2).center)
    }

    /// Two pictures with two sizes gave the door away while the shift was a share of the size:
    /// home = (c1 * R2 - c2 * R1) / (R2 - R1).
    func testTwoPicturesWithTwoSizesDoNotGiveTheDoorAway() {
        for seed in 1...12 as ClosedRange<UInt64> {
            var p = place(seed)
            let first = p.center
            for size in [1_000.0, 200, 2_000, 500] {
                p.resize(size)
                XCTAssertEqual(RouteMatch.distance(p.center, first), 0, accuracy: 0.01, "the middle stays, whatever the size")
                XCTAssertLessThanOrEqual(RouteMatch.distance(p.center, home), size / 2)
            }
        }
        var p = place(3)
        p.resize(10); XCTAssertEqual(p.radiusM, 200)
    }

    /// Marked again and again, each time some metres off: every picture has the same middle, so there is nothing to average.
    func testADeletedPlaceMarkedAgainKeepsItsMiddle() throws {
        var r = SeededRandom(4)
        let first = place(4)
        for i in 0..<40 {
            let door = at(Double(i % 5) * 4 - 8, Double(i % 7) * 4 - 12)
            let again = try XCTUnwrap(PrivacyPlace(id: "n\(i)", name: "", lat: door.lat, lon: door.lon, radiusM: 200, earlier: [first.middle], using: &r))
            XCTAssertEqual(again.middle, first.middle)
            XCTAssertLessThanOrEqual(RouteMatch.distance(again.center, door), 100, "half the smallest radius")
        }
        // Another house gets a circle of its own.
        let moved = try XCTUnwrap(PrivacyPlace(id: "far", name: "", lat: at(300, 0).lat, lon: at(300, 0).lon, earlier: [first.middle], using: &r))
        XCTAssertNotEqual(moved.middle, first.middle)
    }

    func testPiecesAndEmptyLines() throws {
        let p = place(1)
        XCTAssertEqual(RoutePrivacy.visible([at(-3_000, 0), at(3_000, 0)], places: [p]).count, 2, "past the place between two points")
        XCTAssertEqual(RoutePrivacy.visible([at(0, 0), at(50, 0), at(0, 50)], places: [p]), [], "never left the zone")
        XCTAssertEqual(RoutePrivacy.visible([at(0, 0)], places: []), [])
        let far = [at(5_000, 0), at(6_000, 0), at(7_000, 100)]
        XCTAssertEqual(RoutePrivacy.visible(far, places: [p]), [far])
        XCTAssertEqual(RoutePrivacy.visible(far, places: []), [far])
        // Two places that overlap leave no crumb between them.
        var r = SeededRandom(9)
        let next = try XCTUnwrap(PrivacyPlace(id: "2", name: "Work", lat: at(600, 0).lat, lon: at(600, 0).lon, using: &r))
        for piece in RoutePrivacy.visible([at(-3_000, 0), at(3_000, 0)], places: [p, next]) { XCTAssertGreaterThan(RouteMatch.length(piece), 500) }
        XCTAssertNil(PrivacyPlace(id: "x", name: "", lat: 100, lon: 0, using: &r))
        XCTAssertEqual(try JSONDecoder().decode(PrivacyPlace.self, from: JSONEncoder().encode(p)), p)
    }

    func testASharedMapHidesThePlaceToo() {
        for seed in 1...6 as ClosedRange<UInt64> {
            let p = place(seed)
            let ways = (0..<5).map { WayMap.Way(family: .running, day: "2026-01-01", pieces: [MadeUpWay([(4_000, 3)], turn: Double($0)).line]) }
            let m = WayMap.build(ways, hiding: [p])
            XCTAssertFalse(m.lines.isEmpty)
            for l in m.lines { let line = RouteMatch.decode(l.polyline)!; for (a, b) in zip(line, line.dropFirst()) {
                XCTAssertGreaterThan(RouteMatch.distance(home, toSegment: a, b), 245)
            } }
        }
    }

    func testSimplifyingKeepsTheShape() {
        let line = MadeUpWay([(5_000, 3)]).line
        for tolerance in [2.0, 10, 50] {
            let s = RouteMatch.simplified(line, toleranceM: tolerance)
            XCTAssertLessThan(s.count, line.count / 5)
            for p in line { XCTAssertLessThan(zip(s, s.dropFirst()).map { RouteMatch.distance(p, toSegment: $0, $1) }.min()!, tolerance * 1.05) }
        }
    }
}
