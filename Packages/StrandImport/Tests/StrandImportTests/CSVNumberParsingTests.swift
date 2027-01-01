import XCTest
@testable import StrandImport

/// How a CSV cell becomes a number: decimal commas from European exports, thousands groups, units,
/// and nothing that is not a finite reading.
final class CSVNumberParsingTests: XCTestCase {
    private func number(_ cell: String) -> Double? { ["v": cell].double("v") }

    func testDecimalCommaIsADecimal() {
        XCTAssertEqual(number("2,5"), 2.5)
        XCTAssertEqual(number("62,5"), 62.5)
        XCTAssertEqual(number("62,5 kg"), 62.5)
        XCTAssertEqual(number("0,500"), 0.5)
        XCTAssertEqual(number("1.234,5"), 1234.5)
    }

    func testThousandsSeparatorsStillRead() {
        XCTAssertEqual(number("1,234"), 1234)
        XCTAssertEqual(number("1,980.0"), 1980)
        XCTAssertEqual(number("1,234,567"), 1_234_567)
        XCTAssertEqual(number("62 ms"), 62)
        XCTAssertEqual(number("-3.5"), -3.5)
    }

    /// One cell that can only be a decimal comma settles the others: "62,500" beside "62,5" is not sixty-two thousand.
    func testOneClearCellSettlesTheColumn() {
        XCTAssertTrue(LabMarkerCsvImport.usesDecimalComma(["62,500", "62,5"]))
        XCTAssertTrue(LabMarkerCsvImport.usesDecimalComma(["1,234", "0,500 mg"]))
        XCTAssertTrue(LabMarkerCsvImport.usesDecimalComma(["1.234,5"]))
        XCTAssertFalse(LabMarkerCsvImport.usesDecimalComma(["1,234", "2,500"]), "nothing says which")
        XCTAssertFalse(LabMarkerCsvImport.usesDecimalComma(["62,5", "1,234.5"]), "a file that groups thousands with it")
        XCTAssertFalse(LabMarkerCsvImport.usesDecimalComma(["62.5", ""]))
        XCTAssertEqual(["v": "62,500"].double("v", decimalComma: true), 62.5)
        XCTAssertEqual(["v": "1,234,567"].double("v", decimalComma: true), 1_234_567)
    }

    func testNonFiniteIsNotANumber() {
        XCTAssertNil(number("nan"))
        XCTAssertNil(number("NaN"))
        XCTAssertNil(number("inf"))
        XCTAssertNil(number("-infinity"))
        XCTAssertNil(number("1e999"))
    }
}
