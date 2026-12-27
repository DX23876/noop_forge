import XCTest
@testable import StrandCore

/// Start and finish with the strap: every order of taps a wearer can produce, and what the strap answers.
final class StrapWorkoutTapTests: XCTestCase {
    private typealias Tap = StrapWorkoutTap
    private let t0 = 1_766_000_000.0

    private func stop(_ at: Double, paused: Double? = nil, wasPaused: Bool = false) -> Tap.PendingStop {
        .init(workoutStart: t0, tappedAt: at, pausedAt: paused ?? at, wasPaused: wasPaused)
    }

    func testATapStartsAndTheNextOneFinishes() {
        XCTAssertEqual(Tap.answer(.init(running: false), now: t0), .start)
        XCTAssertEqual(Tap.answer(.init(running: true, startedByTapAt: t0), now: t0 + 1_800), .finish)
        XCTAssertEqual(Tap.answer(.init(running: true), now: t0 + 3), .finish,
                       "a workout started on the phone is finished, never taken back")
    }

    func testAMistakenStartOrFinishIsTakenBackWithinTenSeconds() {
        XCTAssertEqual(Tap.answer(.init(running: true, startedByTapAt: t0), now: t0 + 9.9), .takeBackStart)
        XCTAssertEqual(Tap.answer(.init(running: true, startedByTapAt: t0), now: t0 + 10), .finish)
        let held = Tap.Situation(running: true, startedByTapAt: t0, pendingStop: stop(t0 + 600))
        XCTAssertEqual(Tap.answer(held, now: t0 + 605), .goOn)
        XCTAssertEqual(Tap.answer(held, now: t0 + 611), .nothing, "past its time it is settled, not finished twice")
        XCTAssertEqual(Tap.answer(held, now: t0 + 500), .goOn, "a clock set back must not end the workout")
    }

    func testNothingHappensWhileSomethingElseHasTheStrap() {
        for running in [true, false] {
            XCTAssertEqual(Tap.answer(.init(running: running, busy: true), now: t0), .nothing)
        }
        XCTAssertEqual(Tap.Answer.nothing.buzzes, 0)
    }

    func testRunningAndFinishedFeelDifferent() {
        XCTAssertEqual(Tap.Answer.start.buzzes, Tap.Answer.goOn.buzzes)
        XCTAssertEqual(Tap.Answer.finish.buzzes, Tap.Answer.takeBackStart.buzzes)
        XCTAssertGreaterThanOrEqual(Tap.Answer.finish.buzzes - Tap.Answer.start.buzzes, 2)
    }

    func testAHeldFinishIsSavedAtTheTapOnceItsTimeIsUp() {
        let held = stop(t0 + 600)
        func settle(_ now: Double, start: Double? = nil, paused: Double? = nil, active: Double = 600) -> Tap.Settlement {
            Tap.settle(held, workoutStart: start ?? t0, pausedAt: paused ?? t0 + 600, activeSeconds: active, now: now)
        }
        XCTAssertEqual(settle(t0 + 609), .wait)
        XCTAssertEqual(settle(t0 + 610), .finish)
        XCTAssertEqual(settle(t0 + 90_000), .finish, "an app that was ended in between still finishes at the tap")
        XCTAssertEqual(settle(t0 + 610, active: 59), .discard)
        XCTAssertEqual(settle(t0 + 610, active: 60), .finish)
        XCTAssertEqual(settle(t0 + 610, start: t0 + 300), .drop, "another workout")
        XCTAssertEqual(settle(t0 + 610, paused: t0 + 606), .drop, "went on and paused again on the phone")
        XCTAssertEqual(Tap.settle(held, workoutStart: t0, pausedAt: nil, activeSeconds: 600, now: t0 + 605), .drop,
                       "went on on the phone")
        XCTAssertEqual(Tap.settle(held, workoutStart: nil, pausedAt: nil, activeSeconds: 0, now: t0 + 605), .drop)
    }

    func testTheSportIsTheChosenOneThenTheLastOneNeverStrength() {
        XCTAssertEqual(Tap.sport(chosen: "Cycling", recent: ["Walking"]), "Cycling")
        XCTAssertEqual(Tap.sport(chosen: nil, recent: ["Strength Training", "walking", "Running"]), "Walking")
        XCTAssertEqual(Tap.sport(chosen: "", recent: []), "Running")
        XCTAssertEqual(Tap.sport(chosen: "Weightlifting", recent: ["My own sport"]), "Running")
    }

    func testAHeldFinishSurvivesTheDisk() throws {
        let held = stop(t0 + 600.25, paused: t0 + 500, wasPaused: true)
        let back = try JSONDecoder().decode(Tap.PendingStop.self, from: JSONEncoder().encode(held))
        XCTAssertEqual(back, held)
    }
}
