import XCTest
import StrandTraining
@testable import StrandWatchLink

/// Water on the wrist follows the body unit the phone sends.
final class WatchWaterTests: XCTestCase {
    private func bundle(_ weightUnit: String?) -> WatchStateBundle {
        WatchStateBundle(day: "2026-12-27", profile: weightUnit.map {
            .init(hrMax: nil, restingHr: nil, zones: [], weightUnit: $0, latestWeightKg: nil)
        })
    }

    func testTheUnitComesFromTheBodyUnit() {
        XCTAssertEqual(WatchStateBundle?.some(bundle("lb")).waterUnits, .imperial)
        XCTAssertEqual(WatchStateBundle?.some(bundle("kg")).waterUnits, .metric)
        XCTAssertEqual(WatchStateBundle?.some(bundle(nil)).waterUnits, .metric)
        XCTAssertEqual(WatchStateBundle?.none.waterUnits, .metric)
    }

    func testTheNumberKeepsItsDecimals() {
        XCTAssertEqual(WaterUnits.imperial.drink(237).localized, "8")
        XCTAssertEqual(WaterUnits.metric.total(1_000).number, 1)
        XCTAssertEqual(WaterUnits.metric.total(1_000).localized.count, 3)
    }

    /// L5: a complication draws the unit too, so a changed one is worth its transfer and its reload.
    func testAChangedUnitIsNewsForTheComplications() {
        XCTAssertTrue(bundle("lb").headlineDiffers(from: bundle("kg")))
        XCTAssertFalse(bundle("lb").headlineDiffers(from: bundle("lb")))
    }
}
