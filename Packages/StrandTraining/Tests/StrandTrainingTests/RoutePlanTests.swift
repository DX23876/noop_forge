import XCTest
@testable import StrandTraining

/// A way set point by point: what an edit opens, what it keeps, and what the line comes to.
final class RoutePlanTests: XCTestCase {
    /// Points in metres north and east of 50, 8.
    private func at(_ north: Double, _ east: Double) -> RouteFix {
        let lat = 50 + north / 111_195, lon = 8 + east / (111_195 * cos(50 * .pi / 180))
        return RouteFix(lat: (lat * 1e5).rounded() / 1e5, lon: (lon * 1e5).rounded() / 1e5)
    }
    private func plan(_ points: [RouteFix], _ shape: RoutePlan.Shape = .oneWay) -> RoutePlan {
        points.reduce(RoutePlan(shape: shape)) { $0.applying(.add($1)) }
    }

    func testAnEditOpensOnlyTheLegsItTouches() {
        var p = plan([at(0, 0), at(1_000, 0), at(1_000, 1_000), at(0, 1_000)])
        XCTAssertEqual(p.gaps.count, 3)
        p.fillStraight()
        XCTAssertTrue(p.gaps.isEmpty)
        XCTAssertEqual(p.meters, 3_000, accuracy: 5)
        let moved = p.applying(.move(1, to: at(1_200, 0)))
        XCTAssertEqual(moved.gaps, [.init(from: at(0, 0), to: at(1_200, 0)), .init(from: at(1_200, 0), to: at(1_000, 1_000))])
        XCTAssertEqual(moved.legs[2], p.legs[2])
        let without = p.applying(.remove(1))
        XCTAssertEqual(without.gaps, [.init(from: at(0, 0), to: at(1_000, 1_000))])
        let between = p.applying(.insert(at(500, 100), after: 0))
        XCTAssertEqual(between.points.count, 5); XCTAssertEqual(between.gaps.count, 2)
        XCTAssertEqual(p.applying(.remove(0)).gaps, [])
        XCTAssertEqual(plan([at(0, 0)]).applying(.remove(0)), RoutePlan())
    }

    func testAnEditThatCannotBeDoneChangesNothing() {
        let p = plan([at(0, 0), at(1_000, 0)])
        for e in [.add(at(1_000, 0)), .add(RouteFix(lat: 95, lon: 0)), .add(RouteFix(lat: .nan, lon: 0)), .move(7, to: at(0, 0)), .move(-1, to: at(0, 0)), .remove(2),
                  .insert(at(1, 1), after: 9), .family(.swimming)] as [RoutePlan.Edit] { XCTAssertEqual(p.applying(e), p) }
        let full = (0..<200).reduce(RoutePlan()) { $0.applying(.add(at(Double($1) * 100, 0))) }
        XCTAssertEqual(full.points.count, RoutePlan.mostPoints); XCTAssertTrue(full.isFull)
    }

    func testALoopClosesAndOutAndBackIsTwiceTheWay() {
        var p = plan([at(0, 0), at(1_000, 0), at(1_000, 1_000)])
        p.fillStraight()
        let loop = p.applying(.shape(.loop))
        XCTAssertEqual(loop.gaps, [.init(from: at(1_000, 1_000), to: at(0, 0))])
        XCTAssertEqual(loop.line.first, loop.line.last)
        let back = p.applying(.shape(.outAndBack))
        XCTAssertTrue(back.gaps.isEmpty)
        XCTAssertEqual(back.meters, 4_000, accuracy: 8); XCTAssertEqual(back.meters, RouteMatch.length(back.line), accuracy: 0.01)
        XCTAssertEqual(back.line.first, back.line.last); XCTAssertEqual(back.line.count, 5)
        XCTAssertEqual(loop.applying(.shape(.oneWay)), p, "back to one way nothing has to be looked for")
        // Somebody who ends on the first point has closed it already.
        XCTAssertEqual(plan([at(0, 0), at(1_000, 0), at(0, 0)], .loop).legs.count, 2)
    }

    func testAPathIsTakenOnlyWhenItLeadsThere() {
        var p = plan([at(0, 0), at(1_000, 0)])
        let gap = p.gaps[0]
        XCTAssertFalse(p.fill(gap, path: [at(0, 400), at(1_000, 0)], source: .region))
        XCTAssertFalse(p.fill(gap, path: [], source: .region))
        XCTAssertEqual(p.gaps, [gap])
        XCTAssertTrue(p.fill(gap, path: [at(0, 100), at(500, 100), at(1_000, 10)], heights: [100, 130, 120], source: .region))
        XCTAssertEqual(p.line.first, at(0, 0)); XCTAssertEqual(p.line.last, at(1_000, 0))
        XCTAssertEqual(p.straightMeters, 100, accuracy: 2, "only the way to the path is worth a word")
        XCTAssertTrue(p.usesMapData)
        XCTAssertEqual(p.climb, 30)
        XCTAssertEqual(p.applying(.shape(.outAndBack)).climb, 40)
        // An answer that comes after the point was moved.
        var moved = p.applying(.move(1, to: at(2_000, 0)))
        let before = moved
        moved.fill(gap, path: [at(0, 0), at(1_000, 0)], source: .region)
        XCTAssertEqual(moved, before)
    }

    func testTheClimbIsOnlySaidWhenAllOfItIsKnown() {
        var p = plan([at(0, 0), at(1_000, 0), at(2_000, 0)])
        p.fill(p.gaps[0], path: [at(0, 0), at(1_000, 0)], heights: [100, 150], source: .region)
        p.fillStraight()
        XCTAssertNil(p.climb)
        XCTAssertEqual(p.straightMeters, 1_000, accuracy: 3)
        XCTAssertNil(RoutePlan().climb)
    }

    func testTheTimeComesFromThePaceInWholeMinutes() {
        var p = plan([at(0, 0), at(3_000, 0)])
        p.fillStraight()
        XCTAssertEqual(p.pacing(RoutePacer(metersPerSecond: 3))?.seconds, 1_020)
        XCTAssertNil(p.pacing(nil)?.seconds); XCTAssertNil(p.pacing(RoutePacer(metersPerSecond: 0))?.seconds); XCTAssertNil(RoutePlan().pacing(RoutePacer(metersPerSecond: 3)))
    }

    func testARideLooksForItsOwnWays() {
        var p = plan([at(0, 0), at(1_000, 0)])
        p.fill(p.gaps[0], path: [at(0, 0), at(1_000, 0)], source: .region)
        XCTAssertTrue(p.applying(.family(.walking)).gaps.isEmpty)
        XCTAssertEqual(p.applying(.family(.cycling)).gaps.count, 1)
        XCTAssertEqual(p.applying(.reopen).gaps.count, 1)
    }

    func testAPlanSurvivesTheStore() throws {
        var p = plan([at(0, 0), at(1_000, 0), at(1_000, 900)], .loop)
        p.fill(p.gaps[0], path: [at(0, 0), at(500, 80), at(1_000, 0)], heights: [100, 112.26, 90], source: .region)
        p.fillStraight()
        let read = try JSONDecoder().decode(RoutePlan.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(read.points, p.points); XCTAssertEqual(read.shape, .loop); XCTAssertEqual(read.legs.map(\.source), [.region, .straight, .straight])
        XCTAssertEqual(read.line.count, p.line.count); XCTAssertEqual(read.meters, p.meters, accuracy: 2); XCTAssertTrue(read.gaps.isEmpty)
        let bad = #"{"points":[{"lat":95,"lon":1}],"legs":[],"shape":"loop","family":"running"}"#
        XCTAssertThrowsError(try JSONDecoder().decode(RoutePlan.self, from: Data(bad.utf8)))
    }

    func testALineOfApplesIsNeverWritten() throws {
        var p = plan([at(0, 0), at(1_000, 0), at(1_000, 900)])
        let secret = at(500, 377)
        p.fill(p.gaps[0], path: [at(0, 0), secret, at(1_000, 0)], heights: [1, 2, 3], source: .apple)
        p.fill(p.gaps[0], path: [at(1_000, 0), at(1_000, 900)], heights: [100, 90], source: .region)
        let far = p.meters
        XCTAssertGreaterThan(far, 2_100); XCTAssertFalse(p.isBare); XCTAssertTrue(p.usesApple); XCTAssertTrue(p.line.contains(secret))
        let data = try JSONEncoder().encode(p), read = try JSONDecoder().decode(RoutePlan.self, from: data)
        for q in [read, p.kept] {
            XCTAssertEqual(q.legs[0].line, [at(0, 0), at(1_000, 0)]); XCTAssertNil(q.legs[0].heights); XCTAssertEqual(q.legs[0].source, .apple)
            XCTAssertTrue(q.isBare && q.legs[0].isStraight); XCTAssertFalse(q.legs[1].isStraight); XCTAssertEqual(q.meters, far, accuracy: 2, "how far it is stays")
            XCTAssertEqual(q.gaps, [.init(from: at(0, 0), to: at(1_000, 0))], "Apple is asked again for this leg alone")
        }
        // Even a line somebody wrote into such a leg is not read.
        let forged = try XCTUnwrap(String(data: data, encoding: .utf8)).replacingOccurrences(of: RouteMatch.encode([at(0, 0), at(1_000, 0)]).replacingOccurrences(of: "\\", with: "\\\\"),
                                                                                             with: RouteMatch.encode([at(0, 0), secret, at(1_000, 0)]).replacingOccurrences(of: "\\", with: "\\\\"))
        XCTAssertFalse(try JSONDecoder().decode(RoutePlan.self, from: Data(forged.utf8)).line.contains(secret))
        // No answer: the leg stays what it is, through another round of the store and through a second try.
        var silent = read
        silent.fillStraight()
        XCTAssertEqual(silent, read)
        let reopened = read.applying(.reopen)
        XCTAssertEqual(reopened.legs[0], read.legs[0], "asked for again, and it still knows how far it was")
        XCTAssertEqual(reopened.legs[1].source, .open, "a way found on our own map is looked for again")
        XCTAssertEqual(try JSONDecoder().decode(RoutePlan.self, from: JSONEncoder().encode(read)).meters, read.meters, accuracy: 0.6)
        XCTAssertFalse(read.applying(.family(.cycling)).usesApple, "a ride does not take the distance of a walk")
        // An answer fills it.
        var again = read
        XCTAssertTrue(again.fill(read.gaps[0], path: [at(0, 0), secret, at(1_000, 0)], source: .apple))
        XCTAssertFalse(again.isBare); XCTAssertTrue(again.line.contains(secret)); XCTAssertTrue(again.gaps.isEmpty)
    }

    func testTheOtherWayRoundAndInTwo() throws {
        var p = [at(0, 0), at(1_000, 0), at(1_000, 1_000)].reduce(RoutePlan()) { $0.applying(.add($1)) }
        XCTAssertTrue(p.fill(p.gaps[0], path: [at(0, 0), at(500, 200), at(1_000, 0)], heights: [100, 120, 110], source: .region))
        p.fillStraight()
        let back = p.applying(.reverse)
        XCTAssertEqual(back.points, p.points.reversed()); XCTAssertEqual(back.line, p.line.reversed()); XCTAssertEqual(back.legs[1].heights, [110, 120, 100])
        XCTAssertEqual(back.meters, p.meters, accuracy: 0.1); XCTAssertEqual(back.applying(.reverse), p)
        XCTAssertEqual(p.applying(.shape(.outAndBack)).applying(.reverse), p.applying(.shape(.outAndBack)), "the same both ways")
        var ring = p.applying(.shape(.loop))
        ring.fillStraight()
        let turned = ring.applying(.reverse)
        XCTAssertEqual(turned.points, [p.points[0], p.points[2], p.points[1]], "a loop starts where it did"); XCTAssertTrue(turned.gaps.isEmpty)
        XCTAssertEqual(turned.line, ring.line.reversed())
        let ride = p.applying(.family(.cycling))
        var found = ride
        XCTAssertTrue(found.fill(found.gaps[0], path: [at(0, 0), at(1_000, 0)], source: .region))
        found.fillStraight()
        XCTAssertEqual(found.applying(.reverse).gaps.count, 1, "a one-way street is not ridden back")

        XCTAssertFalse(p.canSplit(at: 0)); XCTAssertFalse(p.canSplit(at: 2)); XCTAssertNil(p.split(at: 7))
        let parts = try XCTUnwrap(p.split(at: 1))
        XCTAssertEqual(parts.first.legs, [p.legs[0]]); XCTAssertEqual(parts.second.legs, [p.legs[1]])
        let ringParts = try XCTUnwrap(ring.split(at: 2))
        XCTAssertEqual(ringParts.second.points, [p.points[2], p.points[0]]); XCTAssertEqual(ringParts.second.shape, .oneWay)
        XCTAssertEqual(ringParts.first.meters + ringParts.second.meters, ring.meters, accuracy: 0.1); XCTAssertTrue(ringParts.second.gaps.isEmpty)

        let gentle = p.applying(.avoidSteep(true))
        XCTAssertTrue(gentle.avoidsSteep); XCTAssertEqual(gentle.gaps, [.init(from: p.points[0], to: p.points[1])], "only what came out of map data is looked for again")
        XCTAssertTrue(try JSONDecoder().decode(RoutePlan.self, from: JSONEncoder().encode(gentle)).avoidsSteep)
    }

    func testAFileBecomesAPlanWhosePartsCanBeMoved() throws {
        let raw = (0...400).map { i -> CoursePoint in
            let f = at(Double(i) * 20, 150 * sin(Double(i) / 20))
            return CoursePoint(lat: f.lat, lon: f.lon, elevationM: 100 + Double(i) / 4)
        }
        let p = try RoutePlan(file: raw, family: .cycling)
        XCTAssertTrue((7...13).contains(p.points.count), "\(p.points.count)")
        XCTAssertTrue(p.gaps.isEmpty); XCTAssertEqual(p.family, .cycling)
        XCTAssertEqual(p.meters, RouteMatch.length(raw.map { RouteFix(lat: $0.lat, lon: $0.lon) }), accuracy: 60)
        XCTAssertEqual(try XCTUnwrap(p.climb), 100, accuracy: 8)
        XCTAssertEqual(p.applying(.family(.running)).gaps, [], "the line of a file stays whatever the sport")
        XCTAssertEqual(p.applying(.move(3, to: at(2_500, 900))).gaps.count, 2)
        XCTAssertThrowsError(try RoutePlan(file: [CoursePoint(lat: 50, lon: 8)], family: .running))
    }

    // MARK: Files and private places

    func testAFileLeavesOutThePrivatePlaceAndBeginsANewPart() throws {
        var random = SystemRandomNumberGenerator()
        let home = try XCTUnwrap(PrivacyPlace(id: "h", name: "", lat: at(0, 0).lat, lon: at(0, 0).lon, radiusM: 500, using: &random))
        // From the door, away, past it again and away.
        let way = stride(from: 0.0, through: 2_000, by: 50).map { at($0, 0) } + stride(from: 2_000.0, through: -2_000, by: -50).map { at($0, 20) }
        let kept = RoutePrivacy.kept(way, places: [home])
        XCTAssertFalse(kept.points.isEmpty)
        for i in kept.points { XCTAssertGreaterThan(RouteMatch.length([way[i], at(0, 0)]), 400) }
        XCTAssertEqual(kept.starts.count, 1)
        XCTAssertLessThan(way[kept.points[kept.starts[0]]].lat, 50)
        // Nothing marked: every point, and only the parts there were.
        let all = RoutePrivacy.kept(way, starts: [0, 10], places: [])
        XCTAssertEqual(all.points, Array(way.indices)); XCTAssertEqual(all.starts, [10])
        // Two points that jump over the place are not joined through it.
        let jump = RoutePrivacy.kept([at(-1_500, 0), at(1_500, 0)], places: [home])
        XCTAssertEqual(jump.points, [0, 1]); XCTAssertEqual(jump.starts, [1])
        XCTAssertTrue(RoutePrivacy.kept([at(0, 0), at(50, 0)], places: [home]).points.isEmpty)
    }
}
