import XCTest
@testable import StrandTraining

final class HiddenGroundTests: XCTestCase {
    private let door = RouteFix(lat: 48.1, lon: 11.5)
    private func at(_ x: Double, _ y: Double) -> RouteFix {
        RouteFix(lat: door.lat + y / 111_195, lon: door.lon + x / (111_195 * cos(door.lat * .pi / 180)))
    }
    private func xy(_ f: RouteFix) -> (x: Double, y: Double) { ((f.lon - door.lon) * 111_195 * cos(door.lat * .pi / 180), (f.lat - door.lat) * 111_195) }
    private func far(_ a: RouteFix, _ b: RouteFix) -> Double { RouteMatch.distance(a, b) }
    private func normal(_ r: inout SeededRandom, _ sigma: Double) -> Double {
        sigma * (-2 * log(Double.random(in: 1e-12...1, using: &r))).squareRoot() * cos(2 * .pi * Double.random(in: 0..<1, using: &r))
    }

    /// Pictures of runs that leave these starts, one after the other, as the store would make them.
    /// `cuts`: where the lines begin; `middles`: every middle somebody could work out from the hidden circles, in the order they came up.
    private func pictures(_ starts: [RouteFix], _ r: inout SeededRandom, marked: [PrivacyPlace] = []) -> (middles: [HiddenMiddle], cuts: [RouteFix]) {
        var known: [HiddenMiddle] = [], cuts: [RouteFix] = []
        for s in starts {
            let p = HiddenGround.plan(around: [s], marked: marked, known: known, using: &r)
            known += p.drawn
            let a = Double.random(in: 0..<(2 * .pi), using: &r), o = xy(s)
            let lines = RoutePrivacy.forSharing((0...150).map { at(o.x + 20 * Double($0) * cos(a), o.y + 20 * Double($0) * sin(a)) }, places: p.circles)
            for f in lines.joined() { XCTAssertGreaterThan(far(f, s), HiddenGround.clearM - 1, "the start itself stays well inside") }
            guard let first = lines.first?.first else { XCTFail("a run of three kilometres leaves something to show"); continue }
            // What a stranger measures is a circle around one of the known middles, in a size that says nothing exact.
            XCTAssertTrue(p.circles.contains { abs(far(first, $0.center) - $0.radiusM) < 6 })
            XCTAssertTrue(p.circles.allSatisfy { $0.radiusM.truncatingRemainder(dividingBy: 100) == 0 })
            cuts.append(first)
        }
        return (known, cuts)
    }
    private func average(_ m: [HiddenMiddle]) -> RouteFix {
        RouteFix(lat: m.map(\.lat).reduce(0, +) / Double(m.count), lon: m.map(\.lon).reduce(0, +) / Double(m.count))
    }

    /// Fifty pictures from one door nobody marked, the start scattered by 30 and by 60 m to every side.
    func testFiftyPicturesSayNoMoreThanOne() {
        for sigma in [30.0, 60] {
            var one = 0.0, all = 0.0, several = 0
            let homes = 300
            for seed in 1...UInt64(homes) {
                var r = SeededRandom(seed &* 7_919 &+ UInt64(sigma))
                let m = pictures((0..<50).map { _ in at(normal(&r, sigma), normal(&r, sigma)) }, &r).middles
                one += far(average([m[0]]), door); all += far(average(m), door)
                if m.count > 1 { several += 1 }
            }
            XCTAssertGreaterThanOrEqual(all, one * 0.999, "scatter \(sigma)")
            XCTAssertLessThanOrEqual(several, sigma == 30 ? 0 : 2, "scatter \(sigma): one door, one middle")
        }
    }

    /// The watch starts a little farther up the street every day.
    func testStartsThatWanderAlongAStreet() {
        for seed in 1...60 as ClosedRange<UInt64> {
            var r = SeededRandom(seed)
            let m = pictures((0..<60).map { at(Double($0) * 12 + normal(&r, 8), normal(&r, 8)) }, &r).middles
            XCTAssertLessThanOrEqual(m.count, 3, "720 m of street are not sixty circles")
            XCTAssertGreaterThanOrEqual(far(average(m), door), min(60, far(average([m[0]]), door)))
            for (a, b) in zip(m, m.dropFirst()) { XCTAssertGreaterThan(far(average([a]), average([b])), 300) }
        }
    }

    /// Two homes 300 m apart, visited in turn: neither is given away, whether they share a circle or not.
    func testTwoHomesCloseToEachOther() {
        let other = at(300, 0)
        var one = 0.0, all = 0.0
        for seed in 1...200 as ClosedRange<UInt64> {
            var r = SeededRandom(seed)
            let m = pictures((0..<50).map { i in at((i % 2 == 0 ? 0 : 300) + normal(&r, 30), normal(&r, 30)) }, &r).middles
            XCTAssertLessThanOrEqual(m.count, 2)
            one += far(average([m[0]]), door); all += far(average(m), door)
            // The second home: its circle is the first one, or one of its own drawn like any other.
            if m.count == 1 { XCTAssertGreaterThan(far(average(m), other), 100) }
        }
        // Now and then the two get a circle each; between them their average says nothing about one door.
        XCTAssertGreaterThanOrEqual(all, one * 0.99)
    }

    func testEveryCircleInUseIsHiddenAlsoHalfway() {
        var r = SeededRandom(5)
        let home = HiddenGround.plan(around: [at(0, 0)], marked: [], known: [], using: &r).drawn
        XCTAssertEqual(home.count, 1)
        let past = (-150...150).map { at(Double($0) * 20, 30) }
        let p = HiddenGround.plan(around: [past.first!, past.last!], marked: [], known: home, using: &r)
        let lines = RoutePrivacy.forSharing(past, places: p.circles)
        XCTAssertEqual(lines.count, 2, "a hole around the home on the way")
        for f in lines.joined() { XCTAssertGreaterThan(far(f, door), 120) }
        // Ends shown on purpose: their own circle goes, the home on the way stays hidden.
        let race = HiddenGround.plan(around: [], marked: [], known: home + p.drawn, showing: [past.first!, past.last!], using: &r)
        XCTAssertEqual(race.circles.map(\.middle), home); XCTAssertTrue(race.drawn.isEmpty)
    }

    func testAMarkedPlaceNeedsNoSecondCircle() {
        for seed in 1...40 as ClosedRange<UInt64> {
            var r = SeededRandom(seed)
            // Shared first, marked afterwards: the place takes the middle the pictures already had.
            let before = pictures((0..<10).map { _ in at(normal(&r, 30), normal(&r, 30)) }, &r).middles
            for size in [200.0, 500, 2_000] {
                let place = PrivacyPlace(id: "h", name: "Home", lat: door.lat, lon: door.lon, radiusM: size, earlier: before, using: &r)!
                XCTAssertEqual(place.middle, before[0]); XCTAssertGreaterThanOrEqual(place.radiusM, size)
                XCTAssertGreaterThanOrEqual(place.radiusM - far(place.center, door), HiddenGround.clearM)
                let after = HiddenGround.plan(around: (0..<30).map { _ in at(normal(&r, 60), normal(&r, 60)) }, marked: [place], known: before, using: &r)
                XCTAssertTrue(after.drawn.isEmpty); XCTAssertEqual(Set(after.circles.map(\.middle)), [before[0]])
            }
        }
    }

    func testAStayIsHiddenAndATrafficLightIsNot() {
        func track(_ wait: Double, broken: Bool) -> RouteTrack {
            // Ten minutes there, some time at one spot, ten minutes on.
            let line = (0...200).map { at(Double($0) * 20, 0) }
            var t = (0...200).map { Double($0) * 6 }
            for i in 101...200 { t[i] += wait }
            return RouteTrack(fixes: line, times: t, breaks: broken ? [101] : [])
        }
        XCTAssertTrue(track(90, broken: true).stays.isEmpty)
        for broken in [true, false] {
            let t = track(600, broken: broken)
            for stay in t.stays { XCTAssertLessThan(far(stay, at(2_010, 0)), RouteTrack.stayM) }
            XCTAssertFalse(t.stays.isEmpty)
            var r = SeededRandom(2)
            let s = SharedRoute(t, hiding: HiddenGround.plan(around: t.ends + t.stays, marked: [], known: [], using: &r).circles)
            XCTAssertEqual(s.lines.count, 2)
            for f in s.lines.joined() { XCTAssertGreaterThan(far(f, at(2_010, 0)), 90) }
            XCTAssertEqual(s.drawnM / s.drawnS!, 20 / 6, accuracy: 0.02, "the stay itself does not count")
        }
        // Moving about in front of the house for ten minutes.
        var points: [RouteFix] = [], times: [Double] = []
        for i in 0..<60 { points.append(at(i % 2 == 0 ? 0 : 30, Double(i % 3) * 15)); times.append(Double(i) * 10) }
        for i in 0..<100 { points.append(at(30 + Double(i) * 20, 0)); times.append(600 + Double(i) * 6) }
        XCTAssertFalse(RouteTrack(fixes: points, times: times, breaks: []).stays.isEmpty)
        // A lap around a track every 90 seconds is no stay.
        let laps = (0..<400).map { i in at(64 * cos(Double(i) * 0.3125), 64 * sin(Double(i) * 0.3125)) }
        XCTAssertTrue(RouteTrack(fixes: laps, times: laps.indices.map { Double($0) * 5 }, breaks: []).stays.isEmpty)
    }

    func testAPieceTooShortToDrawCountsNoTime() {
        // 1 km, then a gap, 60 m in a minute, a gap, 1 km.
        var points = (0...50).map { at(Double($0) * 20, 0) }, times = (0...50).map { Double($0) * 5 }
        points += (0...3).map { at(3_000 + Double($0) * 20, 0) }; times += (0...3).map { 1_000 + Double($0) * 20 }
        points += (0...50).map { at(6_000 + Double($0) * 20, 0) }; times += (0...50).map { 2_000 + Double($0) * 5 }
        let s = SharedRoute(RouteTrack(fixes: points, times: times, breaks: [51, 55]), hiding: [])
        XCTAssertEqual(s.lines.count, 2); XCTAssertEqual(s.drawnM, 2_000, accuracy: 2); XCTAssertEqual(try XCTUnwrap(s.drawnS), 500, accuracy: 1)
    }
}
