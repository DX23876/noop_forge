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

extension CoreWorkoutGuideTests {
    private func route(_ seconds: Int, metresPerSecond: Double, height: (Int) -> Double? = { _ in nil })
        -> [WorkoutRecordingTimeline.RouteFix] {
        (0...seconds).map { .init(seconds: Double(1_000_000 + $0), lat: 50 + Double($0) * metresPerSecond / 111_195, lon: 8,
                                  heightM: height($0)) }
    }

    func testSplitsFromAStoredRoute() {
        let out = CoreWorkoutSplits.splits(fixes: route(600, metresPerSecond: 4),
                                           heartRate: [(seconds: 1_000_100, bpm: 150)], imperial: false)
        XCTAssertEqual(out.title, "Distance splits")
        XCTAssertEqual(out.rows.count, 3)
        XCTAssertEqual(out.rows[0].distance, "1 km")
        XCTAssertEqual(out.rows[0].pace, "4:10 /km")
        XCTAssertEqual(out.rows[0].bpm, "150 bpm")
        XCTAssertEqual(out.rows[2].note, "Last section")
        XCTAssertNil(out.elevation, "no barometer, no height")
        XCTAssertNil(out.rows[0].climb)
    }

    func testARunningWorkoutReadsItsPaceNowAndNamesTheSectionItIsIn() {
        let fixes = route(600, metresPerSecond: 3) { _ in 200 }
        let live = CoreWorkoutSplits.splits(fixes: fixes, heartRate: [], sport: "Running", imperial: false, isLive: true)
        XCTAssertEqual(live.recent, live.rows[0].pace, "an even run is as fast now as in its first kilometre")
        XCTAssertEqual(live.rows.last?.note, GuidedWorkoutText.currentSection)
        XCTAssertNil(CoreWorkoutSplits.splits(fixes: fixes, heartRate: [], sport: "Running", imperial: false).recent)
    }

    func testAHillyRunSaysItsClimbAndItsPaceOnTheFlat() throws {
        let out = CoreWorkoutSplits.splits(fixes: route(600, metresPerSecond: 3) { 200 + Double($0) * 0.15 },
                                           heartRate: [], sport: "Running", imperial: false)
        let e = try XCTUnwrap(out.elevation)
        XCTAssertEqual(e.currentGrade, "5 %", "a running workout reads the grade at its newest point")
        XCTAssertNotNil(e.currentSlope)
        XCTAssertEqual(e.steepest, "5 %")
        XCTAssertEqual(e.low, "0 m")
        XCTAssertEqual(e.high, "90 m")
        XCTAssertEqual(e.descended, "0 m")
        XCTAssertNotNil(e.flat)
        XCTAssertEqual(e.points.first?.first, 0)
        XCTAssertEqual(e.points.last?.first ?? 0, 1, accuracy: 1e-9)
        XCTAssertEqual(e.said.count, e.points.count)
        XCTAssertTrue(e.said.last?.hasSuffix("8 km · 90 m · 5 %") ?? false, e.said.last ?? "nil")
        XCTAssertNotNil(out.rows[0].flat)
        XCTAssertTrue(out.rows[0].climb?.hasPrefix("↑ ") ?? false)
    }

    func testARideReadsInSpeedAndHasNoPaceOnTheFlat() {
        let out = CoreWorkoutSplits.splits(fixes: route(600, metresPerSecond: 7) { 200 + Double($0) * 0.1 },
                                           heartRate: [], sport: "Cycling", imperial: false)
        XCTAssertTrue(out.rows[0].pace?.hasSuffix("km/h") ?? false, out.rows[0].pace ?? "nil")
        XCTAssertNil(out.rows[0].flat)
        XCTAssertNotNil(out.elevation)
    }
}

extension CoreWorkoutGuideTests {
    private func json(_ phases: [WorkoutGuidance.Phase]) throws -> String {
        String(decoding: try JSONEncoder().encode(phases), as: UTF8.self)
    }

    private func step(_ guidance: String?, phases: String? = nil, seconds: Double, fresh: Bool = false, paused: Bool = false,
                      skip: Bool = false, upcoming: String? = nil, expected: String? = nil) -> CoreWorkoutGuide.Output {
        CoreWorkoutGuide.step(guidance: guidance, phases: phases, coach: nil, seconds: seconds, meters: 0, distanceFresh: fresh,
                              paused: paused, speedMps: nil, skip: skip, imperial: false, upcoming: upcoming,
                              expectedPhase: expected)
    }

    func testUpcomingPhasesChangeWhileTheRunningOneStays() throws {
        let plan = [WorkoutGuidance.Phase(kind: .warmup, seconds: 60), .init(kind: .work, seconds: 60)]
        let started = step(nil, phases: try json(plan), seconds: 0)
        XCTAssertNil(started.replaced)
        let new = try json([.init(kind: .work, seconds: 180), .init(kind: .recovery, seconds: 120)])
        let edited = step(started.guidance, seconds: 10, upcoming: new, expected: plan[0].id.uuidString)
        XCTAssertEqual(edited.replaced, true)
        XCTAssertFalse(edited.changed)
        XCTAssertEqual(edited.phaseCount, 3)
        XCTAssertEqual(edited.phaseTitle, started.phaseTitle)
        XCTAssertEqual(edited.remaining, 50)
    }

    func testAnEditMadeInAnEarlierPhaseIsRefused() throws {
        let plan = [WorkoutGuidance.Phase(kind: .warmup, seconds: 60), .init(kind: .work, seconds: 60)]
        let moved = step(step(nil, phases: try json(plan), seconds: 0).guidance, seconds: 10, skip: true)
        let late = step(moved.guidance, seconds: 11, upcoming: "[]", expected: plan[0].id.uuidString)
        XCTAssertEqual(late.replaced, false)
        XCTAssertEqual(late.phaseCount, 2)
        XCTAssertEqual(step(moved.guidance, seconds: 11, upcoming: "nonsense", expected: plan[1].id.uuidString).replaced, false)
        XCTAssertEqual(step(moved.guidance, seconds: 11, upcoming: "[]", expected: plan[1].id.uuidString).phaseCount, 2)
    }

    func testADistancePhaseSaysThatItWaitsForGPS() throws {
        let plan = try json([.init(kind: .work, meters: 400)])
        XCTAssertTrue(step(nil, phases: plan, seconds: 0).waitsForGPS)
        XCTAssertFalse(step(nil, phases: plan, seconds: 0, fresh: true).waitsForGPS)
        XCTAssertFalse(step(nil, phases: plan, seconds: 0, paused: true).waitsForGPS)
        XCTAssertFalse(step(nil, phases: try json([.init(kind: .work, seconds: 60)]), seconds: 0).waitsForGPS)
    }
}
