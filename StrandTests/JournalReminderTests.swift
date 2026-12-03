import XCTest
@testable import Strand

final class JournalReminderTests: XCTestCase {
    func testOnlyTodayAndLaterStayOnTheList() {
        XCTAssertEqual(JournalReminder.keptDays(["2026-12-01", "2026-12-04"], adding: "2026-12-03", today: "2026-12-03"),
                       ["2026-12-03", "2026-12-04"])
    }

    /// Answering yesterday late must not silence today's reminder.
    func testALateAnswerForYesterdayChangesNothing() {
        XCTAssertEqual(JournalReminder.keptDays([], adding: "2026-12-02", today: "2026-12-03"), [])
    }
}
