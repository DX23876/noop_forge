import XCTest
@testable import StrandDesign

final class FigureRunsTests: XCTestCase {
    private func parts(_ value: String) -> [String] { FigureRuns.split(value).map { ($0.isUnit ? "u" : "f") + $0.text } }

    func testALengthIsSplitIntoFiguresAndUnits() {
        XCTAssertEqual(parts("7 h 21 min"), ["f7", "u h", "f 21", "u min"])
        XCTAssertEqual(parts("45 min"), ["f45", "u min"])
        XCTAssertEqual(parts("−1 h 13 min"), ["f−1", "u h", "f 13", "u min"])
        XCTAssertEqual(parts("7 ч 21 мин."), ["f7", "u ч", "f 21", "u мин."])
        XCTAssertEqual(parts("7 小时 21 分钟"), ["f7", "u 小时", "f 21", "u 分钟"])
    }

    func testAFigureWithoutUnitsAndANameStayWhole() {
        XCTAssertEqual(parts("10,300"), ["f10,300"])
        XCTAssertEqual(parts("7:21"), ["f7:21"])
        XCTAssertEqual(parts("Zone 2"), ["fZone 2"])
        XCTAssertEqual(parts("–"), ["f–"])
        XCTAssertEqual(parts(""), [])
    }

    func testNothingIsLost() {
        for value in ["7 h 21 min", "94 %", "6:45 AM", "3 of 7", "81,3 kg", "~2 h", "Upper body"] {
            XCTAssertEqual(FigureRuns.split(value).map(\.text).joined(), value)
        }
    }

    func testAUnitIsHalfTheFigureAndNeverUnderElevenPoints() {
        let standard = ThemeTypography.standard
        XCTAssertEqual(standard.unitSize(figureSize: 46), 23)
        XCTAssertEqual(standard.unitSize(figureSize: 64), 32)
        XCTAssertEqual(standard.unitSize(figureSize: 15), 11)
        XCTAssertEqual(ThemeTypography(unitScale: 0.4).unitSize(figureSize: 50), 20)
    }
}
