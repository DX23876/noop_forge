import XCTest
@testable import StrandImport

/// Whole invented sheets, one per language and some for each way a table can break. `LabSheets/README.txt` explains the
/// notation. The sheets were written before the reader.
final class LabReportSheetTests: XCTestCase {
    /// Shorter names the sheets use for four catalogue keys.
    private static let names = ["alp": "alkaline_phosphatase", "ck": "creatine_kinase", "bilirubin_total": "total_bilirubin", "bilirubin_direct": "direct_bilirubin"]

    static func folder(_ name: String) -> URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(name) }

    static func number(_ value: Double) -> String { String(format: "%.4g", value) }

    static func shown(_ answer: LabReport.Answer) -> [String] {
        var out: [String] = []
        if !answer.dates.isEmpty {
            out.append("dates: " + answer.dates.map { $0.role.rawValue + " " + ($0.day ?? $0.text + " unclear") }.joined(separator: ", "))
        }
        for finding in answer.findings {
            let key = finding.markerKey.replacingOccurrences(of: "custom_", with: "")
            var parts = [key + " " + (finding.bound.map { $0 == .below ? "<" : ">" } ?? "") + number(finding.value) + (finding.unit.isEmpty ? "" : " " + finding.unit)]
            if finding.converted { parts.append("printed " + finding.printedValue + " " + finding.printedUnit) }
            if let reference = finding.referenceText { parts.append("ref " + reference) }
            if let flag = finding.flag { parts.append("flag " + (flag == .high ? "H" : flag == .low ? "L" : "*")) }
            if let day = finding.day { parts.append("day " + day) }
            out.append((parts + finding.doubts.map { "?" + $0.rawValue }).joined(separator: " ; "))
        }
        for line in answer.unassigned { out.append("- " + line.reason.rawValue + ": " + line.line.split(whereSeparator: { $0.isWhitespace || $0 == "|" }).joined(separator: " ")) }
        return out
    }

    /// - Returns: expected lines met, expected lines, and what differs.
    static func compare(_ url: URL) throws -> (right: Int, all: Int, wrong: [String]) {
        let text = try String(contentsOf: url, encoding: .utf8)
        let halves = text.components(separatedBy: "=== expected\n")
        let expected = halves[1].split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") }.map { line -> String in
            guard let space = line.firstIndex(of: " "), let name = names[String(line[..<space])] else { return line }
            return name + line[space...]
        }
        var got = shown(LabReport.read(halves[0], language: "en")), wrong: [String] = [], right = 0
        for line in expected { if let index = got.firstIndex(of: line) { got.remove(at: index); right += 1 } else { wrong.append("missing  " + line) } }
        return (right, expected.count, wrong + got.map { "not asked " + $0 })
    }

    private func check(_ folder: String) throws {
        let files = try FileManager.default.contentsOfDirectory(at: Self.folder(folder), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "txt" && $0.lastPathComponent != "README.txt" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let (right, all, wrong) = try Self.compare(file)
            print("sheet \(file.deletingPathExtension().lastPathComponent) \(right)/\(all)")
            XCTAssertEqual(wrong, [], file.lastPathComponent)
        }
    }

    func testEverySheet() throws { try check("LabSheets") }

    /// Written by an author who had not seen the reader, after it was finished.
    func testEveryBlindSheet() throws { try check("LabSheetsBlind") }

    /// By the same author, after the reader had learned from the first set.
    func testEverySheetOfTheSecondBlindSet() throws { try check("LabSheetsBlind2") }

}
