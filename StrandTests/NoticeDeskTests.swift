import XCTest
import StrandCore
import UserNotifications
@testable import Strand

/// How the desk reads a request: when it comes, and that one that waits is kept whole.
final class NoticeDeskTests: XCTestCase {
    private func request(_ id: String, _ trigger: UNNotificationTrigger?, info: [AnyHashable: Any] = [:]) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Title"
        content.sound = .default
        content.categoryIdentifier = "category"
        content.userInfo = info
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    private func calendar(_ parts: DateComponents, repeats: Bool) -> UNNotificationTrigger {
        UNCalendarNotificationTrigger(dateMatching: parts, repeats: repeats)
    }

    func testReadsEveryTriggerTheAppUses() {
        XCTAssertEqual(NoticeDesk.when(request("a", calendar(DateComponents(hour: 7, minute: 5), repeats: true))),
                       .daily(hour: 7, minute: 5))
        XCTAssertEqual(NoticeDesk.when(request("a", calendar(DateComponents(hour: 7, minute: 5, weekday: 2), repeats: true))),
                       .weekly(weekday: 2, hour: 7, minute: 5))
        let once = DateComponents(year: 2_026, month: 12, day: 31, hour: 21, minute: 0)
        XCTAssertEqual(NoticeDesk.when(request("a", calendar(once, repeats: false))),
                       .wall(year: 2_026, month: 12, day: 31, hour: 21, minute: 0))
        let counted = UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)
        XCTAssertEqual(NoticeDesk.when(request("a", counted, info: [NoticeDesk.atKey: 1_000])), .at(1_000))
    }

    func testOneThatDoesNotSayWhenCountsAsTheNearest() {
        let counted = UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)
        XCTAssertEqual(NoticeDesk.wish(request("medication-1", counted), now: 50),
                       NoticePlan.Wish(id: "medication-1", when: .at(51)))
    }

    func testOneThatWaitsIsKeptWhole() throws {
        let trigger = calendar(DateComponents(year: 2_026, month: 12, day: 31, hour: 21, minute: 0), repeats: false)
        let asked = request("journal-daily-3", trigger, info: [NoticeDesk.atKey: 1_000, "voice": "journal"])
        let data = try NSKeyedArchiver.archivedData(withRootObject: asked, requiringSecureCoding: true)
        let kept = try XCTUnwrap(NSKeyedUnarchiver.unarchivedObject(ofClass: UNNotificationRequest.self, from: data))
        XCTAssertEqual(kept.identifier, asked.identifier)
        XCTAssertEqual(kept.content.title, "Title")
        XCTAssertEqual(kept.content.categoryIdentifier, "category")
        XCTAssertNotNil(kept.content.sound)
        XCTAssertEqual(kept.content.userInfo[NoticeDesk.atKey] as? Int, 1_000)
        XCTAssertEqual(NoticeDesk.when(kept), NoticeDesk.when(asked))
    }
}
