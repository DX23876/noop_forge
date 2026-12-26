import XCTest
@testable import StrandImport

final class LabReportTests: XCTestCase {
    private func shown(_ text: String, _ language: String = "en") -> [String] { LabReportSheetTests.shown(LabReport.read(text, language: language)) }

    func testAPrintedRangeRatesTheConvertedValueAndNeverTheGeneralOne() throws {
        let finding = try XCTUnwrap(LabReport.read("Kreatinin 0,92 mg/dl 0,70 - 1,20", language: "de").findings.first)
        XCTAssertEqual(finding.referenceText, "0,70 - 1,20 mg/dl")
        let range = try XCTUnwrap(LabReferenceRanges.range(markerKey: "creatinine", unit: finding.unit, referenceText: finding.referenceText))
        XCTAssertEqual(range.origin, .ownReport)
        XCTAssertEqual(range.lower!, 61.9, accuracy: 0.1); XCTAssertEqual(range.upper!, 106.1, accuracy: 0.1)
        XCTAssertEqual(range.status(of: finding.value), .inRange)
        // A unit without a certain factor rates nothing, it does not fall back to the general range.
        XCTAssertNil(LabReferenceRanges.range(markerKey: "creatinine", unit: "µmol/L", referenceText: "0,70 - 1,20 IU/l"))
        XCTAssertEqual(LabReferenceRanges.range(markerKey: "custom_platelets", unit: "10⁹/L", referenceText: "150.000 - 400.000 /µl")?.lower, 150)
        XCTAssertEqual(LabReferenceRanges.parse("bis 5,0")?.upper, 5)
        XCTAssertEqual(LabReferenceRanges.parse("0,4 à 4,0")?.upper, 4)
    }

    func testALimitIsKeptAsTextAndNeverBecomesANumber() throws {
        let finding = try XCTUnwrap(LabReport.read("CRP <0.5 mg/L <5.0").findings.first)
        XCTAssertEqual(finding.bound, .below)
        let row = finding.marker(takenAt: Date(timeIntervalSince1970: 0))
        XCTAssertNil(row.value); XCTAssertEqual(row.valueText, "<0.5 mg/L"); XCTAssertEqual(row.referenceText, "<5.0")
        let plain = try XCTUnwrap(LabReport.read("LDL cholesterol 130 mg/dL").findings.first).marker(takenAt: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(plain.value!, 130 / 38.67, accuracy: 0.001); XCTAssertEqual(plain.valueText, "130 mg/dL")
    }

    func testThePageThatAsksForOneDateGetsOnlyPlainValuesOfTheNewestColumn() {
        let result = LabReportTextImport.parse(text: "Test 01.02.2026 03.03.2026\nFerritin µg/l 40 55\nCRP mg/l 1,2 <0,5")
        XCTAssertEqual(result.candidates.map(\.markerKey), ["ferritin"])
        XCTAssertEqual(result.candidates.first?.value, 55)
        XCTAssertEqual(LabReportTextImport.parse(text: "Ferritin 55 µg/l 30 - 400").candidates.first?.referenceText, "30 - 400")
    }

    func testAnythingSuggestedAsTheDayIsWhenTheBloodWasTaken() {
        XCTAssertEqual(LabReport.read("Geb. 01.01.1980\nEntnahme: 12.03.2026\nBefund: 13.03.2026\nTSH 2,1 mU/l").suggestedDay, "2026-03-12")
        XCTAssertNil(LabReport.read("Date 03/04/2026\nTSH 2.1 mIU/L").suggestedDay)
        XCTAssertNil(LabReport.read("Geb. 01.01.1980\nTSH 2,1 mU/l").suggestedDay)
    }

    func testNoTextIsReadAsAResultByAccident() {
        for text in ["", "\n\n", "Your cholesterol was fine, see you in 6 months.", "Iron 5 times a week", "Zinc 25 mg daily", "Call 030 1234567", "K 12", "Vitamin D 2000 IU per day",
                     "Take 400 mg magnesium", "Calcium 500 mg tablets", "Page 1 of 3", "ALT + F4", "Protein 30 g per meal"] {
            XCTAssertEqual(LabReport.read(text).findings, [], text)
        }
    }

    /// Each of these was once read as a wrong value from a sheet of an unseen author.
    func testMisreadingsThatMustNotComeBack() {
        XCTAssertEqual(shown("vitamin D less than 20 ng/mL (1,2)."), [])
        XCTAssertEqual(shown("Ferritin ng/ml 15-150 4#", "de"), ["- value: Ferritin ng/ml 15-150 4#"])
        XCTAssertEqual(shown("S-Potassio mmol/L 4,S 3,5 - 5,1", "it"), ["- value: S-Potassio mmol/L 4,S 3,5 - 5,1"])
        XCTAssertEqual(shown("HDL-\nCholesterin 49 mg/dl >40", "de"), ["hdl 1.267 mmol/L ; printed 49 mg/dl ; ref >40 mg/dl"])
        XCTAssertEqual(shown("TSH\nGesamtcholesterin 190 mg/dl", "de"), ["total_cholesterol 4.913 mmol/L ; printed 190 mg/dl"])
        XCTAssertEqual(LabReport.read("Tannhauser, Ilsabe  * 17.06.1971  weiblich", language: "de").dates, [])
    }

    /// Two dates with words the reader does not know were once taken for two columns, which put every reading on a wrong day.
    func testDatesWithUnknownWordsNeverBecomeColumns() {
        let sheet = LabReport.read("Quellzeit: 12.02.2026   Nachweis am: 13.02.2026\nKalium 3,5 - 5,1 4,2 mmol/l\nNatrium 136 - 145 140 mmol/l", language: "de")
        XCTAssertEqual(sheet.dates.map(\.role), [.unknown, .unknown])
        XCTAssertNil(sheet.suggestedDay)
        XCTAssertEqual(sheet.findings.map(\.value), [4.2, 140]); XCTAssertEqual(sheet.findings.compactMap(\.day), [])
        // The date behind an earlier result belongs to that result, never to today's.
        let earlier = LabReport.read("Entnahme: 17.02.2026\nKreatinin 97 µmol/l [44 - 80] 91 (19.08.2025)", language: "de").findings
        XCTAssertEqual(earlier.map(\.day), ["2026-02-17", "2025-08-19"]); XCTAssertEqual(earlier.map(\.value), [97, 91])
    }

    func testEveryNameLeadsToAMarkerOfTheCatalogueWithAUnit() {
        for (words, name) in LabReportWords.table.names where name.key != "bun" && name.key != "bp" {
            XCTAssertNotNil(MarkerCatalog.definition(for: name.key), words.joined(separator: " "))
            if !["bp_systolic", "bp_diastolic", "resting_pulse", "weight", "height", "waist", "body_fat"].contains(name.key) { XCTAssertNotNil(LabUnits.specs[name.key], name.key) }
        }
        for key in LabUnits.specs.keys {
            let definition = MarkerCatalog.definition(for: key)
            XCTAssertNotNil(definition, key)
            if let unit = definition?.canonicalUnit, !unit.isEmpty { XCTAssertTrue(LabUnits.ids(unit).contains(LabUnits.specs[key]!.canonical), key + " " + unit) }
        }
    }
}
