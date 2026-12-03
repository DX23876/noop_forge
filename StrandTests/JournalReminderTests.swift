import XCTest
@testable import Strand

final class JournalReminderTests: XCTestCase {
    func testTodayAndAnEntryAheadCountForTonight() {
        XCTAssertTrue(JournalReminder.countsForTonight(day: "2026-12-03", today: "2026-12-03"))
        XCTAssertTrue(JournalReminder.countsForTonight(day: "2026-12-04", today: "2026-12-03"))
    }

    /// Answering yesterday late must not silence today's reminder.
    func testALateAnswerForYesterdayDoesNot() {
        XCTAssertFalse(JournalReminder.countsForTonight(day: "2026-12-02", today: "2026-12-03"))
    }
}
