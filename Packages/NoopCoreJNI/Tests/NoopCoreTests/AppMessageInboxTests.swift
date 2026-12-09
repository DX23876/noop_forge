import XCTest
import StrandAnalytics
@testable import NoopCore

/// Pins the app's one message list (`AppMessages.swift`) and its core ops.
final class AppMessageInboxTests: XCTestCase {
    private let now = 1_764_460_800

    func testARepeatRefreshesOneRowAndCountsAsUnreadAgain() {
        var inbox = AppMessageInbox()
        XCTAssertTrue(inbox.upsert(kind: .batteryLow, id: "b", title: "t", body: "12", now: now))
        inbox.markRead("b", now: now + 1)
        XCTAssertEqual(inbox.unreadCount(now: now + 2), 0)
        XCTAssertFalse(inbox.upsert(kind: .batteryLow, id: "b", title: "t", body: "10", now: now + 60))
        XCTAssertEqual(inbox.messages.count, 1)
        XCTAssertEqual(inbox.messages[0].body, "10")
        XCTAssertEqual(inbox.unreadCount(now: now + 61), 1)
        // The same words again stay read.
        inbox.markRead("b", now: now + 62)
        XCTAssertFalse(inbox.upsert(kind: .batteryLow, id: "b", title: "t", body: "10", now: now + 120))
        XCTAssertEqual(inbox.unreadCount(now: now + 121), 0)
    }

    func testAMissingNightIsOneMessageADayAndAGapIsOneMessage() {
        let day = AppMessageText.message(for: .nightMissing, now: now)
        XCTAssertEqual(day.kind, .nightMissing)
        XCTAssertEqual(day.kind.priority, .urgent)
        let gap1 = AppMessageText.message(for: .notWorn(lastNightEnd: 500, nights: 2), now: now)
        let gap2 = AppMessageText.message(for: .notWorn(lastNightEnd: 500, nights: 3), now: now + 86_400)
        XCTAssertEqual(gap1.id, gap2.id)
        XCTAssertEqual(gap1.kind.priority, .important)
        XCTAssertTrue(AppMessageText.notWorn(nights: 3).body.contains("3"))
        XCTAssertFalse(AppMessageText.nightMissing().body.localizedCaseInsensitiveContains("whoop"))
    }

    func testABodySignalIsOneMessageADayWithItsFiguresAndTheHeadsUpIsUrgent() {
        let rhr = AppMessageText.message(for: .restingHRUp(nights: 3, bpm: 6), now: now)
        XCTAssertEqual(rhr.kind, .restingHRUp)
        XCTAssertEqual(rhr.id, AppMessageInbox.dayID(.restingHRUp, now: now))
        XCTAssertEqual(rhr.kind.priority.notificationKind, .appMessage)
        let words = AppMessageText.words(rhr.kind, numbers: rhr.numbers)
        XCTAssertTrue(words?.body.contains("3") == true && words?.body.contains("6") == true)
        let skin = AppMessageText.message(for: .skinTempUp, now: now)
        XCTAssertEqual(skin.kind.topic, "body")
        XCTAssertNotNil(AppMessageText.words(skin.kind, numbers: skin.numbers))
        // The heads-up may notify outside the day's three; its words come with it, not from figures.
        XCTAssertEqual(AppMessageKind.illness.priority.notificationKind, .urgentMessage)
        XCTAssertNil(AppMessageText.words(.illness, numbers: [:]))
    }

    func testGrowingSleepDebtIsOneMessagePerRunWithItsFigures() {
        let finding = SleepDebtRule.Finding(debtMin: 104.6, nights: 3, runStart: "2026-12-06", lastDay: "2026-12-08")
        let m = AppMessageText.message(for: finding)
        XCTAssertEqual(m.kind, .sleepDebt)
        XCTAssertEqual(m.id, "sleep-debt:2026-12-06")
        XCTAssertEqual(m.numbers, ["nights": 3, "debtMin": 105])
        XCTAssertEqual(m.kind.destination, "sleep")
        XCTAssertEqual(m.kind.priority.notificationKind, .appMessage)
        let words = AppMessageText.words(m.kind, numbers: m.numbers)
        XCTAssertTrue(words?.body.contains("1:45") == true)
    }

    func testGoodNewsStaysOnThePage() {
        for kind in [AppMessageKind.goalMilestone, .dayStreak, .personalBest] {
            XCTAssertNil(kind.priority.notificationKind, kind.rawValue)
        }
        let streak = AppMessageText.message(for: DayStreakRule.Finding(days: 30, runStart: "2026-11-09"))
        XCTAssertEqual(streak.id, "day-streak:30:2026-11-09")
        XCTAssertEqual(streak.kind.destination, "goals")
        XCTAssertTrue(AppMessageText.words(streak.kind, numbers: streak.numbers)?.body.contains("30") == true)
        let best = AppMessageText.personalBestMessage(recordingStart: 1_765_000_000, seconds: 271.6,
                                                      previousSeconds: 290, meters: 1000)
        let words = AppMessageText.words(best.kind, numbers: best.numbers)
        XCTAssertTrue(words?.body.contains("4:32") == true && words?.body.contains("4:50") == true)
        XCTAssertNil(AppMessageText.words(.goalMilestone, numbers: [:]))
    }

    func testAPutAwayMessageStaysAwayWhenItRepeats() {
        var inbox = AppMessageInbox()
        inbox.upsert(kind: .illness, id: "i", title: "t", body: "b", now: now)
        inbox.dismiss("i", now: now + 1)
        inbox.upsert(kind: .illness, id: "i", title: "t", body: "b2", now: now + 2)
        XCTAssertTrue(inbox.visible(now: now + 3).isEmpty)
    }

    func testExpiredMessagesLeaveAndTheNewestComesFirst() {
        var inbox = AppMessageInbox()
        inbox.upsert(kind: .batteryFull, id: "full", title: "t", body: "b", now: now)
        inbox.upsert(kind: .goalReview, id: "goal", title: "t", body: "b", now: now + 10)
        XCTAssertEqual(inbox.visible(now: now + 20).map(\.id), ["goal", "full"])
        // A full strap is news for a day.
        XCTAssertEqual(inbox.visible(now: now + 86_400 + 1).map(\.id), ["goal"])
        inbox.prune(now: now + 3 * 86_400)
        XCTAssertTrue(inbox.messages.isEmpty)
    }

    func testOnlyInformationStaysOffTheNotifications() {
        XCTAssertNil(AppMessageKind.batteryFull.priority.notificationKind)
        XCTAssertEqual(AppMessageKind.batteryCritical.priority.notificationKind, .urgentMessage)
        XCTAssertEqual(AppMessageKind.batteryLow.priority.notificationKind, .appMessage)
        XCTAssertEqual(AppMessageKind.goalReview.priority.notificationKind, .appMessage)
    }

    func testTheStrapWordsNeverNameTheBrandAndCarryTheFigure() {
        let words = [AppMessageText.batteryLow(pct: 14), AppMessageText.batteryRuntime(hoursLabel: "9 h"),
                     AppMessageText.batteryCritical(pct: 11), AppMessageText.batteryStale(pct: 12, ageLabel: "6h"),
                     AppMessageText.batteryBedtime(leftLabel: "4 h", neededLabel: "8 h"), AppMessageText.batteryFull()]
        for w in words { XCTAssertFalse((w.title + w.body).uppercased().contains("WHOOP"), w.body) }
        XCTAssertTrue(words[0].body.contains("14%"))
        XCTAssertTrue(words[2].body.contains("11%"))
    }

    func testThePostOpAddsAndAnswersTheBudgetKind() throws {
        let answer = try XCTUnwrap(CoreMessages.run("messages.post", ["kind": "battery-critical", "now": now,
                                                                       "numbers": ["pct": 11]]))
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
        XCTAssertEqual(o["notifyKind"] as? String, "urgentMessage")
        XCTAssertEqual(o["isNew"] as? Bool, true)
        XCTAssertTrue((o["body"] as? String ?? "").contains("11%"))
        let list = try XCTUnwrap(CoreMessages.run("messages.list", ["inbox": o["inbox"] as? String ?? "", "now": now + 1]))
        let l = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(list.utf8)) as? [String: Any])
        XCTAssertEqual(l["unread"] as? Int, 1)
        XCTAssertEqual((l["messages"] as? [[String: Any]])?.first?["destination"] as? String, "devices")
    }

    /// A strap message stored in one language reads in the language in force: the page writes it again from its figures.
    func testTheListWritesStrapWordsFromTheFigures() throws {
        var inbox = AppMessageInbox()
        inbox.upsert(kind: .batteryLow, id: "battery-low:x", title: "old words", body: "old words",
                     numbers: ["pct": 12], now: 1_000)
        let list = try XCTUnwrap(CoreMessages.run("messages.list", ["inbox": inbox.encoded(), "now": 1_001]))
        let row = try XCTUnwrap((try JSONSerialization.jsonObject(with: Data(list.utf8)) as? [String: Any])?["messages"]
                                as? [[String: Any]]).first
        XCTAssertEqual(row?["title"] as? String, AppMessageText.batteryLow(pct: 12).title)
        XCTAssertTrue((row?["body"] as? String ?? "").contains("12%"))
    }
}
