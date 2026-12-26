import XCTest
@testable import StrandImport

final class LabReferenceRangesTests: XCTestCase {
    func testGeneralRangeRatesAReadingInItsCanonicalUnit() throws {
        let ldl = try XCTUnwrap(LabReferenceRanges.range(markerKey: "ldl", unit: "mmol/L", referenceText: nil))
        XCTAssertEqual(ldl.origin, .general)
        XCTAssertEqual(ldl.status(of: 3.6), .high)
        XCTAssertEqual(ldl.status(of: 2.4), .inRange)
        let vitaminD = try XCTUnwrap(LabReferenceRanges.range(markerKey: "vitamin_d", unit: "nmol/L", referenceText: nil))
        XCTAssertEqual(vitaminD.status(of: 30), .low)
    }

    func testAReadingInAnotherUnitGetsNoRating() {
        XCTAssertNil(LabReferenceRanges.range(markerKey: "ldl", unit: "mg/dL", referenceText: nil))
        XCTAssertNil(LabReferenceRanges.range(markerKey: "weight", unit: "kg", referenceText: nil))
    }

    func testTheWearersOwnReportWinsOverTheGeneralRange() throws {
        let own = try XCTUnwrap(LabReferenceRanges.range(markerKey: "ldl", unit: "mmol/L", referenceText: "1,0 - 4,0"))
        XCTAssertEqual(own.origin, .ownReport)
        XCTAssertEqual(own.status(of: 3.6), .inRange)
        // Even when the unit would have no general range.
        XCTAssertEqual(LabReferenceRanges.range(markerKey: "ldl", unit: "mg/dL", referenceText: "< 115")?.upper, 115)
    }

    /// The editor stores 130 mg/dL as 3.36 mmol/L and keeps the range as typed.
    func testARangeTypedInTheOtherUnitFollowsTheStoredValue() throws {
        let ldl = try XCTUnwrap(LabReferenceRanges.range(markerKey: "ldl", unit: "mmol/L", referenceText: "< 115"))
        XCTAssertEqual(ldl.origin, .ownReport)
        XCTAssertEqual(try XCTUnwrap(ldl.upper), 2.974, accuracy: 0.001)
        XCTAssertEqual(ldl.status(of: 130 / 38.67), .high)
        XCTAssertEqual(ldl.status(of: 100 / 38.67), .inRange)
        let glucose = try XCTUnwrap(LabReferenceRanges.range(markerKey: "fasting_glucose", unit: "mmol/L", referenceText: "70-99"))
        XCTAssertEqual(try XCTUnwrap(glucose.lower), 3.889, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(glucose.upper), 5.5, accuracy: 0.001)
        XCTAssertEqual(LabReferenceRanges.range(markerKey: "hdl", unit: "mmol/L", referenceText: "> 40")?.status(of: 0.9), .low)
        // Ranges already in the stored unit stay as typed, wide ones included.
        XCTAssertEqual(LabReferenceRanges.range(markerKey: "triglycerides", unit: "mmol/L", referenceText: "< 2.3")?.upper, 2.3)
        XCTAssertEqual(LabReferenceRanges.range(markerKey: "hdl", unit: "mmol/L", referenceText: "1.0-2.6")?.upper, 2.6)
        let hba1c = try XCTUnwrap(LabReferenceRanges.range(markerKey: "hba1c", unit: "mmol/mol", referenceText: "4.0 - 6.0"))
        XCTAssertEqual(try XCTUnwrap(hba1c.upper), 42.08, accuracy: 0.01)
        XCTAssertEqual(LabReferenceRanges.range(markerKey: "hba1c", unit: "mmol/mol", referenceText: "20-42")?.upper, 42)
    }

    func testABloodPressureRangeIsSplitBetweenItsTwoNumbers() {
        func range(_ key: String, _ text: String) -> LabReferenceRange? {
            LabReferenceRanges.range(markerKey: key, unit: "mmHg", referenceText: text)
        }
        XCTAssertEqual(range("bp_systolic", "< 130/80"), LabReferenceRange(lower: nil, upper: 130, origin: .ownReport))
        XCTAssertEqual(range("bp_diastolic", "< 130/80"), LabReferenceRange(lower: nil, upper: 80, origin: .ownReport))
        XCTAssertEqual(range("bp_diastolic", "90-129/60-79"), LabReferenceRange(lower: 60, upper: 79, origin: .ownReport))
        // One range typed for the upper number must not call a healthy lower number low.
        XCTAssertEqual(range("bp_systolic", "100-135")?.origin, .ownReport)
        XCTAssertEqual(range("bp_diastolic", "100-135")?.origin, .general)
    }

    func testTheReportsRangeHoldsForLaterReadingsWithoutOne() throws {
        typealias Stored = LabReferenceRanges.Stored
        func range(_ readings: [Stored]) -> LabReferenceRange? {
            LabReferenceRanges.range(markerKey: "ldl", readingsNewestFirst: readings)
        }
        let kept = try XCTUnwrap(range([Stored(unit: "mmol/L", referenceText: nil), Stored(unit: "mmol/L", referenceText: "< 4.0")]))
        XCTAssertEqual(kept.origin, .ownReport)
        XCTAssertEqual(kept.upper, 4)
        // The newest typed range wins. Until a review found it wrong, one that cannot be read was passed over: it may say
        // something else than the older one, so now nothing is judged.
        XCTAssertEqual(range([Stored(unit: "mmol/L", referenceText: "< 3.5"), Stored(unit: "mmol/L", referenceText: "< 4.0")])?.upper, 3.5)
        XCTAssertNil(range([Stored(unit: "mmol/L", referenceText: "see report"), Stored(unit: "mmol/L", referenceText: "< 3.5")]))
        // A range beside a reading in another unit says nothing about this one.
        XCTAssertEqual(range([Stored(unit: "mmol/L", referenceText: nil), Stored(unit: "g/L", referenceText: "< 1.3")])?.origin, .general)
        XCTAssertNil(range([]))
    }

    func testParsingTheCommonReportForms() {
        XCTAssertEqual(LabReferenceRanges.parse("3.5-5.1")?.lower, 3.5)
        XCTAssertEqual(LabReferenceRanges.parse("3,5 – 5,1")?.upper, 5.1)
        XCTAssertEqual(LabReferenceRanges.parse("< 3.0")?.upper, 3.0)
        XCTAssertEqual(LabReferenceRanges.parse("> 1.0")?.lower, 1.0)
        XCTAssertNil(LabReferenceRanges.parse("see report"))
        XCTAssertNil(LabReferenceRanges.parse(""))
        XCTAssertNil(LabReferenceRanges.parse(nil))
        XCTAssertNil(LabReferenceRanges.parse("5-3"))
    }
}
