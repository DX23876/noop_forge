import XCTest
@testable import StrandTraining

/// The wearer's own ways for the session of the day, on made-up ways.
final class OwnRoutesTests: XCTestCase {
    private let home = RouteFix(lat: 48, lon: 11)
    private let today = "2026-06-30"

    private func move(_ f: RouteFix, _ x: Double, _ y: Double) -> RouteFix { RouteFix(lat: f.lat + y / 111_195, lon: f.lon + x / 74_404) }

    /// A round loop of `meters` that leaves home in a direction.
    private func loop(_ meters: Double, _ direction: Double, noise: Double = 0, backwards: Bool = false, turned: Int = 0, from: RouteFix? = nil) -> [RouteFix] {
        let r = meters / 2 / .pi, n = 400, a = direction * .pi / 180
        let c = move(from ?? home, r * sin(a), r * cos(a))
        var pts = (0..<n).map { i -> RouteFix in
            let t = a + .pi + 2 * .pi * Double(i + turned) / Double(n), e = r + noise * sin(Double(i) * 0.7)
            return move(c, e * sin(t), e * cos(t))
        }
        pts.append(pts[0])
        return backwards ? pts.reversed() : pts
    }

    private var made = 0
    private func past(_ line: [RouteFix], day: String, speed: Double = 3, climb: Double? = nil) -> OwnRoutes.Past {
        made += 1
        let track = RouteTrack(line: line)!
        let ts = StudioDay.days(from: "2020-01-01", to: day)! * 86_400 + made
        return OwnRoutes.Past(id: "s\(made)", day: day, startTs: ts, track: track, seconds: track.meters / speed, climbM: climb)
    }

    private func way(_ kind: SessionWay.Kind, km: Double, _ family: PlannedDay.Family = .running) -> SessionWay {
        SessionWay(kind, family, meters: km * 1_000, easyMetersPerSecond: family == .running ? 3 : 7)!
    }

    /// A straight way east with a point every 50 m.
    private func road(_ meters: Double, north: Double = 0) -> [RouteFix] { stride(from: 0.0, through: meters, by: 50).map { move(home, $0, north) } }

    func testTheBeginningOfALongerWayThereAndBack() throws {
        let long = past(road(9_000), day: "2026-05-01"), round = past(loop(20_000, 180), day: "2026-05-02"), short = past(loop(7_000, 90), day: "2026-05-03")
        let folded = past(road(2_500) + road(2_500).reversed().dropFirst() + road(12_000, north: 400), day: "2026-05-04")
        let t = OwnRoutes.turned(way(.easy, km: 12), past: [long, long, round, short, folded], near: home)
        XCTAssertEqual(t.map(\.sessionId), [long.id, round.id], "a loop shorter than the wish leads home sooner, and a way that folds back is left out")
        for x in t {
            XCTAssertEqual(x.distanceM, 12_000); XCTAssertEqual(x.turnsAtM, 6_000)
            XCTAssertEqual(RouteMatch.length(x.line), 12_000, accuracy: 60); XCTAssertEqual(x.line.first, x.line.last)
            XCTAssertNotNil(RouteToFollow(x.line))
        }
        XCTAssertEqual(try XCTUnwrap(t.first?.seconds), 4_000, accuracy: 400)
        XCTAssertTrue(OwnRoutes.turned(way(.easy, km: 12), past: [long], near: move(home, 0, 20_000)).isEmpty, "far from here")
        XCTAssertTrue(OwnRoutes.turned(way(.easy, km: 12), past: [long], near: home, count: 0).isEmpty)
        let hole = OwnRoutes.Past(id: "h", day: "2026-05-01", startTs: 1, track: RouteTrack(fixes: road(9_000), times: [], breaks: [40]), seconds: nil, climbM: nil)
        XCTAssertTrue(OwnRoutes.turned(way(.easy, km: 12), past: [hole], near: home).isEmpty, "nobody knows the way through a gap")
    }

    func testHowMuchOfALineIsKnown() throws {
        let half = past(road(3_000), day: "2026-05-01"), other = past(road(6_000, north: 5_000), day: "2026-05-01")
        XCTAssertNil(OwnRoutes.known(road(6_000), past: []))
        XCTAssertEqual(try XCTUnwrap(OwnRoutes.known(road(6_000), past: [half, other])), 0.5, accuracy: 0.05)
        XCTAssertEqual(OwnRoutes.known(road(6_000, north: 1_000), past: [half, other]), 0)
        XCTAssertEqual(OwnRoutes.known(road(3_000).reversed(), past: [half]), 1)
        let two = past(Array(road(6_000)[60...]), day: "2026-05-02")
        XCTAssertEqual(try XCTUnwrap(OwnRoutes.known(road(6_000), past: [half, two])), 1, accuracy: 0.03, "two ways together")
    }

    func testTheSameLoopIsOneWayAlsoBackwardsAndFromAnotherDoor() {
        let all = [past(loop(10_000, 0), day: "2026-05-01", climb: 40), past(loop(10_000, 0, noise: 8), day: "2026-05-10", climb: 50), past(loop(10_000, 0, backwards: true), day: "2026-05-20"),
                   past(loop(10_000, 0, turned: 60), day: "2026-05-30", climb: 60), past(loop(10_000, 180), day: "2026-06-01")]
        let r = OwnRoutes.suggest(way(.easy, km: 10), past: all, today: today)
        XCTAssertEqual(r.ways, 2)
        XCTAssertEqual(r.suggestions.map(\.times).sorted(), [1, 4])
        let known = r.suggestions.first { $0.times == 4 }
        XCTAssertEqual(known?.climbM, 50); XCTAssertEqual(known?.lastDay, "2026-05-30"); XCTAssertEqual(known?.isLoop, true)
        XCTAssertNil(r.missing)
        XCTAssertNil(known?.awayM, "no position was given")
    }

    func testVarietyComesFirstAndNeverMoreThanThree() {
        var all = [past(loop(10_000, 90), day: "2026-03-01")]
        for d in 1...8 { all.append(past(loop(10_000, 0), day: "2026-06-\(20 + d)")) }
        for (i, a) in [180.0, 270, 225].enumerated() { all.append(past(loop(10_300, a), day: "2026-05-0\(i + 1)")) }
        let r = OwnRoutes.suggest(way(.easy, km: 10), past: all, today: today)
        XCTAssertEqual(r.suggestions.count, 3)
        XCTAssertFalse(r.suggestions.contains { $0.times == 8 }, "the loop of every day waits")
        XCTAssertEqual(r.suggestions.first?.lastDay, "2026-03-01")
    }

    func testLengthClimbAndKind() {
        let flat = past(loop(10_000, 0), day: "2026-05-01", climb: 30), hilly = past(loop(10_000, 180), day: "2026-05-02", climb: 260), unknown = past(loop(10_000, 90), day: "2026-05-03")
        let all = [flat, hilly, unknown]
        func ids(_ k: SessionWay.Kind, _ km: Double = 10) -> [String] { OwnRoutes.suggest(way(k, km: km), past: all, today: today).suggestions.map(\.sessionId) }
        XCTAssertEqual(ids(.intervals), [flat.id, unknown.id])
        XCTAssertEqual(ids(.steady), [flat.id, unknown.id])
        XCTAssertEqual(ids(.hills), [hilly.id], "hills are promised only where they were measured")
        XCTAssertEqual(Set(ids(.long)), Set(all.map(\.id)))
        XCTAssertEqual(ids(.long, 12), [])
        let none = OwnRoutes.suggest(way(.long, km: 16), past: all, today: today)
        XCTAssertEqual(none.missing, .noneThisLong); XCTAssertEqual(none.nearestM ?? 0, 10_000, accuracy: 100)
        XCTAssertEqual(OwnRoutes.suggest(way(.steady, km: 10), past: [hilly], today: today).missing, .tooHilly)
        XCTAssertEqual(OwnRoutes.suggest(way(.hills, km: 10), past: [flat, unknown], today: today).missing, .noHills)
    }

    func testWhereTheWearerIs() {
        let away = move(home, 60_000, 0)
        let all = [past(loop(10_000, 0), day: "2026-05-01"), past(loop(10_000, 180), day: "2026-05-02"), past(loop(10_000, 0, from: away), day: "2026-06-29")]
        XCTAssertEqual(Set(OwnRoutes.suggest(way(.easy, km: 10), past: all, today: today).suggestions.map(\.sessionId)), Set(all.prefix(2).map(\.id)), "home without a position")
        let there = OwnRoutes.suggest(way(.easy, km: 10), past: all, near: move(away, 500, 0), today: today)
        XCTAssertEqual(there.suggestions.map(\.sessionId), [all[2].id]); XCTAssertEqual(there.suggestions[0].awayM ?? 0, 500, accuracy: 30)
        XCTAssertEqual(OwnRoutes.suggest(way(.easy, km: 10), past: all, near: move(home, 0, 30_000), today: today).missing, .noneNear)
        XCTAssertEqual(OwnRoutes.suggest(way(.easy, km: 10), past: [], today: today).missing, .noRoutes)
    }

    func testTheTimeIsARangeFromTheWearersOwnPace() throws {
        let all = (0..<6).map { past(loop(10_000, Double($0) * 60), day: "2026-05-0\($0 + 1)", speed: 2.8 + Double($0) * 0.1) }
        let r = OwnRoutes.suggest(way(.easy, km: 10), past: all, today: today)
        let s = try XCTUnwrap(r.suggestions.first), low = try XCTUnwrap(s.fromSeconds), high = try XCTUnwrap(s.toSeconds)
        XCTAssertLessThan(low, 10_000 / 3); XCTAssertGreaterThan(high, 10_000 / 3)
        XCTAssertLessThan(high - low, 900); XCTAssertEqual(low.truncatingRemainder(dividingBy: 60), 0)
        XCTAssertNil(OwnRoutes.suggest(SessionWay(.easy, .running, meters: 10_000)!, past: all, today: today).suggestions[0].fromSeconds, "no pace, no time")
        XCTAssertEqual(OwnRoutes.suggest(SessionWay(.easy, .running, seconds: 3_600)!, past: all, today: today).missing, .noPace)
    }

    func testAnEasyDayIsNotPlannedAtRacePace() throws {
        // Three races and two easy runs.
        let fast = (0..<5).map { past(loop(10_000, Double($0) * 70), day: "2026-05-0\($0 + 1)", speed: $0 < 3 ? 4 : 3) }
        let board = BestTimes.Board(distanceM: 10_000, places: [.init(place: 1, sessionId: "x", day: "2026-05-01", seconds: 2_500, startTs: 1)], sessions: 1)
        XCTAssertEqual(try XCTUnwrap(OwnRoutes.easySpeed(fast, best: [board], family: .running)), 3.4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(OwnRoutes.easySpeed(fast, best: [board], family: .cycling)), 4, accuracy: 0.05)
        XCTAssertNil(OwnRoutes.easySpeed([], family: .running))
        let same = (0..<5).map { past(loop(10_000, Double($0) * 70), day: "2026-05-0\($0 + 1)", speed: 3) }
        let own = BestTimes.Board(distanceM: 10_000, places: [.init(place: 1, sessionId: "x", day: "2026-05-01", seconds: 3_333, startTs: 1)], sessions: 1)
        XCTAssertEqual(try XCTUnwrap(OwnRoutes.easySpeed(same, best: [own], family: .running)), 3, accuracy: 0.01, "an easy run as the best time makes nobody slower")
    }

    func testARideOfTheDay() {
        let all = [past(loop(60_000, 0), day: "2026-05-01", speed: 7, climb: 500), past(loop(62_000, 120), day: "2026-05-08", speed: 7, climb: 200), past(loop(25_000, 200), day: "2026-05-09", speed: 7)]
        let r = OwnRoutes.suggest(way(.long, km: 60, .cycling), past: all, today: today)
        XCTAssertEqual(r.suggestions.count, 2)
    }

    func testWhatASessionAsksFor() throws {
        func session(_ steps: [StudioStep], family: PlannedDay.Family = .running, effort: StudioEffort = .easy, reasons: [StudioReason] = []) -> StudioSession {
            StudioSession(family: family, effort: effort, title: "", weekday: .monday, minutes: 60, content: .endurance(StudioEndurance(steps: steps)), reasons: reasons)
        }
        let easy = session([StudioStep(role: .steady, length: .seconds(3_600), target: .effort(.easy))])
        XCTAssertEqual(try XCTUnwrap(SessionWay(easy, easyMetersPerSecond: 3)?.meters), 10_800, accuracy: 1)
        XCTAssertNil(try XCTUnwrap(SessionWay(easy)).meters); XCTAssertEqual(SessionWay(easy)?.seconds, 3_600)
        let far = session([StudioStep(role: .steady, length: .meters(20_000), target: .effort(.easy))], reasons: [.keyLongSession])
        XCTAssertEqual(SessionWay(far)?.meters, 20_000); XCTAssertEqual(SessionWay(far)?.kind, .long); XCTAssertNil(try XCTUnwrap(SessionWay(far)).seconds)
        let reps = StudioStep(role: .work, length: .seconds(0), children: [StudioStep(role: .work, length: .seconds(180), target: .effort(.hard)),
                                                                         StudioStep(role: .recover, length: .seconds(120), target: .effort(.recovery))], repeats: 6)
        XCTAssertEqual(SessionWay(session([reps]), easyMetersPerSecond: 3)?.kind, .intervals)
        XCTAssertNil(SessionWay(session([reps], family: .swimming)))
        XCTAssertNil(SessionWay(session([StudioStep(role: .steady, length: .seconds(3_600), cue: StudioCue.treadmill)])))
        XCTAssertNil(SessionWay(session([StudioStep(role: .steady, length: .seconds(3_600))], reasons: [.raceDay])))
        XCTAssertNil(SessionWay(.easy, .running)); XCTAssertNil(SessionWay(.easy, .rowing, meters: 5_000))
        XCTAssertEqual(try XCTUnwrap(SessionWay(.easy, .cycling, seconds: 7_200, easyMetersPerSecond: 7)?.meters), 50_400, accuracy: 1)
    }

    func testTenYearsOfWaysAreQuick() {
        let ways = (0..<40).map { loop(6_000 + Double($0 % 8) * 1_500, Double($0) * 9) }
        let all = (0..<1_500).map { i in past(ways[i % 40], day: StudioDay.add("2016-07-01", i * 2)) }
        let start = Date()
        let r = OwnRoutes.suggest(way(.easy, km: 10), past: all, today: today)
        let took = Date().timeIntervalSince(start)
        print("own routes: \(r.ways) ways of 1500 sessions in \(took) s")
        XCTAssertLessThanOrEqual(r.ways, 40); XCTAssertLessThan(took, 20)
    }

    func testTheListOfAllWays() {
        let all = [past(loop(10_000, 0), day: "2026-05-01", climb: 40), past(loop(10_000, 0, backwards: true), day: "2026-05-20", climb: 60),
                   past(loop(5_000, 180), day: "2026-06-01"), past(loop(8_000, 90), day: "2026-04-01"), past(loop(300, 90), day: "2026-06-02")]
        let own = OwnRoutes.own(all, family: .running)
        XCTAssertEqual(own.map(\.times), [2, 1, 1], "the often used first, and nothing too short to be a way")
        XCTAssertEqual(own.map(\.lastDay), ["2026-05-20", "2026-06-01", "2026-04-01"])
        XCTAssertEqual(own[0].climbM, 60); XCTAssertNil(own[1].climbM); XCTAssertTrue(own.allSatisfy(\.isLoop))
        XCTAssertLessThan(own[0].line.count, 400); XCTAssertEqual(RouteMatch.length(own[0].line), 10_000, accuracy: 150)
        XCTAssertEqual(OwnRoutes.own([], family: .running), [])
    }

    func testTheMapOpensWhereMostWaysLie() {
        func way(_ line: [RouteFix], _ day: String) -> WayMap.Way { .init(family: .running, day: day, pieces: [line]) }
        let holiday = loop(8_000, 0, from: RouteFix(lat: 28.1, lon: -16.6))
        let map = WayMap.build((1...4).map { way(loop(10_000, Double($0) * 90), "2026-05-0\($0)") } + [way(holiday, "2026-06-01")])
        let all = map.bounds ?? [], usual = map.usualBounds ?? []
        XCTAssertLessThan(all[0], 29)
        XCTAssertGreaterThan(usual[0], 47.8); XCTAssertLessThan(usual[2], 48.2); XCTAssertGreaterThan(usual[1], 10.8); XCTAssertLessThan(usual[3], 11.2)
        XCTAssertNil(WayMap.build([]).usualBounds)
        let alone = WayMap.build([way(holiday, "2026-06-01")])
        XCTAssertEqual(alone.bounds?.count, 4)
        for (a, b) in zip(alone.usualBounds ?? [], alone.bounds ?? []) { XCTAssertEqual(a, b, accuracy: 0.0001) }
        XCTAssertEqual(alone.usualBounds?.count, 4)
    }
}
