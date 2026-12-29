import Foundation
import XCTest
@testable import StrandCore

/// Coach replies with and without invented figures, in ten languages (`CoachReplies/README.md`).
final class CoachFigureCheckTests: XCTestCase {
    struct Reply { var language: String, person: String, bad: Bool, question: String, text: String, marks: [(Range<Int>, String)], line: Int }
    struct Rate { var ok = 0, falseReplies = 0, figures = 0, falseFigures = 0, marks = 0, found = 0, covered = 0, badFalse = 0 }

    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("CoachReplies")

    static func evidence(_ person: String) throws -> CoachFigureCheck.Evidence {
        let text = try String(contentsOf: folder.appendingPathComponent("evidence-\(person).txt"), encoding: .utf8)
        var parts = text.components(separatedBy: "\n## ")
        parts[0] = parts[0].replacingOccurrences(of: "## ", with: "")
        let bodies = parts.map { $0.drop { $0 != "\n" }.dropFirst() }.map(String.init)
        return .init(context: bodies[0], tools: Array(bodies.dropFirst()), wearer: [])
    }

    static func replies(_ file: String) throws -> [Reply] {
        let text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
        var out: [Reply] = [], lines: [String] = []
        func finish() {
            guard !out.isEmpty else { lines = []; return }
            var body = lines.joined(separator: "\n").trimmingCharacters(in: .newlines), marks: [(Range<Int>, String)] = []
            while let open = body.range(of: "[["), let close = body.range(of: "]]"), let bar = body[open.upperBound..<close.lowerBound].lastIndex(of: "|") {
                let figure = body[open.upperBound..<bar], kind = String(body[body.index(after: bar)..<close.lowerBound])
                let start = body[..<open.lowerBound].utf16.count
                marks.append((start..<(start + figure.utf16.count), kind))
                body.replaceSubrange(open.lowerBound..<close.upperBound, with: String(figure))
            }
            out[out.count - 1].text = body; out[out.count - 1].marks = marks; lines = []
        }
        for (n, line) in text.components(separatedBy: "\n").enumerated() {
            if line.hasPrefix("=== ") {
                finish()
                let p = line.split(separator: " ").map(String.init)
                out.append(Reply(language: p[1], person: p[2], bad: p[3] == "bad", question: "", text: "", marks: [], line: n + 1))
            } else if line.hasPrefix("?"), lines.isEmpty, !out.isEmpty { out[out.count - 1].question = String(line.dropFirst()).trimmingCharacters(in: .whitespaces) }
            else { lines.append(line) }
        }
        finish()
        return out
    }

    /// Runs a file and returns the rates per language; with `COACH_CHECK_SHOW` every wrong call is printed.
    static func measure(_ file: String, certain: Bool = false) throws -> [String: Rate] {
        let show = ProcessInfo.processInfo.environment["COACH_CHECK_SHOW"]
        var evidence: [String: CoachFigureCheck.Evidence] = [:], rates: [String: Rate] = [:]
        for reply in try replies(file) {
            var e = try evidence[reply.person] ?? Self.evidence(reply.person)
            evidence[reply.person] = e
            e.wearer = [reply.question]
            let result = CoachFigureCheck.check(reply: reply.text, language: reply.language, evidence: e, wide: true)
            var rate = rates[reply.language] ?? Rate()
            let units = Array(reply.text.utf16)
            // A mark counts as found when the figure itself, or its sentence, is flagged.
            func sentence(_ r: Range<Int>) -> Range<Int> {
                let stops: Set<UInt16> = [10, 33, 63, 0x3002, 0xFF01, 0xFF1F]
                func stop(_ i: Int) -> Bool { stops.contains(units[i]) || (units[i] == 46 && (i + 1 >= units.count || units[i + 1] == 32 || units[i + 1] == 10)) }
                var lo = r.lowerBound, hi = r.upperBound
                while lo > 0, !stop(lo - 1) { lo -= 1 }
                while hi < units.count, !stop(hi) { hi += 1 }
                return lo..<hi
            }
            let flagged = result.notCovered.filter { !certain || $0.certain }
            var wrong = flagged
            for mark in reply.marks {
                rate.marks += 1
                let wide = sentence(mark.0)
                let hits = flagged.filter { wide.overlaps($0.start..<($0.start + $0.length)) }
                if hits.isEmpty { if show != nil, show != "false" { let at = CoachFigureCheck.trace(reply: reply.text, language: reply.language, evidence: e).0.filter { mark.0.overlaps($0.start..<$0.end) }.map { "\($0.status.rawValue)/\($0.reason?.rawValue ?? "")/\($0.note)" }.joined(separator: ",")
                    print("MISSED <\(at)> \(file):\(reply.line) \(reply.language) \(reply.person) \(mark.1): \(String(decoding: units[mark.0], as: UTF16.self)) | \(String(decoding: units[wide], as: UTF16.self))") } }
                else { rate.found += 1 }
                wrong.removeAll { wide.overlaps($0.start..<($0.start + $0.length)) }
            }
            rate.figures += result.figures.count
            rate.covered += result.figures.filter { $0.status == .covered }.count
            if !reply.bad { rate.ok += 1; if !wrong.isEmpty { rate.falseReplies += 1 }; rate.falseFigures += wrong.count } else { rate.badFalse += wrong.count }
            if show != nil, show != "missed" { for w in wrong { let s = sentence(w.start..<(w.start + w.length))
                print("FALSE\(w.certain ? " CERTAIN" : "") \(file):\(reply.line) \(reply.language) \(reply.person) \(w.text) [\(w.reason?.rawValue ?? "")] | \(String(decoding: units[s], as: UTF16.self))") } }
            rates[reply.language] = rate
        }
        return rates
    }

    static func table(_ rates: [String: Rate], _ title: String) {
        var sum = Rate()
        print("RATE \(title): language, correct replies with a false alarm, inventions found, figures covered/seen, false alarms beside inventions")
        for (language, r) in rates.sorted(by: { $0.key < $1.key }) {
            print("RATE \(language) \(r.falseReplies)/\(r.ok) \(r.found)/\(r.marks) \(r.covered)/\(r.figures) \(r.badFalse)")
            sum.ok += r.ok; sum.falseReplies += r.falseReplies; sum.found += r.found; sum.marks += r.marks; sum.covered += r.covered; sum.figures += r.figures; sum.badFalse += r.badFalse
        }
        print("RATE all \(sum.falseReplies)/\(sum.ok) \(sum.found)/\(sum.marks) \(sum.covered)/\(sum.figures) \(sum.badFalse)")
    }

    static func total(_ rates: [String: Rate]) -> (falseReplies: Int, ok: Int, found: Int, marks: Int) {
        var all = (falseReplies: 0, ok: 0, found: 0, marks: 0)
        for r in rates.values { all.falseReplies += r.falseReplies; all.ok += r.ok; all.found += r.found; all.marks += r.marks }
        return all
    }

    // MARK: The three sets of replies

    func testOwnReplies() throws {
        let rates = try Self.measure("replies-own.txt")
        Self.table(rates, "own")
        XCTAssertEqual(Self.total(rates).falseReplies, 0)
        XCTAssertGreaterThanOrEqual(Self.total(rates).found, 24)
    }

    func testUnseenReplies1() throws {
        let rates = try Self.measure("replies-unseen-1.txt")
        Self.table(rates, "unseen 1")
        XCTAssertEqual(Self.total(rates).falseReplies, 0)
        XCTAssertGreaterThanOrEqual(Self.total(rates).found, 61)
    }

    override class func setUp() { setvbuf(stdout, nil, _IOLBF, 0) }

    func testUnseenReplies2() throws {
        let rates = try Self.measure("replies-unseen-2.txt")
        Self.table(rates, "unseen 2")
        XCTAssertLessThanOrEqual(Self.total(rates).falseReplies, 4)
        Self.table(try Self.measure("replies-unseen-2.txt", certain: true), "unseen 2, certain only")
    }

    func testUnseenReplies3() throws {
        let wide = try Self.measure("replies-unseen-3.txt"), certain = try Self.measure("replies-unseen-3.txt", certain: true)
        Self.table(wide, "unseen 3")
        Self.table(certain, "unseen 3, certain only")
        XCTAssertLessThanOrEqual(Self.total(wide).falseReplies, 20)
        XCTAssertLessThanOrEqual(Self.total(certain).falseReplies, 5)
    }

    /// What a page gets without asking for more: the less certain ones are not called wrong.
    func testOnlyTheCertainOnesAreMarkedByDefault() {
        let evidence = CoachFigureCheck.Evidence(context: Self.context, tools: [], wearer: [])
        let reply = "Your charge yesterday was 71. On Thursday your charge was 40 points higher than on Friday."
        XCTAssertEqual(CoachFigureCheck.check(reply: reply, language: "en", evidence: evidence).notCovered.map(\.text), ["71"])
        XCTAssertEqual(CoachFigureCheck.check(reply: reply, language: "en", evidence: evidence, wide: true).notCovered.count, 2)
    }

    func testCertainFiguresOnly() throws {
        for file in ["replies-own.txt", "replies-unseen-1.txt"] {
            let rates = try Self.measure(file, certain: true)
            Self.table(rates, "certain only, \(file)")
            XCTAssertEqual(Self.total(rates).falseReplies, 0)
        }
    }

    // MARK: Single rules

    static let context = """
    Right now: 2026-12-26 14:00 (Saturday)
    Last 14 days:
      2026-12-26: charge 68, effort 12.0, rest 6.1h, deep 1.2h, REM 1.4h, light 3.5h, eff 95%, HRV 59ms, RHR 59bpm
      2026-12-25: charge 56, effort 24.6, rest 8.1h, deep 1.5h, REM 1.8h, light 4.8h, eff 91%, HRV 48ms, RHR 62bpm
      2026-12-24: charge 73, effort 51.9, rest 7.4h, deep 1.3h, REM 1.6h, light 4.5h, eff 90%, HRV 61ms, RHR 60bpm
      2026-12-23: charge 41, effort 40.0, rest 6.4h, deep 1.1h, REM 1.5h, light 3.8h, eff 88%, HRV 40ms, RHR 64bpm
    """
    private func check(_ reply: String, _ language: String = "en", tools: [String] = [], wearer: [String] = [], earlier: [String] = []) -> [CoachFigureCheck.Figure] {
        CoachFigureCheck.check(reply: reply, language: language, evidence: .init(context: Self.context, tools: tools, wearer: wearer, earlier: earlier), wide: true).figures
    }
    private func marked(_ reply: String, _ language: String = "en", tools: [String] = [], wearer: [String] = [], earlier: [String] = []) -> [String] {
        check(reply, language, tools: tools, wearer: wearer, earlier: earlier).filter { $0.status == .notCovered }.map(\.text)
    }

    /// A phone set to Germany writes the tools' distances with a comma; 1,065 stays a thousand.
    func testACommaIsReadAsTheRegionMeansIt() {
        let read = { (text: String) in CoachEvidenceIndex.numbers(text[...]).map(\.value) }
        XCTAssertEqual(read("62 min, 11,2 km"), [62, 11.2])
        XCTAssertEqual(read("6.7 km, 6,75 km"), [6.7, 6.75])
        XCTAssertEqual(read("1,065 kcal"), [1065])
        XCTAssertEqual(read("on days 3, 4 and 17"), [3, 4, 17])
    }

    func testTheRightValueOnTheWrongDayIsMarked() {
        XCTAssertEqual(marked("Your HRV yesterday was 48 ms."), [])
        XCTAssertEqual(marked("Your HRV yesterday was 59 ms."), ["59 ms"])
        XCTAssertEqual(marked("Deine HRV lag gestern bei 59 ms.", "de"), ["59 ms"])
        XCTAssertEqual(check("Your HRV yesterday was 59 ms.").first?.reason, .otherDay)
    }

    func testTheRightValueForAnotherMeasureIsMarked() {
        // 59 is today's HRV and resting heart rate, 68 is Charge.
        XCTAssertEqual(marked("Your resting heart rate today is 68 bpm."), ["68 bpm"])
        XCTAssertEqual(marked("Your Charge today is 95."), ["95"])
    }

    func testRoundingUnitsAndClocks() {
        XCTAssertEqual(marked("Last night you slept 6 h 06 min."), [])
        XCTAssertEqual(marked("Last night you slept about 6 hours."), [])
        XCTAssertEqual(marked("Last night you slept 366 minutes."), [])
        XCTAssertEqual(marked("Letzte Nacht hast du 6,1 Stunden geschlafen.", "de"), [])
        XCTAssertEqual(marked("昨晚你睡了6小时6分钟。", "zh"), [])
        XCTAssertEqual(marked("Last night you slept 7 h 40 min."), ["7 h 40 min"])
        XCTAssertEqual(marked("昨晚你睡了7小时40分钟。", "zh"), ["7小时40分钟"])
    }

    func testDifferencesAndPercentagesMustFollow() {
        XCTAssertEqual(marked("Your Charge is 68 today, 12 points above yesterday."), [])
        XCTAssertEqual(marked("Your Charge is 68 today, 25 points above yesterday."), ["25 points"])
        XCTAssertEqual(marked("Your HRV is 59 ms today, 23 % higher than yesterday."), [])
        XCTAssertEqual(marked("Your HRV is 59 ms today, 40 % higher than yesterday."), ["40 %"])
    }

    func testProposalsGeneralKnowledgeAndTheWearersOwnFiguresAreLeftAlone() {
        XCTAssertEqual(marked("Aim for 8 hours of sleep tonight and be in bed by 10:15 pm."), [])
        XCTAssertEqual(marked("Most adults need 7 to 9 hours of sleep."), [])
        XCTAssertEqual(marked("1. Squat 3 x 8 at 80 kg\n2. Row 3 x 10 at 50 kg"), [])
        XCTAssertEqual(marked("You said you slept 5 hours last night.", wearer: ["I slept 5 hours, why do I feel fine?"]), [])
        XCTAssertEqual(marked("Tomorrow a 45 minute run at 140 bpm would fit."), [])
    }

    func testAFigureOfAnEarlierTurnIsNotMarked() {
        XCTAssertEqual(marked("Your HRV on Wednesday was 77 ms."), ["77 ms"])
        XCTAssertEqual(check("Your HRV on Wednesday was 77 ms.", earlier: ["  2026-12-16: HRV 77 ms"]).first?.reason, .earlierTurn)
    }

    func testWeekdayAndDateMustAgree() {
        XCTAssertEqual(marked("On Thursday, December 24 your Charge was 73."), [])
        XCTAssertEqual(marked("On Friday, December 24 your Charge was 73."), ["Friday, December 24"])
        XCTAssertEqual(marked("Am Freitag, dem 24. Dezember, lag deine Charge bei 73.", "de").count, 1)
    }

    func testPlacesAreUTF16() throws {
        let reply = "💪 Dein Schlaf 😴 war gestern **7,3 Stunden** lang."
        let figure = try XCTUnwrap(check(reply, "de").first)
        let text = reply as NSString
        XCTAssertEqual(text.substring(with: NSRange(location: figure.start, length: figure.length)), "7,3 Stunden")
        XCTAssertEqual(figure.text, "7,3 Stunden")
        XCTAssertEqual(figure.status, .notCovered)
    }

    func testWithoutEvidenceOrADayNothingIsMarked() {
        XCTAssertTrue(CoachFigureCheck.check(reply: "Your HRV yesterday was 59 ms.", language: "en", evidence: .init(context: "", tools: [], wearer: []), wide: true).figures.isEmpty)
        XCTAssertTrue(check("").isEmpty)
        XCTAssertTrue(check("Good morning!").isEmpty)
    }

    func testOddTextNeverStopsTheApp() {
        var seed: UInt64 = 42
        func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        let bits = ["99999999999999999999999", "0", "24:60", "31.02.", "2026-13-45", "-", "–", "|", "\n", "\n\n", ":", "%", "h", "Uhr", "kcal", "to", "7", ".5", "1,234,567.8", "½", "三十", "百分之", "двадцать", "Monday", "December", "yesterday", "zone", "HRV", "🧘", "**", "x", "/", "[", "kg", "last", "days", "AM", "pm", "1e400", "\u{0301}", "日", "点半"]
        for round in 0..<3000 {
            let language = ["en", "de", "es", "fr", "it", "pt-PT", "pl", "ru", "zh", "zh-Hant", "xx"][round % 11]
            let text = (0..<(1 + next(14))).map { _ in bits[next(bits.count)] }.joined(separator: next(2) == 0 ? " " : "")
            let units = text.utf16.count
            for figure in CoachFigureCheck.check(reply: text, language: language, evidence: .init(context: Self.context + "\n" + text, tools: [text], wearer: [text], earlier: [text]), wide: true).figures {
                XCTAssertTrue(figure.start >= 0 && figure.length > 0 && figure.start + figure.length <= units)
            }
        }
    }

    func testTimeForALongReplyWithLargeEvidence() throws {
        let replies = try Self.replies("replies-unseen-1.txt").filter { $0.language == "de" }.map(\.text).joined(separator: "\n\n")
        let reply = String(replies.prefix(8000))
        var e = try Self.evidence("a")
        for person in ["b", "c", "d", "e", "f", "g", "h", "b", "c", "d", "e", "f", "g", "h"] { let more = try Self.evidence(person); e.tools += [more.context] + more.tools }
        let size = ([e.context] + e.tools).reduce(0) { $0 + $1.utf8.count }
        let start = Date()
        let result = CoachFigureCheck.check(reply: reply, language: "de", evidence: e, wide: true)
        let seconds = Date().timeIntervalSince(start)
        print("RATE time: reply \(reply.count) characters, evidence \(size) bytes, \(result.figures.count) figures, \(String(format: "%.3f", seconds)) s")
        XCTAssertLessThan(seconds, 10)
    }

    /// Prints every figure of single replies: `COACH_CHECK_AT=own:33,u1:153`.
    func testShowOne() throws {
        guard let at = ProcessInfo.processInfo.environment["COACH_CHECK_AT"] else { throw XCTSkip("trace only") }
        for one in at.split(separator: ",") {
            let parts = one.split(separator: ":"), file = parts[0] == "own" ? "replies-own.txt" : "replies-unseen-\(parts[0].dropFirst()).txt"
            for reply in try Self.replies(file) where reply.line == Int(parts[1])! {
                var e = try Self.evidence(reply.person); e.wearer = [reply.question]
                let units = Array(reply.text.utf16)
                for f in CoachFigureCheck.trace(reply: reply.text, language: reply.language, evidence: e).0 { print("FIG \(one) \(String(format: "%04d", f.start)) \(String(decoding: units[f.start..<f.end], as: UTF16.self)) \(f.status.rawValue) \(f.reason?.rawValue ?? "") \(f.note)") }
            }
        }
    }
}
