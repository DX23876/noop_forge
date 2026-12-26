import SwiftUI
import XCTest
@testable import StrandDesign

final class ChartLookTests: XCTestCase {
    func testAMonthThatShowsOnlyItsLastDaysKeepsNoName() {
        // June in column 0, July in column 1, August in column 5: June would run into July.
        XCTAssertEqual(ChartLook.crowdedMonths([true, true, false, false, false, true]), [0])
        XCTAssertEqual(ChartLook.crowdedMonths([true, false, false, false, true]), [])
        XCTAssertEqual(ChartLook.crowdedMonths([]), [])
    }

    func testTheFullestDayAndTheQuietestDayTakeTheOuterSteps() {
        XCTAssertEqual([0, 0.19, 0.2, 0.59, 0.8, 1].map(ChartLook.step(share:)), [0, 0, 1, 2, 4, 4])
    }

    func testAOneToneGradientIsToldFromAValueScale() {
        let red = Color(.sRGB, red: 1, green: 0, blue: 0), blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        XCTAssertNotNil(ChartLook.singleTone(Gradient(colors: [red.opacity(0.3), red])))
        XCTAssertNil(ChartLook.singleTone(Gradient(colors: [blue, red])))
    }

    func testTheNewestFigureStaysInsideTheChart() {
        let chart = CGSize(width: 300, height: 150), figure = CGSize(width: 40, height: 16)
        // Climbing to the top edge: no room above, so the figure stands below.
        XCTAssertEqual(ChartEndValue.center(size: figure, at: CGPoint(x: 298, y: 5), previousY: 60, container: chart),
                       CGPoint(x: 280, y: 21))
        // Falling: the line comes from above, so the figure stands below.
        XCTAssertEqual(ChartEndValue.center(size: figure, at: CGPoint(x: 290, y: 80), previousY: 40, container: chart).y, 96)
        // Falling to the floor: below would leave the chart.
        XCTAssertEqual(ChartEndValue.center(size: figure, at: CGPoint(x: 290, y: 145), previousY: 40, container: chart).y, 129)
    }
}
