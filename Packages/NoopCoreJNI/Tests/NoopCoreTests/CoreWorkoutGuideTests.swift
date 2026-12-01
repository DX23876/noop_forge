import XCTest
import StrandAnalytics
@testable import NoopCore

/// `workout.guide` runs the iPhone's guidance and pace coach for Android, one second at a time.
final class CoreWorkoutGuideTests: XCTestCase {
    func testAPlanRunsThroughItsPhasesAndSpeaksAtEachChange() throws {
        let phases = [WorkoutGuidance.Phase(kind: .warmup, seconds: 60),
                      WorkoutGuidance.Phase(kind: .work, seconds: 120, targetZone: 4,
                                            targetPace: .init(fastSecPerKm: 300, slowSecPerKm: 320))]
        let json = String(decoding: try JSONEncoder().encode(phases), as: UTF8.self)
        var out = CoreWorkoutGuide.step(guidance: nil, phases: json, coach: nil, seconds: 0, meters: 0,
                                        distanceFresh: true, paused: false, speedMps: nil, skip: false, imperial: false)
        XCTAssertTrue(out.changed)
        XCTAssertEqual(out.announcement, "Warm-up")
        XCTAssertEqual(out.remaining, 60)
        var cues: [String] = []
        var announcements: [String] = []
        for t in 1...200 {
            out = CoreWorkoutGuide.step(guidance: out.guidance, phases: nil, coach: out.coach, seconds: Double(t),
                                        meters: Double(t) * 2.5, distanceFresh: true, paused: false,
                                        speedMps: 2.5, skip: false, imperial: false)   // 6:40 /km, too slow
            if let a = out.announcement { announcements.append(a) }
            if let c = out.cue { cues.append(c) }
        }
        XCTAssertEqual(announcements, ["Work interval, zone 4, pace 5:00 to 5:20 /km",
                                       "Plan complete. End the workout when ready."])
        XCTAssertEqual(cues, ["A little faster.", "A little faster."])   // at 80 s and 140 s of active time
        XCTAssertTrue(out.complete)
    }

    func testNoPlanIsNoGuidance() {
        let out = CoreWorkoutGuide.step(guidance: nil, phases: nil, coach: nil, seconds: 10, meters: 0,
                                        distanceFresh: false, paused: false, speedMps: nil, skip: false, imperial: false)
        XCTAssertNil(out.guidance)
        XCTAssertNil(out.announcement)
    }
}

extension CoreWorkoutGuideTests {
    func testThePacerSaysAheadOrBehindOnlyWithFreshDistance() {
        // 5 km in 25:00 is 5:00 per km; 1 km in 4:40 is 20 seconds ahead.
        let out = CoreWorkoutGuide.step(guidance: nil, phases: nil, coach: nil, seconds: 280, meters: 1000,
                                        distanceFresh: true, paused: false, speedMps: nil, skip: false, imperial: false,
                                        pacerMeters: 5000, pacerSeconds: 1500)
        XCTAssertEqual(out.pacerAhead!, 20, accuracy: 0.001)
        XCTAssertEqual(out.pacerLine, "Ahead by 0:20")
        XCTAssertEqual(out.pacerGoal, "5 km in 25:00")
        let stale = CoreWorkoutGuide.step(guidance: nil, phases: nil, coach: nil, seconds: 280, meters: 1000,
                                          distanceFresh: false, paused: false, speedMps: nil, skip: false, imperial: false,
                                          pacerMeters: 5000, pacerSeconds: 1500)
        XCTAssertEqual(stale.pacerLine, "Pacer waiting for fresh GPS.")
    }
}
