import XCTest
@testable import StrandAnalytics

/// VO₂max from a test with the strap (Q78) and its place in the one VO₂max.
final class FitnessFieldTestsTests: XCTestCase {
    func testTheWalkTestFollowsKline() {
        // 80 kg (176.4 lb), 40 years, male, 15 minutes, 120 bpm at the end.
        let v = FitnessFieldTests.walkMile(weightKg: 80, age: 40, male: true, minutes: 15, endHeartRate: 120)!
        let expected = 132.853 - 0.0769 * (80 / 0.45359237) - 0.3877 * 40 + 6.315 - 3.2649 * 15 - 0.1565 * 120
        XCTAssertEqual(v, expected, accuracy: 1e-9)
        XCTAssertEqual(v, 42.34, accuracy: 0.01)
        let woman = FitnessFieldTests.walkMile(weightKg: 80, age: 40, male: false, minutes: 15, endHeartRate: 120)!
        XCTAssertEqual(v - woman, 6.315, accuracy: 1e-9)
    }

    func testTheTwelveMinuteRunFollowsCooper() {
        XCTAssertEqual(FitnessFieldTests.cooper12(meters: 2_400)!, 0.02235 * 2_400 - 11.29, accuracy: 1e-9)
        XCTAssertNil(FitnessFieldTests.cooper12(meters: 300))
    }

    func testATestCountsForThreeMonthsAndIsOfferedAgainAfterSixWeeks() {
        let r = FitnessFieldTests.Result(kind: .walkMile, day: "2026-10-01", vo2max: 42)
        XCTAssertEqual(FitnessFieldTests.current([r], on: "2026-12-01"), r)
        XCTAssertNil(FitnessFieldTests.current([r], on: "2027-01-15"))
        XCTAssertTrue(FitnessFieldTests.shouldOffer([], on: "2026-12-01"))
        XCTAssertFalse(FitnessFieldTests.shouldOffer([r], on: "2026-11-01"))
        XCTAssertTrue(FitnessFieldTests.shouldOffer([r], on: "2026-11-12"))
    }

    func testAStrapTestComesAfterALabValueAndBeforeAWatch() {
        let test = FitnessFieldTests.Result(kind: .cooper12, day: "2026-11-20", vo2max: 44)
        let apple = [(day: "2026-11-28", value: 39.0)]
        let r = MeasuredVO2.resolve(manual: nil, appleHealth: apple, strapTests: [test], through: "2026-12-01")!
        XCTAssertEqual(r.source, .strapTest)
        XCTAssertEqual(r.value, 44)
        let lab = MeasuredVO2.resolve(manual: ("2026-09-01", 50), appleHealth: apple, strapTests: [test],
                                      through: "2026-12-01")!
        XCTAssertEqual(lab.source, .lab)
        let old = MeasuredVO2.resolve(manual: nil, appleHealth: apple, strapTests: [test], through: "2027-03-01")!
        XCTAssertEqual(old.source, .appleHealth, "a test older than three months gives way to the watch")
    }
}
