import XCTest
@testable import StrandCore

/// A tap on the journal shows before the store has it (issue 196; Android twin `JournalTappedAnswerTest`).
final class JournalTappedAnswerTests: XCTestCase {
    private func row(_ id: String, state: String = "open", answer: Bool? = nil) -> JournalBook.Row {
        .init(id: id, state: state, answer: answer, amount: nil, unit: nil, minuteOfDay: nil, durationMinutes: nil, scale: nil,
              count: 0, basis: nil, sources: [], askStillTrue: false)
    }

    private var page: JournalBook.DayPage {
        .init(day: "2026-12-28", canEdit: true, dayCheck: [row("mood")],
              groups: [.init(category: "food", name: "Food", rows: [row("protein"), row("fat", state: "answered", answer: true)])],
              mostlySame: [row("sauna")], answered: 1, asked: 4, entries: [])
    }

    func testAYesIsOnThePageAndCounted() {
        let shown = page.showing(["protein": .init(answer: true, amount: 30, unit: "g")])
        XCTAssertEqual(shown.groups[0].rows[0].state, "answered")
        XCTAssertEqual(shown.groups[0].rows[0].answer, true)
        XCTAssertEqual(shown.groups[0].rows[0].amount, 30)
        XCTAssertEqual(shown.answered, 2)
        XCTAssertEqual(shown.groups[0].rows[1], page.groups[0].rows[1], "the others stay as they are")
    }

    func testAnAnswerTakenBackIsOpen() {
        let shown = page.showing(["fat": .init()])
        XCTAssertEqual(shown.groups[0].rows[1].state, "open")
        XCTAssertNil(shown.groups[0].rows[1].answer)
        XCTAssertEqual(shown.answered, 0)
    }

    func testAStepOfAScaleIsNeitherYesNorNo() {
        let mood = page.showing(["mood": .init(answer: true, scale: 4)]).dayCheck[0]
        XCTAssertEqual(mood.state, "answered")
        XCTAssertEqual(mood.scale, 4)
        XCTAssertNil(mood.answer)
    }

    func testNothingTappedLeavesThePageAlone() { XCTAssertEqual(page.showing([:]), page) }
}
