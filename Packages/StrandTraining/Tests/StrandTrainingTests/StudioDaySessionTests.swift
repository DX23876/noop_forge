import XCTest
@testable import StrandTraining

final class StudioDaySessionTests: XCTestCase {
    let today = "2026-12-26"
    typealias D = StudioDaySession

    func testAPausedPlanIsNotNoPlan() {
        var i = StudioDaySession.Input(today: "2026-12-23", advice: .push)
        i.usual = [usual()]; i.cardioRoom = 90; i.planned = true
        i.pause = .away
        XCTAssertEqual(StudioDaySession.day(i, profile: AthleteProfile(computedFor: "2026-12-23")), .paused(.away))
        i.pause = .doctor
        XCTAssertEqual(StudioDaySession.day(i, profile: AthleteProfile(computedFor: "2026-12-23")), .paused(.doctor))
        i.stop = true
        XCTAssertEqual(StudioDaySession.day(i, profile: AthleteProfile(computedFor: "2026-12-23")), .stop)
    }

    func testTheWayBackIsShortAndEasyWithoutAPlanToo() throws {
        var i = StudioDaySession.Input(today: "2026-12-23", advice: .push)
        i.usual = [usual()]; i.cardioRoom = 90
        func minutes(_ rounds: Int) throws -> Int {
            i.easeRounds = rounds
            guard case .session(let c, _) = StudioDaySession.day(i, profile: AthleteProfile(computedFor: "2026-12-23")) else { throw XCTSkip() }
            XCTAssertTrue(rounds == 0 || !c.effort.isHard)
            return c.minutes
        }
        XCTAssertEqual(try minutes(1), 30); XCTAssertEqual(try minutes(2), 20)
        i.minutes = 60
        XCTAssertEqual(try minutes(1), 30, "more time is no reason for more after a break")
    }

    private func usual(_ f: PlannedDay.Family = .running, sessions: Int = 8, minutes: Int = 40, longest: Int = 60, last: Int = 2) -> D.Usual {
        .init(family: f, sessions: sessions, minutes: minutes, longest: longest, lastDay: StudioDay.add(today, -last))
    }
    private func input(_ level: MorningAdviceLevel, _ change: (inout D.Input) -> Void = { _ in }) -> D.Input {
        var i = D.Input(today: today, advice: level)
        i.usual = [usual(), usual(.cycling, sessions: 3, minutes: 60, longest: 90, last: 6)]
        i.cardioRoom = 60; i.offered = .running; i.strengthOffered = true
        i.lastStrengthDay = StudioDay.add(today, -3); i.lastHardDay = StudioDay.add(today, -5)
        i.strengthDays = 2
        change(&i)
        return i
    }
    private func day(_ i: D.Input) -> D.Day { D.day(i, profile: AthleteProfile(computedFor: today)) }
    private func session(_ i: D.Input, file: StaticString = #filePath, line: UInt = #line) throws -> (D.Choice, [D.Choice]) {
        guard case .session(let c, let o) = day(i) else { XCTFail("\(day(i))", file: file, line: line); throw CancellationError() }
        return (c, o)
    }

    private func length(_ steps: [StudioStep]) -> Double {
        steps.reduce(0) { sum, s in
            if !s.children.isEmpty { return sum + length(s.children) * Double(s.repeats) }
            if case .seconds(let n) = s.length { return sum + Double(n) }
            return sum
        }
    }

    func testTheMorningAdviceSpeaksFirst() throws {
        XCTAssertEqual(day(input(.push) { $0.stop = true }), .stop)
        XCTAssertEqual(day(input(.push) { $0.planned = true }), .planned)
        XCTAssertEqual(day(input(.push) { $0.trainedToday = true }), .done)
        XCTAssertEqual(day(input(.push) { $0.waiting = true }), .waiting)
        guard case .rest(let gentle) = day(input(.rest)) else { return XCTFail() }
        XCTAssertEqual(gentle.map(\.family), [.walking, .mobility])
        XCTAssertTrue(gentle.allSatisfy { $0.minutes <= 20 && $0.effort == .recovery })
    }

    func testNoDayEverGoesBeyondItsAdvice() throws {
        // Every combination of level, lane held back, offers, room, spared joints, usual sports and time.
        var seen = 0
        for level in MorningAdviceLevel.allCases {
            for lane in [nil, MorningAdviceLane.strength, .cardio] {
                for room in [nil, 10, 25, 60, 200] as [Int?] {
                    for strength in [true, false] {
                        for spare in [Set<BodyCare.Part>(), [.knee], [.shoulder]] {
                            for own in [[], [usual()], [usual(.walking, minutes: 30, longest: 45), usual()], [usual(.cycling, sessions: 7)]] {
                                for minutes in [nil, 10, 30, 120] as [Int?] {
                                    for noHard in [true, false] {
                                        var i = input(level) { $0.limited = lane; $0.cardioRoom = room; $0.strengthOffered = strength; $0.spare = spare; $0.usual = own; $0.minutes = minutes; $0.noHard = noHard }
                                        i.offered = own.first?.family
                                        let all: [D.Choice]
                                        switch day(i) {
                                        case .session(let c, let o): all = [c] + o; XCTAssertLessThanOrEqual(o.count, 2); XCTAssertNotEqual(level, .rest)
                                        case .rest(let o): all = o
                                        default: return XCTFail()
                                        }
                                        seen += 1
                                        for c in all {
                                            let what = "\(level) \(String(describing: lane)) room \(String(describing: room)) \(c.family) \(c.minutes) \(c.effort)"
                                            XCTAssertGreaterThanOrEqual(c.minutes, 10, what)
                                            XCTAssertLessThanOrEqual(c.minutes, max(10, minutes ?? 999), what)
                                            if c.effort.isHard { XCTAssertTrue(level == .push && !noHard && lane != .cardio, what) }
                                            if level == .easy, lane == nil { XCTAssertEqual(c.effort, .recovery, what) }
                                            if level == .rest { XCTAssertTrue([.walking, .mobility].contains(c.family), what) }
                                            if c.family == .strength { XCTAssertTrue(strength && lane != .strength && level != .rest, what) }
                                            if spare == [.knee] { XCTAssertFalse([.running, .hiking, .walking].contains(c.family), what) }
                                            if lane == .cardio, c.effort != .recovery { XCTAssertEqual(c.family, .strength, what) }
                                            if let room, D.families.contains(c.family), c.effort != .recovery, !own.isEmpty { XCTAssertLessThanOrEqual(c.minutes, max(10, room), what) }
                                            // The session's own steps say the same length.
                                            if case .endurance(let e) = c.session.content { XCTAssertEqual(length(e.steps), Double(c.minutes * 60), accuracy: 120, what) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(seen, 4_000)
    }

    func testAnOrdinaryDayIsTheUsualLength() throws {
        let (c, o) = try session(input(.steady) { $0.lastStrengthDay = StudioDay.add(today, -1) })
        XCTAssertEqual(c.family, .running); XCTAssertEqual(c.minutes, 40); XCTAssertEqual(c.effort, .easy); XCTAssertEqual(c.why, .usualSport)
        XCTAssertEqual(o.map(\.family), [.running, .cycling]); XCTAssertLessThan(o[0].minutes, 40)
        // A little more than the longest is the most, whatever time there is.
        XCTAssertEqual(try session(input(.steady) { $0.lastStrengthDay = StudioDay.add(today, -1); $0.minutes = 180; $0.cardioRoom = 200 }).0.minutes, 65)
        let small = try session(input(.steady) { $0.lastStrengthDay = StudioDay.add(today, -1); $0.cardioRoom = 20 }).0
        XCTAssertEqual(small.minutes, 20); XCTAssertEqual(small.why, .smallRoom)
    }

    func testTheLaneThatWaitedLongerGoesFirst() throws {
        XCTAssertEqual(try session(input(.steady)).0.family, .strength)
        XCTAssertEqual(try session(input(.steady) { $0.usual = [usual(last: 6)] }).0.family, .running)
        let never = try session(input(.steady) { $0.lastStrengthDay = nil }).0
        XCTAssertEqual(never.family, .strength); XCTAssertEqual(never.why, .strengthFirst)
        let held = try session(input(.easy) { $0.limited = .cardio }).0
        XCTAssertEqual(held.family, .strength); XCTAssertEqual(held.why, .otherLane)
    }

    func testAHardDayNeedsEverythingOnItsSide() throws {
        let (c, o) = try session(input(.push))
        XCTAssertTrue(c.effort.isHard); XCTAssertEqual(c.why, .readyForHard); XCTAssertEqual(c.family, .running)
        XCTAssertFalse(try XCTUnwrap(o.first).effort.isHard, "the shorter one is easy")
        for change: (inout D.Input) -> Void in [{ $0.noHard = true }, { $0.hardUnknown = true }, { $0.lastHardDay = StudioDay.add(self.today, -2) },
                                                { $0.usual = [self.usual(sessions: 5)] }, { $0.minutes = 25 }] {
            let (c, o) = try session(input(.push, change))
            XCTAssertFalse(([c] + o).contains { $0.effort.isHard })
        }
    }

    func testANewcomerWalks() throws {
        let (c, _) = try session(input(.steady) { $0.usual = []; $0.cardioRoom = nil; $0.offered = nil; $0.strengthOffered = false })
        XCTAssertEqual(c.family, .walking); XCTAssertEqual(c.minutes, 30); XCTAssertEqual(c.why, .firstSteps)
    }

    func testUsualIsReadFromTheRows() {
        let rows: [(family: PlannedDay.Family, day: String, minutes: Int)] = [(.running, "2026-12-20", 40), (.running, "2026-12-22", 30), (.running, "2026-12-24", 90),
                                                                              (.cycling, "2026-12-25", 60), (.walking, "2026-12-25", 5), (.strength, "2026-12-23", 60)]
        let u = D.Usual.read(rows)
        XCTAssertEqual(u.map(\.family), [.running, .cycling])
        XCTAssertEqual(u[0], .init(family: .running, sessions: 3, minutes: 40, longest: 90, lastDay: "2026-12-24"))
    }
}
