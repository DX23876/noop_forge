import XCTest
@testable import StrandTraining

/// The one resolver for amounts of water: unit, rounding, quick amounts and steps.
final class WaterUnitsTests: XCTestCase {
    private func text(_ f: WaterUnits.Figure, mark: String = ".") -> String { f.text(mark: mark) + " " + f.measure.rawValue }

    func testUnsetAndUnknownAreMetric() {
        XCTAssertEqual(WaterUnits(stored: nil), .metric)
        XCTAssertEqual(WaterUnits(stored: ""), .metric)
        XCTAssertEqual(WaterUnits(stored: "stone"), .metric)
        XCTAssertEqual(WaterUnits(stored: "imperial"), .imperial)
    }

    func testADrinkIsWholeInItsUnit() {
        XCTAssertEqual(text(WaterUnits.metric.drink(237)), "237 ml")
        XCTAssertEqual(text(WaterUnits.metric.drink(743, nearest: 10)), "740 ml")
        XCTAssertEqual(text(WaterUnits.imperial.drink(237)), "8 fl oz")
        XCTAssertEqual(text(WaterUnits.imperial.drink(250)), "8 fl oz")
        XCTAssertEqual(text(WaterUnits.imperial.drink(500)), "17 fl oz")
    }

    /// Five glasses of 250 ml sit exactly between two tenths: they round up on both phones.
    func testADayIsLitresOrOunces() {
        XCTAssertEqual(text(WaterUnits.metric.total(0)), "0.0 L")
        XCTAssertEqual(text(WaterUnits.metric.total(1_250)), "1.3 L")
        XCTAssertEqual(text(WaterUnits.metric.total(3_200), mark: ","), "3,2 L")
        XCTAssertEqual(text(WaterUnits.imperial.total(0)), "0 fl oz")
        XCTAssertEqual(text(WaterUnits.imperial.total(3_200)), "108 fl oz")
    }

    func testQuickAmountsAreRoundInTheWearersUnit() {
        XCTAssertEqual(WaterUnits.metric.quickAmounts.map(\.ml), [30, 250, 500])
        XCTAssertEqual(WaterUnits.imperial.quickAmounts.map(\.ml), [30, 237, 355, 473])
        XCTAssertEqual(WaterUnits.imperial.quickAmounts.map { text(WaterUnits.imperial.drink(Double($0.ml))) },
                       ["1 fl oz", "8 fl oz", "12 fl oz", "16 fl oz"])
        for units in WaterUnits.allCases {
            XCTAssertEqual(units.quickAmounts.first { $0.vessel == .cup }?.ml, units.cupMl)
            XCTAssertEqual(units.quickAmounts.first { $0.vessel == .bottle }?.ml, units.bottleMl)
        }
    }

    /// Stored millilitres are whole, so a day of taps must still add up to the ounces that were tapped.
    func testADayOfTapsAddsUpInOunces() {
        for (ounces, taps) in [(8, 16), (12, 10), (16, 8)] {
            let ml = Double(WaterUnits.imperial.millilitres(Double(ounces)) * taps)
            XCTAssertEqual(WaterUnits.imperial.total(ml).number, Double(ounces * taps), "\(taps) x \(ounces) fl oz")
        }
    }

    func testEveryWholeOunceSurvivesStoring() {
        for ounces in 1...100 {
            XCTAssertEqual(WaterUnits.imperial.drink(Double(WaterUnits.imperial.millilitres(Double(ounces)))).number, Double(ounces))
        }
    }

    func testTypedAmounts() {
        XCTAssertNil(WaterUnits.metric.typed(0))
        XCTAssertNil(WaterUnits.imperial.typed(-4))
        XCTAssertEqual(WaterUnits.metric.typed(9_999), 3_000)
        XCTAssertEqual(WaterUnits.imperial.typed(20), 591)
        XCTAssertEqual(WaterUnits.imperial.typed(500), 2_957)
    }

    /// One rule for Drinking, Nutrition and Android: two rules read 43 % on one page and 42 % on the other.
    func testTheShareOfTheGoalIsCutOffAndGoesPastAHundred() {
        XCTAssertEqual(WaterUnits.percent(1_700, of: 4_000), 42)
        XCTAssertEqual(WaterUnits.percent(3_980, of: 4_000), 99, "not there yet")
        XCTAssertEqual(WaterUnits.percent(4_000, of: 4_000), 100)
        XCTAssertEqual(WaterUnits.percent(4_800, of: 4_000), 120)
        XCTAssertEqual(WaterUnits.percent(100, of: 0), 0)
    }

    func testStepsStayInsideTheBounds() {
        XCTAssertEqual(WaterUnits.metric.stepped(237, up: true), 247)
        XCTAssertEqual(WaterUnits.metric.stepped(15, up: false), 10)
        XCTAssertEqual(WaterUnits.metric.stepped(3_000, up: true), 3_000)
        // A drink stored as 250 ml reads as 8 fl oz; one step up is 9, not 9.45.
        XCTAssertEqual(WaterUnits.imperial.stepped(250, up: true), 266)
        XCTAssertEqual(WaterUnits.imperial.stepped(30, up: false), 30)
        XCTAssertEqual(WaterUnits.imperial.stepped(2_957, up: true), 2_957)
    }

    func testTheWatchGetsRoundAmountsAndTheOwnContainer() {
        XCTAssertEqual(WaterUnits.metric.wristAmounts(custom: 750), [30, 250, 500, 750])
        XCTAssertEqual(WaterUnits.imperial.wristAmounts(custom: nil), [237, 355, 473])
        XCTAssertEqual(WaterUnits.imperial.wristAmounts(custom: 237), [237, 355, 473])
        XCTAssertEqual(WaterUnits.imperial.millilitres(WaterUnits.imperial.crown.start), 237)
    }

    /// L6: two amounts that read the same are one button.
    func testTheWristNeverShowsOneAmountTwice() {
        XCTAssertEqual(WaterUnits.imperial.wristAmounts(custom: 240), [237, 355, 473])
        XCTAssertEqual(WaterUnits.imperial.wristAmounts(custom: 250), [237, 355, 473])
        XCTAssertEqual(WaterUnits.imperial.wristAmounts(custom: 590), [237, 355, 473, 590])
        XCTAssertEqual(WaterUnits.metric.wristAmounts(custom: 237), [30, 237, 250, 500])
    }

    /// L7: plus never makes a drink smaller, however large it came from the watch.
    func testPlusNeverMakesADrinkSmaller() {
        for units in WaterUnits.allCases {
            for ml in [3_000, 4_000, 5_000] { XCTAssertGreaterThanOrEqual(units.stepped(ml, up: true), ml, "\(units) \(ml)") }
            XCTAssertLessThan(units.stepped(4_000, up: false), 4_000)
            XCTAssertGreaterThan(units.stepped(4_000, up: false), 3_900, "minus takes one step, not a thousand")
        }
    }
}
