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
            let track = loop(1_500), ends = SharedRoute.ends(of: track, earlier: [], using: &r), s = SharedRoute(track, hiding: ends)
            XCTAssertEqual(ends.count, 2); XCTAssertEqual(ends[0].middle, ends[1].middle, "one door, one circle")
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
        let first = SharedRoute.ends(of: loop(1_500), earlier: [], using: &r)
        for side in [800.0, 1_000, 2_000] { XCTAssertEqual(SharedRoute.ends(of: loop(side), earlier: first.map(\.middle), using: &r).map(\.middle), first.map(\.middle)) }
    }

    func testALapAroundTheHouseLeavesNothing() {
        var r = Fixed(x: 3)
        let t = loop(60), s = SharedRoute(t, hiding: SharedRoute.ends(of: t, earlier: [], using: &r))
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
        let spot = UsualSpot.suggest(about: home[0], among: home, marked: [], declined: [])
        XCTAssertEqual(spot?.sessions, 6); XCTAssertEqual(spot?.days, 6)
        XCTAssertLessThan(far(RouteFix(lat: spot!.lat, lon: spot!.lon), door), 60)
        XCTAssertNil(UsualSpot.suggest(about: home[0], among: Array(home.prefix(4)), marked: [], declined: []), "four sessions are no habit")
        XCTAssertNil(UsualSpot.suggest(about: session(9, lake, lake), among: home, marked: [], declined: []), "this one began elsewhere")
        XCTAssertNil(UsualSpot.suggest(about: home[0], among: home, marked: [], declined: [door]), "asked and answered")
        let far = (10..<40).map { session($0, fix(north: Double($0) * 1_000, east: 0), fix(north: Double($0) * 1_000, east: 900)) }
        XCTAssertNil(UsualSpot.suggest(about: home[0], among: home + far, marked: [], declined: []), "six of thirty six")
        var r = Fixed(x: 1)
        let marked = PrivacyPlace(id: "h", name: "Home", lat: door.lat, lon: door.lon, using: &r)!
        XCTAssertNil(UsualSpot.suggest(about: home[0], among: home, marked: [marked], declined: []))
    }
}
