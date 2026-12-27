import XCTest
@testable import StrandImport

/// The findings of a review of the lab reader (`docs/fork/handoff/review-input.md`). Invented sheets.
final class LabReviewTests: XCTestCase {
    private func value(_ answer: LabReport.Answer, _ key: String) -> [String] {
        answer.findings.filter { $0.markerKey == key }.map { $0.printedValue + ($0.doubts.isEmpty ? "" : "?") }
    }

    // MARK: 8

    /// Today's result has no day of its own; the earlier column has one. The earlier one must not win for that.
    func testTheEarlierColumnIsNotOfferedAsToday() {
        let sheet = "Datum: 14.11.2025\nUntersuchung Ergebnis Einheit Referenz Vorbefund\n19.08.2025\nKreatinin 0,92 mg/dl 0,70 - 1,20 1,05"
        let offered = LabReportTextImport.parse(text: sheet).candidates.filter { $0.markerKey == "creatinine" }
        XCTAssertEqual(offered.map(\.printed), ["0,92 mg/dl"])
        let beside = "Datum: 14.11.2025\nVorbefund 19.08.2025\nKreatinin 0,92 mg/dl 0,70 - 1,20 1,05"
        XCTAssertEqual(LabReportTextImport.parse(text: beside).candidates.filter { $0.markerKey == "creatinine" }.map(\.printed), ["0,92 mg/dl"])
    }

    // MARK: 9

    func testDoubtsReachThePage() throws {
        let glucose = try XCTUnwrap(LabReportTextImport.parse(text: "Glucose 142 mg/dl").candidates.first)
        XCTAssertEqual(glucose.doubts, [.fasting])
        XCTAssertEqual(glucose.line, "Glucose 142 mg/dl")
        XCTAssertEqual(LabReportTextImport.parse(text: "Ferritin 55 µg/l 30 - 400").candidates.first?.doubts, [])
    }

    // MARK: 11

    /// A range that is printed but not understood judges nothing; the general one must not step in for it.
    func testAPrintedRangeIsReadOrNothingIsJudged() {
        func range(_ key: String, _ unit: String, _ text: String) -> LabReferenceRange? { LabReferenceRanges.range(markerKey: key, unit: unit, referenceText: text) }
        XCTAssertEqual(range("vitamin_b12", "ng/L", "200 - 1,000")?.upper, 1000)
        XCTAssertEqual(range("vitamin_b12", "ng/L", "200 - 1.000")?.upper, 1000)
        XCTAssertEqual(range("vitamin_b12", "ng/L", "< 1.000")?.upper, 1000)
        XCTAssertEqual(range("tsh", "mIU/L", "0.400 - 4.000")?.upper, 4)
        XCTAssertEqual(range("tsh", "mIU/L", "< 4.000")?.upper, 4)
        for (text, upper) in [("less than 4.1", 4.1), ("under 4.1", 4.1), ("below 4.1", 4.1), ("max. 4,1", 4.1), ("unter 4,1", 4.1), ("меньше 4,1", 4.1), ("menor de 4,1", 4.1),
                              ("inférieur à 4,1", 4.1), ("inferiore a 4,1", 4.1), ("inferior a 4,1", 4.1), ("poniżej 4,1", 4.1), ("小于4.1", 4.1), ("低於4.1", 4.1)] {
            let read = range("ldl", "mmol/L", text)
            XCTAssertEqual(read?.upper, upper, text); XCTAssertNil(read?.lower, text); XCTAssertEqual(read?.origin, .ownReport, text)
        }
        for text in ["more than 1.2", "above 1.2", "über 1,2", "больше 1,2", "mayor de 1,2", "supérieur à 1,2", "superiore a 1,2", "superior a 1,2", "powyżej 1,2", "大于1.2", "min. 1,2"] {
            XCTAssertEqual(range("hdl", "mmol/L", text)?.lower, 1.2, text)
        }
        for text in ["see report", "siehe Befund 3", "5-3", "Männer 1,0 - 3,0 Frauen 1,1 - 3,3"] { XCTAssertNil(range("ldl", "mmol/L", text), text) }
        XCTAssertEqual(range("ldl", "mmol/L", " ")?.origin, .general)
        XCTAssertEqual(range("ldl", "mmol/L", "-")?.origin, .general)
        // The newest reading with a printed range decides, readable or not.
        typealias Stored = LabReferenceRanges.Stored
        XCTAssertNil(LabReferenceRanges.range(markerKey: "ldl", readingsNewestFirst: [Stored(unit: "mmol/L", referenceText: "siehe Rückseite"), Stored(unit: "mmol/L", referenceText: "< 3,0")]))
    }

    // MARK: 22

    func testABirthdayIsNoSamplingDay() {
        let table = LabReport.read("Name Geburtsdatum Entnahme\nMüller 17.06.1971 12.11.2025\nFerritin 55 µg/l 30 - 400\nKalium 4,1 mmol/l 3,5 - 5,1", language: "de")
        XCTAssertEqual(table.suggestedDay, "2025-11-12")
        XCTAssertFalse(table.dates.contains { $0.day == "1971-06-17" })
        XCTAssertEqual(value(table, "ferritin"), ["55"])
        XCTAssertNil(LabReport.read("Anna Müller 17.06.1971\nFerritin 55 µg/l", language: "de").suggestedDay)
        let short = LabReport.read("Müller 17.06.71\nFerritin 55 µg/l", language: "de")
        XCTAssertFalse(short.dates.contains { ($0.day ?? "") > "2030" })
        XCTAssertNil(short.suggestedDay)
        // Without any label: decades lie between a birthday and the sheet.
        let bare = LabReport.read("Müller 17.06.1971 12.11.2025\nFerritin 55 µg/l", language: "de")
        XCTAssertEqual(value(bare, "ferritin"), ["55"])
        XCTAssertFalse(bare.dates.contains { $0.day == "1971-06-17" })
        XCTAssertNil(LabReport.read("Entnahme 12.11.2091\nFerritin 55 µg/l", language: "de").suggestedDay)
    }

    // MARK: 23

    func testCellsPerMicrolitreAreWholeNumbers() {
        let answer = LabReport.read("Creatinine 0.92 mg/dl\nHaemoglobin 14.2 g/dl\nPotassium 4.1 mmol/l\nNeutrophile 3.400 /µl 1.500 - 7.500", language: "de")
        XCTAssertEqual(answer.findings.first { $0.markerKey == "custom_neutrophils" }?.value, 3.4)
    }

    // MARK: 24

    func testOneValueUnderAnEarlierColumnIsAsked() {
        let sheet = "Entnahme 14.11.2025\nUntersuchung Ergebnis Einheit Referenz Vorbefund\n19.08.2025\nKreatinin 0,92 mg/dl 0,70 - 1,20 1,05\nFerritin 61 µg/l 30 - 400"
        XCTAssertEqual(LabReport.read(sheet, language: "de").findings.first { $0.markerKey == "ferritin" }?.doubts, [.columns])
    }

    // MARK: 27

    func testTwoPeopleInOneTextAreReported() {
        let one = "Geb. 17.06.1971 Entnahme 12.11.2025\nFerritin 55 µg/l"
        XCTAssertFalse(LabReport.read(one, language: "de").severalPeople)
        XCTAssertTrue(LabReport.read(one + "\nGeb. 03.02.1999 Entnahme 12.11.2025\nKalium 4,1 mmol/l", language: "de").severalPeople)
        XCTAssertTrue(LabReportTextImport.parse(text: one + "\nGeb. 03.02.1999 Entnahme 12.11.2025\nKalium 4,1 mmol/l").severalPeople)
    }

    // MARK: 28, 29

    func testWholeBloodAndAMisreadUnit() {
        let whole = LabReport.read("Magnesium Vollblut 1,45 mmol/l", language: "de")
        XCTAssertEqual(whole.findings, []); XCTAssertEqual(whole.unassigned.map(\.reason), [.kind])
        XCTAssertEqual(LabReport.read("HbA1c Vollblut 38 mmol/mol", language: "de").findings.count, 1)
        XCTAssertEqual(LabReport.read("Kreatinin 0,92 mg/l", language: "de").findings, [])
    }

    func testAnEndlessLineIsNotReadForMinutes() {
        let started = Date()
        let answer = LabReport.read(String(repeating: "Ferritin 55 µg/l Kalium 4,1 mmol/l ", count: 6000), language: "de")
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        XCTAssertEqual(answer.findings, [])
        XCTAssertEqual(answer.unassigned.map(\.reason), [.several])
    }

    // MARK: found with the third unseen set

    private func brief(_ text: String) -> [String] {
        LabReport.read(text, language: "en").findings.map { "\($0.markerKey) \($0.bound.map { "\($0) " } ?? "")\($0.printedValue) \($0.printedUnit)\($0.flag.map { " \($0)" } ?? "")\($0.doubts.isEmpty ? "" : " ?")" }
    }

    /// Whole numbers were taken for running numbers and disappeared without a word.
    func testANameAboveItsValue() {
        XCTAssertEqual(brief("""
            Urea and electrolytes
            Serum sodium
            139 mmol/L [133 - 146]
            Serum potassium
            Sample haemolysed, not reported
            Serum creatinine
            74 umol/L [59 - 104]
            eGFR (CKD-EPI)
            > 90 mL/min/1.73m2
            Serum TSH level
            5.8 mU/L [0.3 - 4.2] Above high reference limit
            """), ["sodium 139 mmol/L", "creatinine 74 umol/L", "egfr above > 90 mL/min/1.73m2", "tsh 5.8 mU/L high"])
    }

    func testCodesInFrontAndTheTwoEndsOfTheRangeInColumns() {
        XCTAssertEqual(brief("""
            Kod   Badanie                    Wynik         Jedn.       Wart. ref. dolna   górna
            C55   Neutrofile %               71,0   H      %           45,0               70,0
            C55   Neutrofile                 8,41   H      tys/µl      1,80               7,70
            C55   Limfocyty                  2,19          tys/µl      1,00               4,50
            """), ["custom_neutrophils_pct 71,0 % high", "custom_neutrophils 8,41 tys/µl high", "custom_lymphocytes 2,19 tys/µl"])
    }

    func testAShareAndACountOnOneLine() {
        XCTAssertEqual(brief("Polynucléaires neutrophiles .  54,2 %   3,21 G/L   (1,80 à 7,50)\nHémoglobine .......... 13,1 g/dL (11,5 à 16,0)"),
                       ["custom_neutrophils_pct 54,2 %", "custom_neutrophils 3,21 G/L", "haemoglobin 13,1 g/dL"])
    }
}
