import XCTest
@testable import StrandTraining

/// Turns read from a line, the race against an earlier time, and the ways back before the end.
final class RouteGuideTests: XCTestCase {
    private typealias F = RouteFollowerTests
    private func route(_ corners: [(Double, Double)]) throws -> RouteToFollow { try XCTUnwrap(RouteToFollow(F.line(corners))) }

    /// A position every second at a speed, along corners, without noise.
    private func run(_ corners: [(Double, Double)], speed: Double, from ts: Double = 1_000_000, segment: Int? = nil) -> [TimedFix] {
        var out: [TimedFix] = [], t = ts
        for (a, b) in zip(corners, corners.dropFirst()) {
            let d = hypot(b.0 - a.0, b.1 - a.1), n = max(1, Int(d / speed))
            for i in 0..<n {
                let k = Double(i) / Double(n), f = F.at(a.0 + (b.0 - a.0) * k, a.1 + (b.1 - a.1) * k)
                out.append(TimedFix(lat: f.lat, lon: f.lon, ts: t, accuracyM: 5, segment: segment))
                t += 1
            }
        }
        let end = F.at(corners[corners.count - 1].0, corners[corners.count - 1].1)
        return out + [TimedFix(lat: end.lat, lon: end.lon, ts: t, accuracyM: 5, segment: segment)]
    }
    private let square: [(Double, Double)] = [(0, 0), (600, 0), (600, 500), (0, 500), (0, 0)]

    // MARK: Turns

    func testTheCornersOfARouteAreItsTurns() throws {
        let left = try route(square).turns
        XCTAssertEqual(left.map(\.kind), [.left, .left, .left])
        for (t, at) in zip(left, [600.0, 1_100, 1_700]) { XCTAssertEqual(t.atM, at, accuracy: 12) }
        XCTAssertEqual(try route(square.reversed()).turns.map(\.kind), [.right, .right, .right])
        XCTAssertEqual(try route([(0, 0), (500, 0), (200, 200)]).turns.map(\.kind), [.sharpLeft])
        XCTAssertEqual(try route([(0, 0), (500, 0), (0, 0)]).turns.map(\.kind), [.around])
    }

    func testABendAndACurveAreNoTurns() throws {
        XCTAssertTrue(try route([(0, 0), (500, 0), (950, 220)]).turns.isEmpty, "a road that bends a little")
        // Half a circle of 60 m, as at the end of a lake.
        let arc = (0...36).map { i -> (Double, Double) in let a = Double(i) / 36 * .pi; return (500 + 60 * sin(a), 60 - 60 * cos(a)) }
        XCTAssertTrue(try route([(0, 0)] + arc + [(0, 120)]).turns.isEmpty)
        XCTAssertTrue(try route([(0, 0), (1_500, 0)]).turns.isEmpty)
    }

    func testEachTurnIsSaidOnceAndEarlyEnough() throws {
        var g = RouteGuide(try route(square)), calls: [RouteTurnCaller.Call] = []
        for f in run(square, speed: 3) { for n in g.step(f) { if case .turn(let c) = n { calls.append(c) } } }
        XCTAssertEqual(calls.map(\.turn.kind), [.left, .left, .left])
        for c in calls { XCTAssertTrue((25...50).contains(c.inM), "\(c.inM)") }
        XCTAssertNil(g.next, "nothing comes after the end")
        // A ride hears of it earlier.
        var r = RouteGuide(try route(square)), far: [Double] = []
        for f in run(square, speed: 9) { for n in r.step(f) { if case .turn(let c) = n { far.append(c.inM) } } }
        XCTAssertEqual(far.count, 3)
        XCTAssertGreaterThan(far.min() ?? 0, 90)
    }

    func testANoisyRunHearsNoTurnTwice() throws {
        for seed in 1...20 {
            var g = RouteGuide(try route(square)), said = 0
            for f in F.run(square, seed: UInt64(seed)) { for n in g.step(f) { if case .turn = n { said += 1 } } }
            XCTAssertLessThanOrEqual(said, 4); XCTAssertGreaterThanOrEqual(said, 3)
        }
    }

    // MARK: The race

    private func ghost(_ speed: Double, _ corners: [(Double, Double)]? = nil, on r: RouteToFollow, id: String = "a") throws -> RouteGhost? {
        let track = try XCTUnwrap(RouteTrack(run(corners ?? square, speed: speed), family: .running))
        return RouteGhost(track, on: r, id: id, day: "2026-05-0\(id == "a" ? 1 : 2)")
    }

    func testAnEarlierTimeIsRacedPlaceByPlace() throws {
        let r = try route(square), before = try XCTUnwrap(try ghost(3, on: r))
        XCTAssertEqual(before.totalS, 2_200 / 3, accuracy: 25)
        var g = RouteGuide(r, ghost: before), told: [(Double, Bool)] = []
        for f in run(square, speed: 3.3) { for n in g.step(f) { if case .race(let a, let end) = n { told.append((a, end)) } } }
        XCTAssertEqual(told.map(\.1), [false, false, false, true])
        XCTAssertTrue(zip(told, told.dropFirst()).allSatisfy { $0.0 < $1.0 + 4 }, "the lead grows")
        XCTAssertEqual(told[3].0, 2_200 / 3 - 2_200 / 3.3, accuracy: 12)
        // The same pace is level.
        var same = RouteGuide(r, ghost: before)
        for f in run(square, speed: 3) { _ = same.step(f) }
        XCTAssertEqual(try XCTUnwrap(same.race?.aheadS), 0, accuracy: 6)
    }

    func testTheEarlierTimeMayComeLate() throws {
        let r = try route(square), before = try XCTUnwrap(try ghost(3, on: r)), fixes = run(square, speed: 3.3)
        var early = RouteGuide(r, ghost: before), late = RouteGuide(r)
        for f in fixes.prefix(400) { _ = early.step(f); _ = late.step(f) }
        late.begin(before)
        XCTAssertEqual(try XCTUnwrap(late.race?.aheadS), try XCTUnwrap(early.race?.aheadS), accuracy: 3)
    }

    func testAPauseCountsForNeither() throws {
        let r = try route(square), whole = run(square, speed: 3)
        let cut = 300, paused = whole.prefix(cut).map { TimedFix(lat: $0.lat, lon: $0.lon, ts: $0.ts, accuracyM: 5, segment: 0) }
            + whole.dropFirst(cut).map { TimedFix(lat: $0.lat, lon: $0.lon, ts: $0.ts + 600, accuracyM: 5, segment: 1) }
        let before = try XCTUnwrap(try ghost(3, on: r))
        var g = RouteGuide(r, ghost: before)
        for f in paused { _ = g.step(f) }
        XCTAssertEqual(try XCTUnwrap(g.race?.aheadS), 0, accuracy: 10)
    }

    func testOnlyTheWholeRouteInThisDirectionCounts() throws {
        let r = try route(square)
        XCTAssertNil(try ghost(3, square.reversed(), on: r))
        XCTAssertNil(try ghost(3, [(0, 0), (600, 0), (600, 500)], on: r))
        XCTAssertNil(RouteGhost(try XCTUnwrap(RouteTrack(line: F.line(square))), on: r, id: "a", day: "2026-05-01"), "no times")
        let slow = try XCTUnwrap(RouteTrack(run(square, speed: 2.8), family: .running)), fast = try XCTUnwrap(RouteTrack(run(square, speed: 3.4), family: .running))
        let back = try XCTUnwrap(RouteTrack(run(square.reversed(), speed: 5), family: .running))
        XCTAssertEqual(RouteGhost.best(on: r, of: [("slow", "2026-05-01", slow), ("back", "2026-05-02", back), ("fast", "2026-05-03", fast)])?.id, "fast")
    }

    func testAShortCutEndsTheRace() throws {
        let r = try route(square), before = try XCTUnwrap(try ghost(3, on: r))
        var g = RouteGuide(r, ghost: before)
        // Leaves out the far side.
        for f in run([(0, 0), (300, 0), (300, 500), (0, 500), (0, 0)], speed: 3) { _ = g.step(f) }
        XCTAssertEqual(g.race?.isOver, true); XCTAssertNil(g.race?.aheadS)
    }

    // MARK: Back

    func testTheWaysBackAreShorterThanGoingOn() throws {
        let r = try route(square), here = F.at(600, 100)
        let back = RouteReturn.options(r, doneM: 700, here: here, path: [here, F.at(0, 0)]).ways
        XCTAssertEqual(back.map(\.kind), [.path, .sameWay])
        XCTAssertEqual(back[1].meters, 700, accuracy: 5); XCTAssertEqual(back[1].line.last, r.fixes.first)
        XCTAssertEqual(RouteReturn.options(r, doneM: 1_900, here: F.at(0, 300)), .init(ways: [], nothing: .goingOnIsShorter), "the end is close")
        // An eight: the route comes past its middle again.
        let eight = try route([(0, 0), (500, 0), (500, 400), (1_300, 400), (1_300, -400), (500, -400), (500, 0), (0, 10)])
        let cut = try XCTUnwrap(RouteReturn.options(eight, doneM: 500, here: F.at(500, 0)).ways.first { $0.kind == .cut })
        XCTAssertEqual(cut.meters, 500, accuracy: 30)
        // One way: turning round is offered however far it is.
        XCTAssertEqual(RouteReturn.options(try route([(0, 0), (2_000, 0)]), doneM: 1_500, here: F.at(1_500, 0)).ways.map(\.kind), [.sameWay])
    }

    func testTheStartRightBehindIsNeverBeyondTheEnd() throws {
        let r = try route(square), oneWay = try route([(0, 0), (2_000, 0)])
        for doneM in [0.0, 60, 190] {
            XCTAssertEqual(RouteReturn.options(r, doneM: doneM, here: F.at(doneM, 0)).nothing, .startIsNear)
            XCTAssertEqual(RouteReturn.options(oneWay, doneM: doneM, here: F.at(doneM, 0)).nothing, .startIsNear)
        }
        // Half way round a loop turning back saves little; on a one-way route going on never leads back.
        XCTAssertEqual(RouteReturn.options(r, doneM: 1_000, here: F.at(600, 400)).nothing, .goingOnIsAboutAsShort)
        for doneM in stride(from: 0.0, through: 2_000, by: 50) {
            let a = RouteReturn.options(oneWay, doneM: doneM, here: F.at(doneM, 0))
            XCTAssertEqual(a.ways.isEmpty, a.nothing != nil); XCTAssertNotEqual(a.nothing, .goingOnIsShorter); XCTAssertNotEqual(a.nothing, .goingOnIsAboutAsShort)
        }
    }

    func testJoiningLateIsNoTimeForTheRoute() throws {
        let line: [(Double, Double)] = [(0, 0), (2_000, 0)], r = try route(line), before = try XCTUnwrap(try ghost(3, line, on: r))
        func finals(from: Double) -> [Bool] {
            var g = RouteGuide(r, ghost: before), out: [Bool] = []
            for f in run([(from, 0), (2_000, 0)], speed: 4) { for n in g.step(f) { if case .race(let a, let end) = n { XCTAssertGreaterThan(a, 0); out.append(end) } } }
            return out
        }
        XCTAssertEqual(finals(from: 0).last, true)
        let late = finals(from: 1_600)
        XCTAssertFalse(late.isEmpty, "the lead over the rest is still said"); XCTAssertFalse(late.contains(true))
    }
}
