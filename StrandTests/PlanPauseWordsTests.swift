import XCTest
import StrandCore
import StrandTraining
@testable import Strand

/// What a pause says and what it does to the wearer's own status. Both phones run this code.
final class PlanPauseWordsTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    /// 2026-12-09, noon.
    private let now = Date(timeIntervalSince1970: 1_796_817_600)
    private let active = ActivityStatus(state: .active, validUntil: nil, setAt: Date(timeIntervalSince1970: 0))

    private func state(_ pause: PlanPause, today: String = "2026-12-09") throws -> PlanPauseBook.State {
        let run = StudioSession(id: "a", family: .running, effort: .easy, title: "Easy run", weekday: .monday, minutes: 40,
                                content: .endurance(StudioEndurance(steps: [StudioStep(id: "m", role: .steady, length: .seconds(2_400))])))
        let plan = StudioPlan(id: "P", title: "T", goals: StudioGoalStack([]), availability: StudioAvailability(days: [.init(weekday: .monday, minutes: 60)]), setup: StudioSetup(),
                              startDay: "2026-12-07", phases: [StudioPhase(kind: .base, weeks: 8, template: [run])], createdAt: 1)
        return PlanPauseBook.state(pause, plan: plan, today: today)
    }

    func testANewPauseSetsTheStatusAndItsEndTakesItBack() throws {
        let ill = try state(PlanPause(id: "x", reason: .ill, from: "2026-12-08", back: "2026-12-12"))
        let sick = try XCTUnwrap(ActivityStatus.following(ill, changed: true, from: active, now: now, calendar: utc))
        XCTAssertEqual(sick.state, .sick)
        XCTAssertEqual(sick.validUntil, utc.date(from: DateComponents(year: 2026, month: 12, day: 12)))
        XCTAssertNil(ActivityStatus.following(ill, changed: true, from: sick, now: now, calendar: utc), "already said")
        XCTAssertEqual(ActivityStatus.following(nil, changed: true, from: sick, now: now, calendar: utc)?.state, .active)
    }

    /// Only reading a pause never replaces what somebody set by hand.
    func testReadingKeepsAStatusSetByHand() throws {
        let ill = try state(PlanPause(id: "x", reason: .ill, from: "2026-12-08"))
        let injured = ActivityStatus(state: .injured, validUntil: nil, setAt: now)
        XCTAssertNil(ActivityStatus.following(ill, changed: false, from: injured, now: now, calendar: utc))
        XCTAssertNil(ActivityStatus.following(nil, changed: false, from: injured, now: now, calendar: utc))
        XCTAssertEqual(ActivityStatus.following(ill, changed: false, from: active, now: now, calendar: utc)?.state, .sick)
    }

    func testAPauseThatBeginsLaterSaysNothingAboutToday() throws {
        let later = try state(PlanPause(id: "x", reason: .travelling, from: "2026-12-14", back: "2026-12-18"))
        XCTAssertEqual(later.phase, .planned)
        XCTAssertNil(ActivityStatus.following(later, changed: true, from: active, now: now, calendar: utc))
    }

    /// With fever or chest complaints the doctor's sentence stands alone and no day to come back is named.
    func testTheDoctorsSentenceStandsAlone() throws {
        let doctor = try state(PlanPause(id: "x", reason: .ill, from: "2026-12-08", back: "2026-12-12", seeDoctor: true))
        XCTAssertEqual(PlanPauseWords.follows(doctor), [PlanPauseText.doctor.words])
        XCTAssertNil(PlanPauseWords.note(doctor))
    }
}
