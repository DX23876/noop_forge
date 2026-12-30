import XCTest
@testable import StrandCore

final class ShakeReportTests: XCTestCase {
    private func offers(on: Bool = true, workout: Bool = false, open: Bool = false, typing: Bool = false,
                        last: Double? = nil) -> Bool {
        ShakeReport.offers(isOn: on, workoutRunning: workout, reportOpen: open, isTyping: typing, secondsSinceLast: last)
    }

    func testOffersOnlyWhenNothingSpeaksAgainstIt() {
        XCTAssertTrue(offers())
        XCTAssertFalse(offers(on: false))
        XCTAssertFalse(offers(workout: true))
        XCTAssertFalse(offers(open: true))
        XCTAssertFalse(offers(typing: true))
    }

    func testStaysQuietForAMomentAfterAnOffer() {
        XCTAssertFalse(offers(last: 2))
        XCTAssertTrue(offers(last: ShakeReport.quietSeconds))
        XCTAssertTrue(offers(last: -30), "a clock set back does not silence it")
    }

    func testTheSwitchIsOnUntilItIsThrown() throws {
        let suite = "shake-report-tests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(ShakeReport.isOn(defaults))
        defaults.set(false, forKey: ShakeReport.enabledKey)
        XCTAssertFalse(ShakeReport.isOn(defaults))
    }

    /// `perSecond` strokes to `peak` g over `seconds`, sampled every 20 ms.
    private func motion(perSecond: Double, peak: Double, seconds: Double = 1.5) -> (millis: [Int], force: [Double]) {
        let millis = Array(stride(from: 0, to: Int(seconds * 1000), by: 20))
        let force = millis.map { (at: Int) -> Double in
            let wave = abs(sin(Double(at) / 1000 * perSecond * Double.pi))
            return 1 + (peak - 1) * wave * wave
        }
        return (millis, force)
    }

    func testADeliberateShakeCounts() {
        for speed in [6.0, 8.0, 10.0] {
            let shake = motion(perSecond: speed, peak: 3)
            XCTAssertTrue(ShakeReport.isShake(millis: shake.millis, force: shake.force), "\(speed) strokes a second")
        }
    }

    func testRunningWalkingAndABumpDoNot() {
        let run = motion(perSecond: 3, peak: 3.5)
        XCTAssertFalse(ShakeReport.isShake(millis: run.millis, force: run.force))
        let walk = motion(perSecond: 8, peak: 1.6)
        XCTAssertFalse(ShakeReport.isShake(millis: walk.millis, force: walk.force))
        XCTAssertFalse(ShakeReport.isShake(millis: [0, 20, 40, 60], force: [1, 6, 5, 1]))
        XCTAssertFalse(ShakeReport.isShake(millis: [], force: []))
        XCTAssertFalse(ShakeReport.isShake(millis: [0, 20], force: [1]))
    }

    func testOnlyTheLastSecondCounts() {
        let shake = motion(perSecond: 8, peak: 3, seconds: 1)
        let millis = shake.millis + [2500]
        XCTAssertFalse(ShakeReport.isShake(millis: millis, force: shake.force + [1]))
    }

    func testTheVersionStandsUnderTheTextAndNeverCutsIt() {
        XCTAssertEqual(ShakeReport.text("The chart is empty. ", version: "NOOP Forge 13.3"),
                       "The chart is empty.\n\nNOOP Forge 13.3")
        XCTAssertEqual(ShakeReport.text("The chart is empty.", version: nil), "The chart is empty.")
        XCTAssertEqual(ShakeReport.text("", version: "NOOP Forge 13.3"), "NOOP Forge 13.3")
        let long = String(repeating: "a", count: ProjectService.maximumReport)
        XCTAssertEqual(ShakeReport.text(long, version: "NOOP Forge 13.3"), long)
    }
}
