import XCTest
@testable import StrandTraining

/// A way section by section: the time of the whole and of its parts are one, and hills cost what the sport makes of them.
final class RoutePacingTests: XCTestCase {
    /// A straight way north with a point every 25 m; `height` by metres.
    private func way(_ meters: Double, height: (Double) -> Double?) -> [CoursePoint] {
        stride(from: 0.0, through: meters, by: 25).map { m in CoursePoint(lat: 50 + m / 111_195, lon: 8, elevationM: height(m)) }
    }
    /// 1 km flat, 1 km up at a slope, 1 km down again.
    private func hill(_ slope: Double) -> [CoursePoint] { way(3_000) { m in 100 + slope * max(0, min(m - 1_000, 3_000 - m)) } }

    func testTheSectionsAddUpToTheWhole() throws {
        for family in RoutePlan.families {
            let speed: Double = family == .cycling ? 7 : 3
            let p = try XCTUnwrap(RoutePacing(hill(0.08), meters: 3_000, pacer: RoutePacer(metersPerSecond: speed), family: family))
            let parts = p.sections.compactMap(\.seconds).reduce(0, +)
            XCTAssertEqual(try XCTUnwrap(p.seconds), parts, accuracy: 31, "\(family)")
            XCTAssertEqual(p.sections.first?.startM, 0); XCTAssertEqual(try XCTUnwrap(p.sections.last?.endM), 3_000, accuracy: 2)
            for (a, b) in zip(p.sections, p.sections.dropFirst()) { XCTAssertEqual(a.endM, b.startM, accuracy: 0.1) }
            let climb = try XCTUnwrap(p.climbs.first), flat = try XCTUnwrap(p.sections.first)
            XCTAssertEqual(p.climbs.count, 1)
            XCTAssertEqual(climb.gradient, 0.08, accuracy: 0.01); XCTAssertEqual(climb.changeM, 80, accuracy: 6)
            XCTAssertGreaterThan(try XCTUnwrap(climb.secondsPerKm), try XCTUnwrap(flat.secondsPerKm) * 1.2, "\(family)")
            XCTAssertEqual(try XCTUnwrap(p.seconds(at: 3_000)), parts, accuracy: 1)
            XCTAssertLessThan(try XCTUnwrap(p.seconds(at: 900)), try XCTUnwrap(p.seconds(at: 1_500)))
        }
    }

    func testSteeperTakesLonger() throws {
        for family in RoutePlan.families {
            let times = try [0.0, 0.04, 0.08, 0.15].map { s in
                try XCTUnwrap(RoutePacing(way(4_000) { 100 + s * $0 }, meters: 4_000, pacer: RoutePacer(metersPerSecond: family == .cycling ? 6 : 2), family: family)?.seconds)
            }
            XCTAssertEqual(times, times.sorted(), "\(family)"); XCTAssertGreaterThan(times[3], times[0] * 1.3)
        }
        // On the flat it is the usual pace and nothing else.
        let flat = try XCTUnwrap(RoutePacing(way(4_000) { _ in 100 }, meters: 4_000, pacer: RoutePacer(metersPerSecond: 2), family: .walking))
        XCTAssertEqual(try XCTUnwrap(flat.seconds), 2_000, accuracy: 40)
        XCTAssertTrue(flat.climbs.isEmpty); XCTAssertEqual(flat.reliefM, 0); XCTAssertEqual(Set(flat.points.map(\.level)), [0])
    }

    func testWithoutHeightsOrPaceItSaysOnlyWhatIsKnown() throws {
        let bare = try XCTUnwrap(RoutePacing(way(3_000) { _ in nil }, meters: 3_600, pacer: RoutePacer(metersPerSecond: 3), family: .running))
        XCTAssertEqual(bare.seconds, 1_200, "the length said beside the way counts, not that of the drawn line")
        XCTAssertNil(bare.reliefM); XCTAssertTrue(bare.sections.isEmpty); XCTAssertTrue(bare.points.isEmpty)
        XCTAssertEqual(bare.seconds(at: 1_800), 600)
        let slow = try XCTUnwrap(RoutePacing(hill(0.08), meters: 3_000, pacer: nil, family: .running))
        XCTAssertNil(slow.seconds); XCTAssertEqual(slow.climbs.count, 1); XCTAssertNil(slow.climbs[0].secondsPerKm)
        XCTAssertNil(RoutePacing([], meters: 0, pacer: nil, family: .running))
    }

    func testThePictureFollowsTheHill() throws {
        let p = try XCTUnwrap(RoutePacing(hill(0.12), meters: 3_000, pacer: nil, family: .running))
        XCTAssertLessThanOrEqual(p.points.count, RoutePacing.mostPoints)
        XCTAssertEqual(p.points.first?.x, 0); XCTAssertEqual(p.points.last?.x, 1)
        let top = try XCTUnwrap(p.points.max { $0.y < $1.y })
        XCTAssertEqual(top.x, 2.0 / 3, accuracy: 0.03); XCTAssertEqual(top.y, 1, accuracy: 0.001)
        XCTAssertEqual(p.points.filter { $0.x > 0.4 && $0.x < 0.6 }.map(\.level).min(), 3)
        XCTAssertEqual(p.points.filter { $0.x > 0.75 }.map(\.level).max(), 0, "down is not steep up")
    }

    func testAPlanCarriesItsHeightsIntoTheProfile() throws {
        let plan = try RoutePlan(file: hill(0.08), family: .running)
        let p = try XCTUnwrap(plan.pacing(RoutePacer(metersPerSecond: 3)))
        XCTAssertEqual(try XCTUnwrap(p.reliefM), 80, accuracy: 8)
        XCTAssertEqual(try XCTUnwrap(p.climbs.first).startM, 1_000, accuracy: 120)
        // There and back the hill comes twice.
        let back = plan.applying(.shape(.outAndBack))
        XCTAssertEqual(try XCTUnwrap(back.pacing(nil)).climbs.count, 2)
        // One leg without heights: none for the whole way.
        var open = plan.applying(.add(RouteFix(lat: 50.05, lon: 8)))
        open.fillStraight()
        XCTAssertNil(open.pacing(nil)?.reliefM)
        XCTAssertNil(RoutePlan().pacing(nil))
    }
}
