import XCTest
@testable import StrandAnalytics

/// "Your fitness" (Q74): each dimension against the wearer's own past, the biggest real change leading.
final class FitnessProfileTests: XCTestCase {
    func testAChangeSmallerThanTheMeasurementCanTellIsTheSame() {
        XCTAssertEqual(FitnessProfile.change(.init(dimension: .endurance, now: 42, before: 41)).direction, .same)
        XCTAssertEqual(FitnessProfile.change(.init(dimension: .endurance, now: 43, before: 41)).direction, .better)
        XCTAssertEqual(FitnessProfile.change(.init(dimension: .movement, now: 7_300, before: 8_000)).direction, .same)
        XCTAssertEqual(FitnessProfile.change(.init(dimension: .movement, now: 6_000, before: 8_000)).direction, .worse)
        XCTAssertEqual(FitnessProfile.change(.init(dimension: .strength, now: 100, before: nil)).direction, .unknown)
    }

    func testLowerWaistToHeightIsBetter() {
        XCTAssertEqual(FitnessProfile.change(.init(dimension: .body, now: 0.52, before: 0.55)).direction, .better)
    }

    func testTheBiggestRealChangeLeadsAndTheBodyNever() {
        let p = FitnessProfile.profile([
            .init(dimension: .endurance, now: 44, before: 40),     // +10 %
            .init(dimension: .strength, now: 103, before: 100),    // +3 %
            .init(dimension: .movement, now: 7_900, before: 8_000),
            .init(dimension: .body, now: 0.40, before: 0.55),
        ], showBody: true)
        XCTAssertEqual(p.headline?.dimension, .endurance)
        XCTAssertEqual(p.changes.count, 4)
        XCTAssertEqual(FitnessProfile.profile([.init(dimension: .body, now: 0.5, before: 0.6)]).changes.count, 0,
                       "the body is off by default")
        XCTAssertNil(FitnessProfile.profile([.init(dimension: .movement, now: 8_100, before: 8_000)]).headline)
    }
}
