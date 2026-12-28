import XCTest
@testable import StrandCore

/// The readers of typed, pasted and answered text get what nobody planned for. Whatever comes, they answer; a crash here
/// would close the app on a wearer's own words, and again each time the stored text is read.
final class BrokenTextTests: XCTestCase {
    private let rounds = ProcessInfo.processInfo.environment["BROKEN_TEXT_ROUNDS"].flatMap(Int.init) ?? 400
    private static let pieces = ["coffee", "Kaffee um halb acht", "500 ml water", "weighed 81.4 this morning", "slept badly, headache", "30 minutes easy bike yesterday evening",
        "zwei Eier und 200 g Quark", "deux oeufs", "dos huevos", "due uova", "dwa jajka", "\u{0434}\u{0432}\u{0430} \u{044F}\u{0439}\u{0446}\u{0430}", "\u{4E24}\u{4E2A}\u{9E21}\u{86CB}", "yesterday", "last monday", "in 2 hours",
        "remind me", "Your HRV was 54 ms", "Recovery 73%", "from 22:10 to 6:45", "Zone 2", "am 24. Dezember", "- 80 kg", "| Tag | HRV |", "**7 h 12 min**", "bpm", "kcal",
        "Ingredients:", "1/2 cup flour", "serves 4", "for 3 people", "\u{516C}\u{65A4}", "\u{4E8C}\u{5341}\u{4E94}"]
    private static let languages = ["en", "de", "es", "fr", "it", "pt", "pl", "ru", "zh", "xx", ""]

    func testTypedLinesAlwaysGetAnAnswer() {
        var text = BrokenText(1), calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        // Half an hour before the clocks go forward: a time that does not exist is among the answers.
        let now = Date(timeIntervalSince1970: 1_774_744_200)
        for i in 0..<rounds {
            let line = text.text(Self.pieces), language = Self.languages[i % Self.languages.count]
            _ = QuickLine.read(line, language: language, now: now, calendar: calendar, pounds: i % 2 == 0)
        }
    }

    func testFoodTextsAlwaysGetAnAnswer() {
        var text = BrokenText(2)
        for i in 0..<rounds {
            let line = text.text(Self.pieces), language = Self.languages[i % Self.languages.count]
            _ = FoodPhrase.parse(line, language: language)
            _ = FoodRecipeText.parse(line, language: language)
            _ = FoodBlockFormat.parse(line)
        }
    }

    func testCoachRepliesAreCheckedWhateverTheySay() {
        var text = BrokenText(3)
        for i in 0..<rounds {
            let reply = text.text(Self.pieces), language = Self.languages[i % Self.languages.count]
            let evidence = CoachFigureCheck.Evidence(context: text.text(Self.pieces), tools: [text.text(Self.pieces)], wearer: [text.text(Self.pieces)])
            let result = CoachFigureCheck.check(reply: reply, language: language, evidence: evidence, today: "2026-12-28", wide: i % 2 == 0)
            let marks = CoachFigureMarks.marks(result, reply: reply)
            _ = CoachFigureMarks.shown(reply, marks)
        }
    }

    /// A theme file someone sent, a font someone picked: any byte may be wrong.
    func testBrokenThemeAndFontFilesAreRefusedNotFollowed() throws {
        var random = BrokenText(4)
        let theme = Data(##"{"schemaVersion":1,"id":"a","name":"A","accent":{"light":"#FF4D00","dark":"#FF4D0080"},"trail":{"style":"ember","width":28},"fonts":{"text":"Inter"}}"##.utf8)
        var font = Data([0, 1, 0, 0, 0, 3, 0, 16, 0, 1, 0, 0])
        for tag in ["name", "OS/2", "head"] { font += Data(tag.utf8) + Data([0, 0, 0, 0, 0, 0, 0, 60, 0, 0, 0, 40]) }
        font += Data(repeating: 1, count: 120)
        for _ in 0..<rounds {
            for (kind, original) in [theme, font].enumerated() {
                var bytes = [UInt8](original)
                for _ in 0...random.next(6) { bytes[random.next(bytes.count)] = UInt8(random.next(256)) }
                if random.next(4) == 0 { bytes.removeLast(random.next(bytes.count)) }
                if kind == 0 { _ = ThemeDocument.validate(Data(bytes), knownFontFamilies: ["Inter"], reservedIds: []) } else { _ = try? FontFileInfo.read(Data(bytes)) }
            }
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
