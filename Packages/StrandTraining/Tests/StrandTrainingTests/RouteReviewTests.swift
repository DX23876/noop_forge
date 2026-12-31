import XCTest
@testable import StrandTraining

/// A way against even effort: parts are compared with each other, so a fast day is no finding.
final class RouteReviewTests: XCTestCase {
    /// 1 km flat, 1 km up, 1 km down.
    private let profile: [CoursePoint] = stride(from: 0.0, through: 3_000, by: 25).map { m in
        CoursePoint(lat: 50 + m / 111_195, lon: 8, elevationM: 100 + 0.08 * max(0, min(m - 1_000, 3_000 - m)))
    }

    /// Run at even effort, each step's time changed by `factor` at its place.
    private func review(_ factor: (Double) -> Double) throws -> RouteReview {
        let pacing = try XCTUnwrap(RoutePacing(profile, meters: 3_000, pacer: RoutePacer(metersPerSecond: 3), family: .running))
        let line = profile.map { RouteFix(lat: $0.lat, lon: $0.lon) }
        var times = [1_000_000.0]
        for i in 1..<line.count {
            let from = Double(i - 1) * 25
            let before = try XCTUnwrap(pacing.seconds(at: from)), after = try XCTUnwrap(pacing.seconds(at: from + 25))
            times.append(times[i - 1] + (after - before) * factor(from))
        }
        let route = try XCTUnwrap(RouteToFollow(line))
        let ghost = try XCTUnwrap(RouteGhost(RouteTrack(fixes: line, times: times, breaks: []), on: route, id: "a", day: "2026-05-01"))
        return RouteReview(ghost, pacing: pacing)
    }

    func testAFastDayIsEvenAllTheSame() throws {
        for factor in [1.0, 0.8, 1.3] {
            let r = try review { _ in factor }
            XCTAssertEqual(r.climbs, .even, "\(factor)"); XCTAssertEqual(r.secondHalf, .even, "\(factor)")
            XCTAssertEqual(r.seconds, try XCTUnwrap(r.usualSeconds) * factor, accuracy: 15)
            XCTAssertEqual(r.sections.map(\.seconds).reduce(0, +), r.seconds, accuracy: 1)
            XCTAssertEqual(try XCTUnwrap(r.sections.last?.section.endM), r.meters, accuracy: 0.1)
        }
    }

    func testTheClimbsAndTheHalvesAreHeard() throws {
        let up = try review { m in (1_000.0..<2_000.0).contains(m) ? 0.8 : 1 }
        XCTAssertEqual(up.climbs, .harder)
        XCTAssertLessThan(try XCTUnwrap(up.sections.first { $0.section.kind == .climb }?.difference), -30)
        let gentle = try review { m in (1_000.0..<2_000.0).contains(m) ? 1.25 : 1 }
        XCTAssertEqual(gentle.climbs, .easier)
        let slower = try review { m in m >= 1_500 ? 1.2 : 1 }, quicker = try review { m in m >= 1_500 ? 0.8 : 1 }
        XCTAssertEqual(slower.secondHalf, .easier); XCTAssertEqual(quicker.secondHalf, .harder)
    }

    func testWithoutAPaceOnlyTheTimeIsSaid() throws {
        let line = profile.map { RouteFix(lat: $0.lat, lon: $0.lon) }, route = try XCTUnwrap(RouteToFollow(line))
        let track = RouteTrack(fixes: line, times: line.indices.map { 1_000_000 + Double($0) * 8 }, breaks: [])
        let r = RouteReview(try XCTUnwrap(RouteGhost(track, on: route, id: "a", day: "")), pacing: nil)
        XCTAssertNil(r.usualSeconds); XCTAssertNil(r.climbs); XCTAssertNil(r.secondHalf); XCTAssertTrue(r.sections.isEmpty)
        XCTAssertEqual(r.seconds, 960, accuracy: 10)
    }
}
