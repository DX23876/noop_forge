import XCTest
import StrandTraining
import WhoopStore
@testable import StrandCore

final class MovementBookTests: XCTestCase {
    private func check(_ day: String, _ cm: Double) -> MovementCheck {
        MovementCheck(day: day, results: [MovementResult(test: .kneeToWall, left: cm, right: cm)])
    }

    func testChecksAndDaysComeBackAsTheyWereKept() async throws {
        let store = try await WhoopStore.inMemory()
        let empty = await MovementBook.read(store)
        XCTAssertEqual(empty, MovementBook())

        try await MovementBook.keep(check("2026-12-28", 10), store: store, now: 2)
        try await MovementBook.keep(check("2026-11-28", 8), store: store, now: 1)
        try await MovementBook.keep(check("2026-12-28", 11), store: store, now: 3)
        try await MovementBook.keep(programme: "before-bed", on: [.sunday, .monday], store: store, now: 4)
        let read = await MovementBook.read(store)
        let book = try XCTUnwrap(read)
        XCTAssertEqual(book.checks.map(\.day), ["2026-11-28", "2026-12-28"])
        XCTAssertEqual(book.checks.last?.result(.kneeToWall)?.left, 11, "a second check of a day takes the first one's place")
        XCTAssertEqual(book.week.weekdays("before-bed"), [.monday, .sunday])

        try await MovementBook.delete(day: "2026-12-28", store: store)
        try await MovementBook.keep(programme: "before-bed", on: [], store: store, now: 5)
        let after = await MovementBook.read(store)
        XCTAssertEqual(after?.checks.map(\.day), ["2026-11-28"])
        XCTAssertEqual(after?.week.kept, [])
    }

    func testADoneProgrammeLeavesTheDay() async throws {
        let store = try await WhoopStore.inMemory()
        let programme = try XCTUnwrap(MovementProgrammes.programme("before-bed"))
        // 2026-12-28 is a Monday.
        try await MovementBook.keep(programme: programme.id, on: [.monday], store: store, now: 1)
        let waits = await MovementBook.read(store)
        XCTAssertEqual(waits?.week.on("2026-12-28").map(\.id), ["before-bed"])
        try await MovementBook.finished(programme.session(weekday: .monday), on: "2026-12-28", store: store, now: 2)
        let done = await MovementBook.read(store)
        XCTAssertEqual(done?.week.on("2026-12-28").map(\.id), [])
        XCTAssertEqual(done?.week.on("2027-01-04").map(\.id), ["before-bed"])
    }

    func testNothingIsKeptFromAnUnfinishedCheckOrAWrongDay() async throws {
        let store = try await WhoopStore.inMemory()
        let half = MovementCheck(day: "2026-12-28", results: [MovementResult(test: .kneeToWall, left: 10)])
        let kept = try await MovementBook.keep(half, store: store)
        XCTAssertFalse(kept)
        let wrong = try await MovementBook.keep(check("someday", 10), store: store)
        XCTAssertFalse(wrong)
    }

    func testEveryProgrammeAndTestHasItsWords() throws {
        for p in MovementProgrammes.all {
            XCTAssertFalse(MovementText.summary(p).key.isEmpty)
            XCTAssertEqual(MovementText.title(of: p.session(weekday: .monday))?.key, p.title)
        }
        XCTAssertEqual(Set(MovementProgrammes.all.map { MovementText.summary($0).key }).count, MovementProgrammes.all.count)
        for t in MovementTest.allCases {
            XCTAssertEqual(MovementText.steps(t).count, 2)
            XCTAssertEqual(MovementText.level(2, t) == nil, t.measure != .level)
        }
        XCTAssertNil(MovementText.level(0, .deepSquat))
        XCTAssertNil(MovementText.ready("tip.swim"))
    }
}
