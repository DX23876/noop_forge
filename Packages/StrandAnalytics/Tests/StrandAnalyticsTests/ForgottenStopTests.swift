import WhoopProtocol
import XCTest
@testable import StrandAnalytics

/// Made-up sessions, minute by minute.
final class ForgottenStopTests: XCTestCase {
    private let t0 = 1_787_248_820
    private enum Strap { case dense, thin, none }
    /// Pulse and movement for a number of minutes. A pulse that falls to a new level does so over about two minutes.
    private struct Part { var minutes: Int; var bpm: Double?; var moving: Bool }

    private func input(_ parts: [Part], strap: Strap = .dense, strength: Bool = false, moving: Int? = nil, known: Bool = false, action: Int? = nil) -> ForgottenStop.Input {
        var hr: [HRSample] = [], motion: [GravitySample] = [], t = t0, level = 90.0
        for p in parts {
            for s in 0..<(p.minutes * 60) {
                if let b = p.bpm { level += (b - level) / (b < level ? 60 : 20); hr.append(HRSample(ts: t + s, bpm: Int(level.rounded()) + s % 3 - 1)) }
                let writes = strap == .dense || (strap == .thin && s % 60 == 30)
                if writes { motion.append(GravitySample(ts: t + s, x: p.moving ? (s % 2 == 0 ? 0.3 : -0.3) : 0.01, y: 0, z: 1)) }
            }
            t += p.minutes * 60
        }
        return .init(startTs: t0, endTs: t, restingHR: 55, hr: hr, motion: motion, isStrength: strength, lastMovingTs: moving.map { t0 + $0 * 60 }, movingKnownToEnd: known,
                     lastActionTs: action.map { t0 + $0 * 60 })
    }
    private func suggestion(_ x: ForgottenStop.Input) -> ForgottenStop.Suggestion? { if case .suggest(let s) = ForgottenStop.check(x) { return s } else { return nil } }
    private func minute(_ ts: Int) -> Int { (ts - t0) / 60 }

    /// Heavy sets: a minute of work, then a long break in which the pulse comes down.
    private func lifting(sets: Int, pause: Int) -> [Part] { (0..<sets).flatMap { _ in [Part(minutes: 1, bpm: 135, moving: true), Part(minutes: pause, bpm: 88, moving: false)] } }

    func testARunAndAnHourOnTheSofa() throws {
        for sofa in [15, 60, 180] {
            let s = try XCTUnwrap(suggestion(input([Part(minutes: 40, bpm: 150, moving: true), Part(minutes: sofa, bpm: 68, moving: false)])))
            XCTAssertTrue((40...42).contains(minute(s.endTs)), "\(minute(s.endTs))")
            XCTAssertLessThanOrEqual(s.earliestTs, s.endTs); XCTAssertLessThanOrEqual(s.endTs, s.latestTs)
            XCTAssertTrue(s.motionKnown); XCTAssertGreaterThan(s.restMinutes, sofa - 5)
        }
    }

    func testACoolDownBelongsToTheWorkout() throws {
        let s = try XCTUnwrap(suggestion(input([Part(minutes: 40, bpm: 155, moving: true), Part(minutes: 8, bpm: 105, moving: true), Part(minutes: 30, bpm: 66, moving: false)])))
        XCTAssertGreaterThanOrEqual(minute(s.endTs), 44); XCTAssertLessThanOrEqual(minute(s.endTs), 51)
        XCTAssertGreaterThanOrEqual(minute(s.latestTs), 48, "eight minutes of easy running are no rest")
    }

    func testLongRestsBetweenHeavySetsAreTraining() throws {
        for pause in [4, 6, 8] {
            XCTAssertNil(suggestion(input(lifting(sets: 8, pause: pause), strength: true)), "\(pause)")
            XCTAssertNil(suggestion(input(lifting(sets: 8, pause: pause), strap: .thin, strength: true)), "\(pause)")
        }
        // Resting very low between two sets for a long while, then one more.
        XCTAssertNil(suggestion(input(lifting(sets: 5, pause: 4) + [Part(minutes: 20, bpm: 70, moving: false)] + lifting(sets: 1, pause: 3), strength: true)))
        let s = try XCTUnwrap(suggestion(input(lifting(sets: 8, pause: 4) + [Part(minutes: 45, bpm: 68, moving: false)], strength: true)))
        XCTAssertTrue((35...43).contains(minute(s.endTs)), "\(minute(s.endTs))")
        // A set ticked off in the middle of it says that it was none.
        XCTAssertNil(suggestion(input(lifting(sets: 8, pause: 4) + [Part(minutes: 25, bpm: 68, moving: false)], strength: true, action: 60)))
    }

    func testIntervalsWithTheirBreaks() {
        let reps = (0..<8).flatMap { _ in [Part(minutes: 3, bpm: 172, moving: true), Part(minutes: 3, bpm: 110, moving: true)] }
        XCTAssertNil(suggestion(input([Part(minutes: 12, bpm: 130, moving: true)] + reps + [Part(minutes: 8, bpm: 120, moving: true)])))
        let stood = (0..<6).flatMap { _ in [Part(minutes: 2, bpm: 175, moving: true), Part(minutes: 4, bpm: 85, moving: false)] }
        XCTAssertNil(suggestion(input(stood)))
    }

    func testACoffeeStopIsNoEnd() throws {
        // Hands on the bar: the strap sees little movement on a ride.
        let ride = [Part(minutes: 60, bpm: 135, moving: false), Part(minutes: 40, bpm: 72, moving: false), Part(minutes: 30, bpm: 130, moving: false)]
        XCTAssertNil(suggestion(input(ride)))
        XCTAssertNil(suggestion(input(ride, strap: .none)))
        // The very easy way home after it: the pulse alone would call it rest, the position knows better.
        let home = [Part(minutes: 60, bpm: 140, moving: false), Part(minutes: 30, bpm: 72, moving: false), Part(minutes: 25, bpm: 84, moving: false)]
        XCTAssertNil(suggestion(input(home, moving: 115, known: true)))
        // Stopping at the café for good.
        let s = try XCTUnwrap(suggestion(input([Part(minutes: 60, bpm: 140, moving: false), Part(minutes: 40, bpm: 72, moving: false)], moving: 60, known: true)))
        XCTAssertEqual(minute(s.endTs), 60)
    }

    func testThinMotionAsksForMoreAndSaysSo() throws {
        let short = [Part(minutes: 40, bpm: 150, moving: true), Part(minutes: 16, bpm: 68, moving: false)]
        XCTAssertNotNil(suggestion(input(short)))
        XCTAssertNil(suggestion(input(short, strap: .thin)), "sixteen minutes by the pulse alone are not enough")
        let s = try XCTUnwrap(suggestion(input([Part(minutes: 40, bpm: 150, moving: true), Part(minutes: 40, bpm: 68, moving: false)], strap: .thin)))
        XCTAssertFalse(s.motionKnown)
        XCTAssertTrue((40...42).contains(minute(s.endTs)))
    }

    /// The longer it was forgotten, the more certain it should be.
    func testForgottenForHoursAndForANight() throws {
        for (work, rest) in [(30, 300), (60, 540), (25, 90), (20, 700)] {
            let s = try XCTUnwrap(suggestion(input([Part(minutes: work, bpm: 150, moving: true), Part(minutes: rest, bpm: 64, moving: false)])), "\(work) + \(rest)")
            XCTAssertEqual(minute(s.endTs), work, accuracy: 3)
        }
    }

    func testMovingAboutAtHomeIsNotCalledRest() {
        XCTAssertNil(suggestion(input([Part(minutes: 40, bpm: 150, moving: true), Part(minutes: 40, bpm: 80, moving: true)])))
        // Up once for a glass of water does not undo an hour on the sofa.
        XCTAssertNotNil(suggestion(input([Part(minutes: 40, bpm: 150, moving: true), Part(minutes: 30, bpm: 66, moving: false), Part(minutes: 2, bpm: 90, moving: true),
                                          Part(minutes: 30, bpm: 66, moving: false)])))
    }

    func testWhatCannotBeReadIsLeftAlone() {
        func reason(_ x: ForgottenStop.Input) -> ForgottenStop.Reason? { if case .nothing(let r) = ForgottenStop.check(x) { return r } else { return nil } }
        XCTAssertEqual(reason(input([Part(minutes: 40, bpm: 150, moving: true), Part(minutes: 40, bpm: nil, moving: false)])), .trained, "a strap taken off is no rest")
        XCTAssertEqual(reason(input([Part(minutes: 60, bpm: 70, moving: true)])), .neverWorked)
        XCTAssertEqual(reason(input([Part(minutes: 15, bpm: 150, moving: true)])), .tooShort)
        var x = input([Part(minutes: 40, bpm: 150, moving: true), Part(minutes: 40, bpm: 68, moving: false)])
        x.restingHR = nil
        XCTAssertEqual(reason(x), .noRestingHeartRate)
        x.restingHR = 55; x.hr = []
        XCTAssertEqual(reason(x), .noHeartRate)
    }
}
