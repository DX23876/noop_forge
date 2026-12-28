import XCTest
@testable import StrandTraining

/// What a recogniser hands over is a guess: a spoken set is read or asked about, whatever the words are.
final class BrokenSpokenSetTests: XCTestCase {
    private let rounds = ProcessInfo.processInfo.environment["BROKEN_TEXT_ROUNDS"].flatMap(Int.init) ?? 400
    private static let pieces = ["bench press", "80 kilos", "eight reps", "twenty five", "achtundzwanzig Komma f\u{00FC}nf", "Bankdr\u{00FC}cken", "anderthalb", "quatre-vingt-dix-sept",
        "sentadilla", "ottanta", "osiemdziesi\u{0105}t", "\u{0432}\u{043E}\u{0441}\u{0435}\u{043C}\u{044C}\u{0434}\u{0435}\u{0441}\u{044F}\u{0442}", "\u{516B}\u{5341}\u{516C}\u{65A4}", "same again", "one more", "RIR 2", "RPE 8.5", "point", "and a half", "minus", "two minutes",
        "pounds", "lb", "set", "times", "warm up", "hundred", "thousand", "oitenta e cinco"]
    private static let languages = ["en", "de", "es", "fr", "it", "pt", "pl", "ru", "zh", ""]

    /// A recogniser that hears a phone number wrote twenty digits after a point, and the app closed on it.
    func testTwentyDigitsAfterAPointAreNoCrash() {
        let context = SpokenSet.Context(language: "en", unit: .kg, exercises: Array(TrainingStarterCatalog.exercises.prefix(5)), currentExerciseId: nil)
        for said in ["80.99999999999999999999 kilos 8 reps", "80 point 99999999999999999999", "no 99999999999999999999", "8 reps, no, 99999999999999999999 reps"] {
            _ = SpokenSet.read(said, context: context)
        }
    }

    func testAnySentenceGetsAnAnswer() {
        var text = BrokenText(7)
        let exercises = Array(TrainingStarterCatalog.exercises.prefix(60))
        for i in 0..<rounds {
            let context = SpokenSet.Context(language: Self.languages[i % Self.languages.count], unit: i % 2 == 0 ? .kg : .lb, exercises: exercises,
                                            currentExerciseId: i % 3 == 0 ? nil : exercises[i % exercises.count].id)
            let first = text.text(Self.pieces)
            _ = SpokenSet.read(first, context: context)
            if i % 5 == 0 { _ = SpokenSet.read(alternatives: [first, text.text(Self.pieces), ""], context: context) }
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
