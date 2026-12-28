import XCTest
@testable import StrandImport

/// A photographed or pasted lab report is the least orderly text the app reads: whatever stands there, the reader answers.
final class BrokenLabReportTests: XCTestCase {
    private let rounds = ProcessInfo.processInfo.environment["BROKEN_TEXT_ROUNDS"].flatMap(Int.init) ?? 400
    private static let pieces = ["Glucose", "Glukose (N\u{00FC}chtern)", "mg/dl", "mmol/l", "Ferritin", "HbA1c", "LDL-Cholesterin", "< 0.5", "> 90", "3,5 - 5,1", "[70 - 99]", "Referenzbereich",
        "Date: 12/03/2026", "Entnahme 03.12.2026 08:15", "H", "+", "Hemoglobin", "10^3/\u{00B5}L", "x10E9/L", "TSH", "Vitamin D", "nmol/L", "\u{0413}\u{043B}\u{044E}\u{043A}\u{043E}\u{0437}\u{0430}", "\u{8840}\u{7CD6}", "Patient: A", "%"]
    private static let languages = ["en", "de", "es", "fr", "it", "pt", "pl", "ru", "zh", ""]

    func testAnyTextGetsAnAnswer() {
        var text = BrokenText(5)
        let now = Date(timeIntervalSince1970: 1_798_416_000)
        for i in 0..<rounds {
            let report = (0...text.next(5)).map { _ in text.text(Self.pieces) }.joined(separator: "\n")
            _ = LabReport.read(report, language: Self.languages[i % Self.languages.count], now: now)
            _ = LabReportTextImport.parse(text: report)
        }
    }

    /// One word far off the page among flat ones: its row number did not fit a whole number.
    func testAWordFarOffThePageIsNoCrash() {
        let words = [LabScanWord(text: "Glucose", x: 0.1, y: 1e9, width: 0.1, height: 1e-12), LabScanWord(text: "90 mg/dl", x: 0.4, y: 0.2, width: 0.1, height: 1e-12)]
        _ = LabReport.read(scan: words, now: Date(timeIntervalSince1970: 1_798_416_000))
    }

    func testAnyScanGetsAnAnswer() {
        var text = BrokenText(6)
        let now = Date(timeIntervalSince1970: 1_798_416_000)
        let odd: [Double] = [0, 0, 0.1, 0.5, 1, -0.2, 1e9, 1e-12, .nan, .infinity]
        // A page of words takes a few hundredths of a second, so fewer of them.
        for i in 0..<max(1, rounds / 10) {
            let words = (0...text.next(20)).map { _ in
                LabScanWord(text: text.text(Self.pieces), x: text.next(4) == 0 ? odd[text.next(odd.count)] : Double(text.next(100)) / 100,
                            y: text.next(4) == 0 ? odd[text.next(odd.count)] : Double(text.next(40)) / 40,
                            width: text.next(6) == 0 ? odd[text.next(odd.count)] : 0.1, height: text.next(6) == 0 ? odd[text.next(odd.count)] : 0.02, page: text.next(3))
            }
            _ = LabReport.read(scan: words, language: Self.languages[i % Self.languages.count], now: now)
        }
    }
}

/// Broken text from real pieces, the same on every run: cut words, digits of other scripts, signs beside each other,
/// joined characters and line ends.
private struct BrokenText {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next(_ below: Int) -> Int {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(max(1, below)))
    }

    static let signs = ["", " ", " ", "\n", "\t", ".", ",", ":", "/", "-", "\u{2013}", "\u{2212}", "%", "(", ")", "\"", "'", "\u{2019}", "=", "x", "\u{00D7}", "+",
                        "\u{00BD}", "\u{00B2}", "\u{FF11}\u{FF12}", "\u{0663}", "\u{0301}", "\u{200D}", "\u{FE0F}", "\u{1F4AA}\u{1F3FD}", "\u{0130}", "\u{00DF}", "\u{0}", "\u{202E}", "\r\n", "|", "*", "#"]
    static let numbers = ["0", "1", "7", "12", "007", "80", "24.12.", "31/02/2026", "25:99", "7:5", "1,5", "1.234,56", "1,234.5", ".5", "5.", "99999999999999999999",
                          "9223372036854775807", "1e400", "-0", "3x12", "3 x 12", "100000000000 g", "0:00", "24:00", "2026-13-45", "12.5%"]

    mutating func text(_ pieces: [String]) -> String {
        var out = ""
        for _ in 0..<(1 + next(14)) {
            switch next(6) {
            case 0, 1: out += pieces[next(pieces.count)]
            case 2: out += Self.numbers[next(Self.numbers.count)]
            case 3:
                let piece = Array(pieces[next(pieces.count)].unicodeScalars)
                if !piece.isEmpty { let a = next(piece.count), b = a + next(piece.count - a + 1); out.unicodeScalars.append(contentsOf: piece[a..<b]) }
            default: out += Self.signs[next(Self.signs.count)]
            }
            if next(3) > 0 { out += " " }
        }
        return out
    }
}
