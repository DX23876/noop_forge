import XCTest
@testable import StrandCore

final class CoachFigureMarksTests: XCTestCase {
    private func mark(_ text: String, in reply: String, _ reason: CoachFigureCheck.Reason? = .otherValue) throws -> CoachFigureMark {
        let r = try XCTUnwrap(reply.range(of: text))
        return .init(start: reply[..<r.lowerBound].utf16.count, length: text.utf16.count, text: text, reason: reason, replyLength: reply.utf16.count)
    }

    func testAFigureBecomesALinkAndTheLineCounts() throws {
        let reply = "😴 Your HRV was **71 ms** last night, your pulse 52."
        let one = try XCTUnwrap(CoachFigureMarks.shown(reply, [mark("71", in: reply)]))
        XCTAssertEqual(one.text, "😴 Your HRV was **[71](forge-figure:0) ms** last night, your pulse 52.")
        XCTAssertEqual(one.line.key, "One figure was not found in what the coach was given.")
        let two = try XCTUnwrap(CoachFigureMarks.shown(reply, [mark("52", in: reply), mark("71", in: reply)]))
        XCTAssertEqual(two.figures.map(\.text), ["71", "52"]); XCTAssertEqual(two.line.args, [.int(2)])
        XCTAssertTrue(two.text.hasSuffix("your pulse [52](forge-figure:1)."))
    }

    func testNothingIsShownWhereNothingFits() throws {
        let reply = "Your HRV was 71."
        XCTAssertNil(CoachFigureMarks.shown(reply, []))
        XCTAssertNil(try CoachFigureMarks.shown("Your HRV was 71 ms.", [mark("71", in: reply)]), "another version of the reply")
        XCTAssertNil(CoachFigureMarks.shown(reply, [.init(start: 14, length: 9, text: "71", reason: nil, replyLength: reply.utf16.count)]))
    }

    func testCodeAndLinksKeepTheirText() throws {
        for reply in ["Run `71` now", "See [71 ms](https://a.b)", "See [it](https://a.b/71)", "```\nx 71\n```\nend"] {
            let shown = try XCTUnwrap(CoachFigureMarks.shown(reply, [mark("71", in: reply)]), reply)
            XCTAssertEqual(shown.text, reply); XCTAssertEqual(shown.figures.count, 1, "the line under the reply still names it")
        }
    }

    func testTheCheckAndTheMarkCountAlike() {
        let reply = "Last night your HRV was 71 ms."
        let evidence = CoachFigureCheck.Evidence(context: "", tools: ["2026-12-26: HRV 54 ms"], wearer: ["How was my night?"])
        let result = CoachFigureCheck.check(reply: reply, language: "en", evidence: evidence, today: "2026-12-26")
        for mark in CoachFigureMarks.marks(result, reply: reply) { XCTAssertNotNil(CoachFigureMarks.shown(reply, [mark])) }
    }
}
