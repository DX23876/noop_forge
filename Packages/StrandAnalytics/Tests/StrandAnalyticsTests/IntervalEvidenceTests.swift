import XCTest
import WhoopProtocol
@testable import StrandAnalytics

final class IntervalEvidenceTests: XCTestCase {
    func testDilutedWorkoutNeedsSustainedHeartRateAndMotion() {
        let moving = (0..<5400).map { GravitySample(ts: $0, x: Double($0 % 2), y: 0, z: 1) }
        func detect(_ span: Range<Int>, _ gravity: [GravitySample]) -> [ExerciseSession] {
            let hr = (0..<5400).map { HRSample(ts: $0, bpm: span.contains($0) ? 168 : 93) }
            return WorkoutDetector.detect(hr: hr, gravity: gravity, restingHR: 55, maxHR: 190)
        }
        let result = detect(1800..<3600, moving)
        guard IntervalReplay.enabled else {
            XCTAssertTrue(result.isEmpty)
            return
        }
        XCTAssertEqual(result.count, 1)
        XCTAssertTrue((1500...1860).contains(result.first?.start ?? 0))
        XCTAssertTrue((3500...3660).contains(result.first?.end ?? 0))
        XCTAssertTrue(detect(1800..<2040, moving).isEmpty)
        XCTAssertTrue(detect(1800..<3600, []).isEmpty)
    }

    func testNoInventedSleepAcrossHolesOrPhoneUse() {
        let band = (0..<1000).map { (ts: $0, state: 2) }
        XCTAssertTrue(SleepStager.observedSpans(band.filter { !(450..<550).contains($0.ts) },
                                               state: 2, minimum: 600).isEmpty)
        XCTAssertTrue(SleepStager.observedSpans(band.filter { $0.ts != 500 },
                                               state: 2, minimum: 600).isEmpty)
        let spans = SleepStager.observedSpans(band, state: 2, minimum: 600)
        let hr = (0..<900).map { HRSample(ts: $0, bpm: 61) }
        let motion = (0..<900).map { GravitySample(ts: $0, x: 0, y: 0, z: 1, dynAccel: 0.01) }
        func onset(_ blocked: [(Int, Int)]) -> Int {
            SleepStager.supportedOnset(start: 900, previousEnd: nil, asleep: spans, hr: hr,
                                       gravity: motion, excluded: blocked)
        }
        XCTAssertEqual(onset([]), 0)
        XCTAssertEqual(onset([(100, 200)]), 900)
    }

    func testUpOnlyChangesOverlappingLightTime() {
        let s = SleepSession(start: 0, end: 900, efficiency: 1, stages: [
            .init(start: 0, end: 600, stage: "light"), .init(start: 600, end: 900, stage: "deep")
        ], restingHR: 60, avgHRV: 50)
        let result = SleepStager.refineLightSleep(s, up: [300..<900])
        XCTAssertEqual(result.stages.map(\.stage), ["light", "wake", "deep"])
        XCTAssertEqual(result.efficiency, 2.0/3, accuracy: 0.001)
    }

    func testBandCanJoinNapAcrossATurnOnlyWhenEnabled() {
        let band = (0..<2400).map { (ts: $0, state: 2) }
        let hr = band.map { HRSample(ts: $0.ts, bpm: 62) }
        let g = band.map { GravitySample(ts: $0.ts, x: (1100..<1300).contains($0.ts) ? Double($0.ts % 2) : 0,
                                         y: 0, z: 1, dynAccel: 0.01) }
        for enabled in [false, true] {
            let d = NapDetector.evaluate(gravity: g, hr: hr, restingHr: 60, config: .init(enabled: enabled), band: band)
            XCTAssertEqual(d.candidate?.durationS, enabled ? 2399 : nil)
        }
    }

    func testUncertaintyFadesAtTrustThreshold() {
        func width(_ n: Int) -> Double {
            RecoveryScorer.DriverBaseline.cardiac(.init(baseline: 60, spread: 5, nValid: n, nightsSinceUpdate: 0,
                status: n < Baselines.minNightsTrust ? .provisional : .trusted)).spread
        }
        guard IntervalReplay.enabled else {
            XCTAssertEqual(width(4), 5)
            return
        }
        XCTAssertGreaterThan(width(4), width(10))
        XCTAssertGreaterThan(width(10), width(14))
        XCTAssertEqual(width(14), 5)
        XCTAssertEqual(width(30), 5)
    }
}
