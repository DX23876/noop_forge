import XCTest
@testable import StrandImport

/// Photographed and scanned sheets. `LabScans` holds what Tesseract 5 made of the invented sheets of `LabSheetsBlind4` and of
/// two others, clean and as a photo, read twice each; `Tools/lab_scans.py` draws and reads them. One value that is wrong and
/// carries no doubt is one too many.
final class LabReportScanTests: XCTestCase {
    /// Both readings of one picture; an empty line stands between them.
    static func readings(_ url: URL) throws -> [[LabScanWord]] {
        try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n\n").map { reading in
            try reading.split(separator: "\n").map { line in
                let cells = line.components(separatedBy: "\t")
                let numbers = cells.dropFirst().compactMap(Double.init)
                guard cells.count == 6, numbers.count == 5 else { throw CocoaError(.fileReadCorruptFile) }
                return LabScanWord(text: cells[0], x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3], confidence: numbers[4])
            }
        }
    }

    private struct Sum { var values = 0, right = 0, sure = 0, wrong: [String] = [] }

    private func read(_ prefix: String, readings count: Int = 2) throws -> [String: Sum] {
        var out: [String: Sum] = [:]
        let files = try FileManager.default.contentsOfDirectory(at: LabReportSheetTests.folder("LabScans"), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(prefix) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in files {
            let name = file.lastPathComponent.components(separatedBy: "."), sheet = LabReportSheetTests.folder(name[0]).appendingPathComponent(name[1] + ".txt")
            let answer = LabReport.read(scans: Array(try Self.readings(file).prefix(count)))
            var sure = answer
            sure.findings.removeAll { $0.doubts.contains(.recognition) || $0.doubts.contains(.columns) }
            let all = try LabReportSheetTests.rate(sheet, answer: answer).0, clear = try LabReportSheetTests.rate(sheet, answer: sure)
            var sum = out[name[2]] ?? Sum()
            sum.values += all.values; sum.right += all.right; sum.sure += clear.0.right; sum.wrong += clear.wrong.map { name[1] + " " + $0 }
            out[name[2]] = sum
        }
        return out
    }

    /// Ten sheets by an author who had seen neither the reader nor the other sheets.
    func testUnseenSheetsReadTwice() throws {
        let sums = try read("LabSheetsBlind4.")
        let clean = try XCTUnwrap(sums["clean"]), photo = try XCTUnwrap(sums["photo"])
        print("LABSCAN clean \(clean.right) of \(clean.values), \(clean.sure) without a question; photo \(photo.right), \(photo.sure)")
        XCTAssertEqual(clean.values, 178); XCTAssertEqual(photo.values, 178)
        XCTAssertEqual(clean.wrong, []); XCTAssertEqual(photo.wrong, [])
        XCTAssertGreaterThanOrEqual(clean.right, 168); XCTAssertGreaterThanOrEqual(photo.right, 158)
        XCTAssertGreaterThanOrEqual(clean.sure, 109); XCTAssertGreaterThanOrEqual(photo.sure, 96)
    }

    /// In one of its two readings an ESR of 11 on this photo is a 14, and the recogniser did not hesitate.
    func testADigitReadWronglyIsNeverWithoutAQuestion() throws {
        for (_, sum) in try read("LabSheetsBlind2.zh.") { XCTAssertEqual(sum.wrong, []); XCTAssertGreaterThan(sum.sure, 0) }
    }

    /// One reading has no witness.
    func testOneReadingAloneAlwaysAsks() throws {
        for (_, sum) in try read("LabSheets", readings: 1) { XCTAssertEqual(sum.sure, 0); XCTAssertEqual(sum.wrong, []); XCTAssertGreaterThan(sum.right, 0) }
    }

    /// The known limit: this sheet prints a letter O for the last nought of 140. In ink it is a nought, both readings say so, and
    /// so does the eye. Should this ever fail because nothing is wrong any more, it can go.
    func testALetterThatLooksLikeANoughtIsReadAsOne() throws {
        for (_, sum) in try read("LabSheets.unsafe-en.") { XCTAssertEqual(sum.wrong, ["unsafe-en sodium 140 mmol/L "]) }
    }

    // MARK: Small pages

    /// Cells at their place on a page whose lines rise by `lean`.
    private func page(_ lines: [[(String, Double)]], lean: Double = 0, confidence: Double = 95) -> [LabScanWord] {
        lines.enumerated().flatMap { index, line in
            line.map { LabScanWord(text: $0.0, x: $0.1, y: 100 + Double(index) * 46 + $0.1 * lean, width: Double($0.0.count) * 15, height: 30, confidence: confidence) }
        }
    }
    private let sheet: [[(String, Double)]] = [
        [("Test", 70), ("Result", 600), ("Unit", 800), ("Reference", 1000)],
        [("Sodium", 70), ("140", 600), ("mmol/L", 800), ("135-145", 1000)],
        [("Potassium", 70), ("4.2", 600), ("mmol/L", 800), ("3.5-5.1", 1000)],
        [("Creatinine", 70), ("0.92", 600), ("mg/dL", 800), ("0.70-1.20", 1000)],
    ]

    /// Another place by a hair, so that it is a second reading and not the first one again.
    private func again(_ words: [LabScanWord]) -> [LabScanWord] { words.map { var word = $0; word.x += 1; return word } }
    private func doubts(_ answer: LabReport.Answer) -> [String: Bool] {
        Dictionary(answer.findings.map { ($0.markerKey, $0.doubts.contains(.recognition)) }, uniquingKeysWith: { a, _ in a })
    }

    func testATurnedPageKeepsItsLines() {
        for lean in [-0.03, 0, 0.03] {
            let words = page(sheet, lean: lean), answer = LabReport.read(scans: [words, again(words)])
            XCTAssertEqual(answer.findings.map(\.printedValue), ["140", "4.2", "0.92"], "\(lean)")
            XCTAssertEqual(doubts(answer), ["sodium": false, "potassium": false, "creatinine": false], "\(lean)")
        }
    }

    func testALostDecimalSignAsks() {
        var damaged = sheet; damaged[2][1].0 = "42"
        // Handed back or with a question, never as it stands.
        XCTAssertNotEqual(doubts(LabReport.read(scans: [page(damaged), again(page(damaged))]))["potassium"], false)
        // Lost in one of the two readings only.
        for pair in [[page(sheet), page(damaged)], [page(damaged), page(sheet)]] {
            let answer = LabReport.read(scans: pair)
            XCTAssertEqual(doubts(answer)["potassium"], true); XCTAssertEqual(doubts(answer)["sodium"], false)
        }
    }

    func testReadingsThatDifferAsk() {
        var other = sheet; other[1][1].0 = "141"
        let answer = LabReport.read(scans: [page(sheet), page(other)])
        XCTAssertEqual(doubts(answer), ["sodium": true, "potassium": false, "creatinine": false])
    }

    func testTheSameReadingTwiceIsNoWitness() {
        XCTAssertEqual(Set(doubts(LabReport.read(scans: [page(sheet), page(sheet)])).values), [true])
    }

    func testAHesitatingRecogniserAsks() {
        let words = page(sheet, confidence: 60)
        XCTAssertEqual(Set(doubts(LabReport.read(scans: [words, again(words)])).values), [true])
    }

    func testNothingAndNonsenseAreNoResults() {
        XCTAssertTrue(LabReport.read(scans: []).findings.isEmpty); XCTAssertTrue(LabReport.read(scan: []).findings.isEmpty)
        XCTAssertTrue(LabReport.read(scan: [LabScanWord(text: "Sodium", x: .nan, y: 0, width: 1, height: 1)]).findings.isEmpty)
    }
}
