import XCTest
@testable import StrandTraining

/// The phrases of `Phrases/spoken-sets.txt`, which were written before the reader, each against its expected answer.
final class SpokenSetTests: XCTestCase {
    struct Phrase { var language, context, text, expected: String }

    static func phrases(_ file: String) throws -> [Phrase] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Phrases/\(file).txt")
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("#") }.map { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return Phrase(language: parts[0], context: parts[1], text: parts[2], expected: parts[3])
        }
    }

    static func context(_ name: String, language: String) -> SpokenSet.Context {
        let bench = "noop:barbell-bench-press"
        func make(_ id: String?, _ last: NativeWorkoutSet?, _ unit: SpokenSet.WeightUnit = .kg) -> SpokenSet.Context {
            SpokenSet.Context(language: language, unit: unit, exercises: TrainingStarterCatalog.exercises, currentExerciseId: id, lastSet: last)
        }
        switch name {
        case "b": return make(bench, NativeWorkoutSet(index: 0, weightKg: 80, reps: 8, isCompleted: true))
        case "l": return make(bench, NativeWorkoutSet(index: 0, weightKg: 185 * 0.45359237, reps: 5, isCompleted: true), .lb)
        case "p": return make("noop:pull-up", NativeWorkoutSet(index: 0, reps: 10, isCompleted: true))
        case "k": return make("noop:plank", NativeWorkoutSet(index: 0, durationS: 45, isCompleted: true))
        case "n": return make(bench, nil)
        default: return make(nil, nil)
        }
    }

    static func short(_ value: Double) -> String { value == value.rounded() ? String(Int(value)) : String(value) }

    static func shown(_ answer: SpokenSet.Answer) -> String {
        guard let p = answer.proposal else { return "no" }
        func mark(_ origin: SpokenSet.Origin) -> String { origin == .said ? "" : origin == .lastSet ? "~" : "^" }
        var out: [String] = []
        if p.kind == .correctsLast { out.append("fix") }
        if p.warmup { out.append("warmup") }
        if p.exerciseWasNamed { out.append(p.exerciseChoices.isEmpty ? "ex=\(p.exercise?.id ?? "")" : "ex?") }
        if let w = p.weight { out.append(mark(w.origin) + short(w.amount) + w.unit.rawValue) }
        if p.bodyweightOnly { out.append("bw") }
        if let r = p.reps { out.append(mark(r.origin) + "x\(r.value)") }
        if let r = p.leftReps { out.append(mark(r.origin) + "L\(r.value)") }
        if let r = p.rightReps { out.append(mark(r.origin) + "R\(r.value)") }
        if let e = p.effort { out.append("@\(short(e.value))\(e.scale.rawValue)") }
        if let s = p.seconds { out.append(mark(s.origin) + "\(s.value)s") }
        if let m = p.metres { out.append("\(short(m))m") }
        // The page asks for the exercise anyway when several fit, so the phrase file does not repeat it.
        out += p.missing.filter { !($0 == .exercise && !p.exerciseChoices.isEmpty) }.map { "?\($0.rawValue)" }
        return out.joined(separator: " ")
    }

    func testEveryPhrase() throws { try check("spoken-sets", atLeast: 360) }

    /// Phrases by somebody who had not seen the reader.
    func testTheBlindPhrases() throws { try check("spoken-sets-blind", atLeast: 250) }

    /// A second set, written after the reader had learned from the first.
    func testTheSecondBlindPhrases() throws { try check("spoken-sets-blind-2", atLeast: 115) }

    /// The findings of a review, each with the answer a careful listener would give.
    func testTheReviewedPhrases() throws { try ask("spoken-sets-review", atLeast: 80, best: 81) }

    /// What matters most: a set that is wrong and carries no doubt is saved with one tap. None, over every phrase there is.
    func testNoWrongSetIsClear() throws {
        for file in ["spoken-sets", "spoken-sets-blind", "spoken-sets-blind-2", "spoken-sets-review", "spoken-sets-hard", "spoken-sets-hard-2", "spoken-sets-hard-3", "spoken-sets-hard-4", "spoken-sets-hard-5"] {
            let count = try Self.count(file)
            XCTAssertEqual(count.wrongAndClear, [], file)
        }
    }

    /// "Ten kilos heavier than usual" is no load of ten kilos, in any language.
    func testAComparisonWithAnotherDayIsNoLoad() {
        for (language, said) in [("en", "ten kilos heavier than usual, five reps"), ("de", "zehn Kilo schwerer als sonst, fünf Wiederholungen"), ("es", "diez kilos más que de costumbre, cinco repeticiones"),
                                 ("fr", "dix kilos de plus que d'habitude, cinq répétitions"), ("it", "dieci chili in più del solito, cinque ripetizioni"), ("pt-PT", "dez quilos a mais do que o costume, cinco repetições"),
                                 ("pl", "dziesięć kilo więcej niż zwykle, pięć powtórzeń"), ("ru", "на десять килограмм тяжелее чем обычно, пять повторений"),
                                 ("zh", "比平时重了十公斤 推了五个"), ("zh", "比上周轻了五公斤 做了八个"), ("zh-Hant", "比平時重了十公斤 推了五下")] {
            for context in ["b", "k"] {
                guard let found = SpokenSet.read(said, context: Self.context(context, language: language)).proposal else { continue }
                XCTAssertTrue(found.certainty != .clear || !found.missing.isEmpty || !found.notRecorded.isEmpty, "\(language) \(context) \(said)")
            }
        }
    }

    /// Difficult phrases by an author who had not seen the reader.
    func testTheDifficultPhrases() throws { try ask("spoken-sets-hard", atLeast: 30, best: 30) }

    /// Four sets by authors who had not seen the reader either; it learned from each only after it had been measured on it
    /// (`docs/fork/handoff/core-input.md`).
    func testTheLaterDifficultPhrases() throws {
        try ask("spoken-sets-hard-2", atLeast: 50, best: 48)
        try ask("spoken-sets-hard-3", atLeast: 50, best: 47)
        try ask("spoken-sets-hard-4", atLeast: 50, best: 49)
        try ask("spoken-sets-hard-5", atLeast: 50, best: 33)
    }

    /// Right, asked (refused, or offered with a doubt or a gap), and wrong without any doubt.
    static func count(_ file: String) throws -> (right: Int, asked: [String], wrongAndClear: [String]) {
        var right = 0, asked: [String] = [], wrong: [String] = []
        for phrase in try phrases(file) {
            let answer = SpokenSet.read(phrase.text, context: context(phrase.context, language: phrase.language)), got = shown(answer)
            let line = "\(phrase.language) \(phrase.context) \"\(phrase.text)\": \(phrase.expected), got \(got)"
            let doubted = answer.proposal.map { $0.certainty != .clear || !$0.missing.isEmpty || !$0.notRecorded.isEmpty } ?? true
            if got == phrase.expected || (phrase.expected == "ask" && doubted) { right += 1 } else if doubted { asked.append(line) } else { wrong.append(line) }
        }
        return (right, asked, wrong)
    }

    private func ask(_ file: String, atLeast: Int, best: Int) throws {
        let count = try Self.count(file)
        print("ASKED \(file): right \(count.right), asked \(count.asked.count), wrong and clear \(count.wrongAndClear.count)")
        for line in count.asked { print("ASKED \(line)") }
        XCTAssertEqual(count.wrongAndClear, [])
        XCTAssertGreaterThanOrEqual(count.right, best)
        XCTAssertGreaterThanOrEqual(count.right + count.asked.count + count.wrongAndClear.count, atLeast)
    }

    private func check(_ file: String, atLeast: Int) throws {
        let phrases = try Self.phrases(file)
        var right: [String: Int] = [:], all: [String: Int] = [:], wrong: [String] = []
        for phrase in phrases {
            let got = Self.shown(SpokenSet.read(phrase.text, context: Self.context(phrase.context, language: phrase.language)))
            all[phrase.language, default: 0] += 1
            if got == phrase.expected { right[phrase.language, default: 0] += 1 }
            else { wrong.append("\(phrase.language) \(phrase.context) \"\(phrase.text)\": expected \(phrase.expected), got \(got)") }
        }
        print(all.keys.sorted().map { "\($0) \(right[$0] ?? 0)/\(all[$0]!)" }.joined(separator: ", "))
        XCTAssertEqual(wrong, [], "\(phrases.count - wrong.count) of \(phrases.count) right")
        XCTAssertGreaterThan(phrases.count, atLeast)
    }

    private func read(_ text: String, _ context: String = "b", _ language: String = "en") -> SpokenSet.Answer {
        SpokenSet.read(text, context: Self.context(context, language: language))
    }

    func testPoundsAreStoredExactlyAndKeepWhatWasSaid() throws {
        let weight = try XCTUnwrap(read("185 for 5", "l").proposal?.weight)
        XCTAssertEqual(weight.kg, 185 * 0.45359237, accuracy: 1e-9)
        XCTAssertEqual(weight.amount, 185)
        XCTAssertEqual(weight.unit, .lb)
        // Kilograms said by somebody who uses pounds stay kilograms.
        XCTAssertEqual(read("80 kilos for 5", "l").proposal?.weight?.unit, .kg)
    }

    func testWhyASentenceWasRefused() {
        XCTAssertEqual(read("same again", "n"), .notUnderstood(.noLastSet))
        XCTAssertEqual(read("last one was 7", "n"), .notUnderstood(.noLastSet))
        XCTAssertEqual(read("8"), .notUnderstood(.unclearNumber))
        XCTAssertEqual(read("3 sets of 10"), .notUnderstood(.severalSets))
        XCTAssertEqual(read("RPE 14"), .notUnderstood(.outOfRange))
        XCTAssertEqual(read("5000 kilos for 8"), .notUnderstood(.outOfRange))
        XCTAssertEqual(read("20 Pfund für 8", "b", "de"), .notUnderstood(.unclearUnit))
        XCTAssertEqual(read(""), .notUnderstood(.empty))
        XCTAssertEqual(read("the dog ate 8 kilos"), .notUnderstood(.unknownWords))
        XCTAssertEqual(read("what is 80 for 8"), .notUnderstood(.notASet))
    }

    func testAPoundMeansAPoundWhereTheWearerUsesPounds() {
        XCTAssertEqual(read("20 Pfund für 8", "l", "de").proposal?.weight?.unit, .lb)
    }

    func testAssumptionsAreMarked() {
        XCTAssertEqual(read("80 kilos for 8").proposal?.certainty, .clear)
        XCTAssertEqual(read("80 8").proposal?.certainty, .likely)
        XCTAssertEqual(Self.shown(read("80 8")), "80kg x8")
        XCTAssertEqual(Self.shown(read("8 82.5")), "82.5kg x8")
    }

    func testEachSideAndTheOtherMeasures() {
        XCTAssertEqual(Self.shown(read("20 kilos 8 left 7 right")), "20kg L8 R7 ?reps")
        XCTAssertEqual(Self.shown(read("farmer carry 40 metres", "0")), "ex=noop:farmer-carry 40m")
        XCTAssertEqual(Self.shown(read("1:30", "k")), "90s")
        XCTAssertEqual(Self.shown(read("one minute 15", "k")), "75s")
        // Repetitions said for a held exercise are handed back as not recorded, and the time is still missing.
        XCTAssertEqual(read("12 reps", "k").proposal?.notRecorded, [.reps])
        XCTAssertEqual(read("12 reps", "k").proposal?.missing, [.seconds])
    }

    func testAlternativesThatAgreeAreOneAndThatDisagreeAreAsked() {
        let context = Self.context("b", language: "en")
        let same = SpokenSet.read(alternatives: ["80 kilos for ate", "80 kilos for 8", "eighty kilos for eight"], context: context)
        XCTAssertEqual(same.map(Self.shown), ["80kg x8"])
        let differ = SpokenSet.read(alternatives: ["80 kilos for 8", "18 kilos for 8"], context: context)
        XCTAssertEqual(differ.map(Self.shown), ["80kg x8", "18kg x8"])
        XCTAssertEqual(SpokenSet.read(alternatives: ["hello there"], context: context), [.notUnderstood(.unknownWords)])
    }

    /// The open exercise is meant when its name fits; the wearer's own choice of names decides between equals.
    func testTheNameAgainstTheWholeCatalogue() throws {
        let all = TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises
        func context(_ current: String?, recent: Set<String> = []) -> SpokenSet.Context {
            SpokenSet.Context(language: "en", unit: .kg, exercises: all, currentExerciseId: current, recentExerciseIds: recent)
        }
        let open = try XCTUnwrap(SpokenSet.read("squat 100 for 5", context: context("noop:back-squat")).proposal)
        XCTAssertEqual(open.exercise?.id, "noop:back-squat")
        let unknown = try XCTUnwrap(SpokenSet.read("squat 100 for 5", context: context(nil)).proposal)
        XCTAssertNil(unknown.exercise)
        XCTAssertGreaterThan(unknown.exerciseChoices.count, 1)
        XCTAssertTrue(unknown.missing.contains(.exercise))
        let trained = try XCTUnwrap(SpokenSet.read("squat 100 for 5", context: context(nil, recent: ["noop:front-squat"])).proposal)
        XCTAssertEqual(trained.exercise?.id, "noop:front-squat")
        XCTAssertEqual(trained.certainty, .likely)
    }

    func testEveryNumberBelowAThousandReadsBack() {
        // Spelled by the system where it can, against the same reader.
        for (language, locale) in [("en", "en_GB"), ("de", "de_DE"), ("es", "es_ES"), ("fr", "fr_FR"), ("it", "it_IT"), ("pt", "pt_PT"),
                                   ("pl", "pl_PL"), ("ru", "ru_RU"), ("zh", "zh_CN"), ("zh-Hant", "zh_TW")] {
            let formatter = NumberFormatter()
            formatter.numberStyle = .spellOut
            formatter.locale = Locale(identifier: locale)
            var wrong: [String] = []
            for value in 2..<1000 {
                guard let text = formatter.string(from: NSNumber(value: value)) else { continue }
                let pieces = SpokenText.pieces(text, language: language, phrases: SpokenText.Phrases<Int>([]))
                var got: Double?
                if pieces.count == 1, case .number(let number, _, _) = pieces[0].kind { got = number }
                if got != Double(value) { wrong.append("\(value) \(text)") }
            }
            XCTAssertEqual(Array(wrong.prefix(12)), [], language)
        }
    }
}
