import XCTest
@testable import StrandTraining

final class SharedRouteTests: XCTestCase {
    struct Fixed: RandomNumberGenerator { var x: UInt64; mutating func next() -> UInt64 { x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return x } }
    private let door = RouteFix(lat: 48.1, lon: 11.5)
    private func fix(north: Double, east: Double) -> RouteFix {
        RouteFix(lat: door.lat + north / 111_195, lon: door.lon + east / (111_195 * cos(door.lat * .pi / 180)))
    }
    /// A square loop of `side` metres from the door, 3 m/s.
    private func loop(_ side: Double) -> RouteTrack {
        var at: [(Double, Double)] = []
        for m in stride(from: 0.0, through: 4 * side, by: 20) {
            switch m { case ..<side: at.append((m, 0)); case ..<(2 * side): at.append((side, m - side)); case ..<(3 * side): at.append((3 * side - m, side)); default: at.append((0, 4 * side - m)) }
        }
        return RouteTrack(fixes: at.map { fix(north: $0.0, east: $0.1) }, times: at.indices.map { Double($0) * 20 / 3 }, breaks: [])
    }
    private func far(_ a: RouteFix, _ b: RouteFix) -> Double { RouteMatch.length([a, b]) }

    func testNothingNearTheDoorIsDrawn() {
        for seed in UInt64(1)...40 {
            var r = Fixed(x: seed)
            let track = loop(1_500), plan = HiddenGround.plan(around: track.ends, marked: [], known: [], using: &r), s = SharedRoute(track, hiding: plan.circles)
            XCTAssertEqual(plan.circles.count, 1, "one door, one circle"); XCTAssertEqual(plan.drawn.count, 1)
            XCTAssertFalse(s.lines.isEmpty); XCTAssertTrue(s.isCut)
            for p in s.lines.joined() { XCTAssertGreaterThan(far(p, door), 120) }
            // Length and time are of the same part, so they give the pace and not the hidden rest.
            XCTAssertEqual(s.drawnM / s.drawnS!, 3, accuracy: 0.05)
            XCTAssertEqual(s.lines.reduce(0) { $0 + RouteMatch.length($1) }, s.drawnM, accuracy: 40)
            XCTAssertLessThan(s.drawnM, s.wholeM - 200)
        }
    }

    func testTheSameDoorKeepsItsCircle() {
        var r = Fixed(x: 7)
        let first = HiddenGround.plan(around: loop(1_500).ends, marked: [], known: [], using: &r)
        for side in [800.0, 1_000, 2_000] {
            let next = HiddenGround.plan(around: loop(side).ends, marked: [], known: first.drawn, using: &r)
            XCTAssertEqual(next.circles, first.circles); XCTAssertTrue(next.drawn.isEmpty)
        }
    }

    func testALapAroundTheHouseLeavesNothing() {
        var r = Fixed(x: 3)
        let t = loop(60), s = SharedRoute(t, hiding: HiddenGround.plan(around: t.ends, marked: [], known: [], using: &r).circles)
        XCTAssertTrue(s.lines.isEmpty); XCTAssertNil(s.drawnS)
    }

    func testNoLineIsDrawnAcrossAGap() {
        let a = (0...50).map { fix(north: Double($0) * 20, east: 0) }, b = (0...50).map { fix(north: 5_000 + Double($0) * 20, east: 0) }
        let t = RouteTrack(fixes: a + b, times: [], breaks: [a.count]), s = SharedRoute(t, hiding: [])
        XCTAssertEqual(s.lines.count, 2); XCTAssertEqual(s.drawnM, 2_000, accuracy: 5); XCTAssertNil(s.drawnS); XCTAssertFalse(s.isCut)
    }

    func testWhenAPlaceIsSuggested() {
        func session(_ n: Int, _ start: RouteFix, _ end: RouteFix) -> UsualSpot.Session { .init(id: "\(n)", day: StudioDay.add("2026-11-01", n), start: start, end: end) }
        let lake = fix(north: 8_000, east: 0)
        let home = (0..<6).map { session($0, fix(north: Double($0 % 3) * 30, east: 20), fix(north: 0, east: Double($0) * 10)) }
        let spots = UsualSpot.all(home), spot = UsualSpot.suggest(on: [home[0].start, lake], among: spots, marked: [])
        XCTAssertEqual(spots.count, 1); XCTAssertEqual(spot?.sessions, 6); XCTAssertEqual(spot?.days, 6)
        XCTAssertLessThan(far(spot!.fix, door), 60)
        XCTAssertTrue(UsualSpot.all(Array(home.prefix(4))).isEmpty, "four sessions are no habit")
        XCTAssertNil(UsualSpot.suggest(on: [lake, fix(north: 9_000, east: 0)], among: spots, marked: []), "this one never comes near")
        XCTAssertNotNil(UsualSpot.suggest(on: [lake, fix(north: -4_000, east: 60)], among: spots, marked: []), "this one passes the door halfway")
        XCTAssertTrue(UsualSpot.all(home, declined: [door]).isEmpty, "asked and answered")
        let far = (10..<40).map { session($0, fix(north: Double($0) * 1_000, east: 0), fix(north: Double($0) * 1_000, east: 900)) }
        XCTAssertTrue(UsualSpot.all(home + far).isEmpty, "six of thirty six")
        // Home and work, both on every day.
        let both = (0..<10).map { session($0, door, lake) }
        XCTAssertEqual(UsualSpot.all(both).count, 2)
        var r = Fixed(x: 1)
        let marked = PrivacyPlace(id: "h", name: "Home", lat: door.lat, lon: door.lon, using: &r)!
        XCTAssertNil(UsualSpot.suggest(on: [door, lake], among: spots, marked: [marked]))
    }
}
