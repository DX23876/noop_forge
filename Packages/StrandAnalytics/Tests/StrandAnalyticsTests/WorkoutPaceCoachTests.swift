import XCTest
@testable import StrandAnalytics

final class WorkoutPaceCoachTests: XCTestCase {
    let target = WorkoutGuidance.PaceTarget(fastSecPerKm: 300, slowSecPerKm: 330)   // 5:00 to 5:30 /km
    func speed(_ secPerKm: Double) -> Double { 1000 / secPerKm }

    func testSpeaksOnlyAfterTwentySecondsOutsideAndThenOncePerMinute() {
        var coach = WorkoutPaceCoach()
        var spoken: [(Double, WorkoutPaceCoach.Cue)] = []
        for t in stride(from: 0.0, through: 150, by: 1) {
            if let cue = coach.update(target: target, speedMps: speed(400), seconds: t) { spoken.append((t, cue)) }
        }
        XCTAssertEqual(spoken.map(\.0), [20, 80, 140])
        XCTAssertTrue(spoken.allSatisfy { $0.1 == .faster })
    }

    func testInsideTheRangeOrWithinToleranceSaysNothing() {
        var coach = WorkoutPaceCoach()
        for t in stride(from: 0.0, through: 60, by: 1) {
            XCTAssertNil(coach.update(target: target, speedMps: speed(335), seconds: t))   // under 3 % slow
        }
    }

    func testABriefDipStartsTheWaitAgain() {
        var coach = WorkoutPaceCoach()
        for t in stride(from: 0.0, through: 15, by: 1) { _ = coach.update(target: target, speedMps: speed(280), seconds: t) }
        XCTAssertNil(coach.update(target: target, speedMps: speed(310), seconds: 16))
        XCTAssertNil(coach.update(target: target, speedMps: speed(280), seconds: 17))
        XCTAssertNil(coach.update(target: target, speedMps: speed(280), seconds: 30))
        XCTAssertEqual(coach.update(target: target, speedMps: speed(280), seconds: 37), .slower)
    }

    func testNoSpeedSaysNothing() {
        var coach = WorkoutPaceCoach()
        XCTAssertNil(coach.update(target: target, speedMps: nil, seconds: 100))
        XCTAssertNil(coach.update(target: nil, speedMps: speed(500), seconds: 100))
    }

    func testAnOldPlanWithoutAPaceDecodes() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"work","seconds":60}"#
        let phase = try JSONDecoder().decode(WorkoutGuidance.Phase.self, from: Data(old.utf8))
        XCTAssertNil(phase.targetPace)
        XCTAssertTrue(phase.isValid)
        XCTAssertNil(WorkoutGuidance.Phase(kind: .work, seconds: 60,
                                           targetPace: .init(fastSecPerKm: 400, slowSecPerKm: 300)).targetPace)
    }
}
