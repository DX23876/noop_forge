import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The one help source (onboarding round 7): every topic is complete, search finds by any word, and the coach's
/// "Show me" marker never reaches the screen.
final class HelpCatalogTests: XCTestCase {
    func testEveryTopicHasTextASectionAndMostATarget() {
        XCTAssertEqual(HelpTopic.allCases.count, 28)
        for topic in HelpTopic.allCases {
            XCTAssertFalse(topic.title.isEmpty, topic.rawValue)
            XCTAssertFalse(topic.body.isEmpty, topic.rawValue)
            XCTAssertFalse(topic.symbol.isEmpty, topic.rawValue)
        }
        // Only the WHOOP warning is advice with no place of its own.
        XCTAssertEqual(HelpTopic.allCases.filter { $0.target == nil }, [.whoopApp])
    }

    func testSearchMatchesEveryWordIgnoringCase() {
        XCTAssertEqual(HelpCatalog.search("").count, HelpTopic.allCases.count)
        XCTAssertTrue(HelpCatalog.search("BACKUP folder").contains(.backup))
        XCTAssertFalse(HelpCatalog.search("backup zebra").contains(.backup))
    }

    func testSplitTakesTheMarkerOutAndNamesTheTopic() {
        let reply = "Open Sleep and pick the night.\n[[show:fixNight]]"
        let parts = HelpCatalog.split(reply)
        XCTAssertEqual(parts.text, "Open Sleep and pick the night.")
        XCTAssertEqual(parts.topic, .fixNight)
    }

    func testAnUnknownOrHalfStreamedMarkerIsHiddenToo() {
        XCTAssertEqual(HelpCatalog.split("Hi [[show:nothing]]").text, "Hi")
        XCTAssertNil(HelpCatalog.split("Hi [[show:nothing]]").topic)
        XCTAssertEqual(HelpCatalog.split("Hi\n[[show:fixN").text, "Hi")
        XCTAssertEqual(HelpCatalog.split("Plain reply").text, "Plain reply")
    }

    func testThePageGroupsBySectionAndCarriesItsLabels() {
        let page = CoreHelp.topics(query: "")
        XCTAssertEqual(page.sections.map(\.id), HelpTopic.Section.allCases.map(\.rawValue))
        XCTAssertEqual(page.sections.flatMap(\.topics).count, HelpTopic.allCases.count)
        XCTAssertEqual(page.labels["showMe"], "Show me")
        XCTAssertTrue(CoreHelp.topics(query: "zzzz").sections.isEmpty)
    }

    func testTheCoachClauseListsEveryTopicId() {
        for topic in HelpTopic.allCases { XCTAssertTrue(HelpCatalog.coachClause.contains("- \(topic.rawValue):")) }
    }

    // MARK: - The first-week line

    private func day(_ key: String, hrv: Double? = nil, recovery: Double? = nil) -> DailyMetric {
        DailyMetric(day: key, totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                    disturbances: nil, restingHr: nil, avgHrv: hrv, recovery: recovery, strain: nil,
                    exerciseCount: 0, steps: nil)
    }

    func testTheFirstWeekLineFollowsTheFirstNights() {
        XCTAssertNil(FirstWeekLine.state(days: [], todayKey: "2026-11-28"))
        XCTAssertEqual(FirstWeekLine.state(days: [day("2026-11-28")], todayKey: "2026-11-28"), .waitingForFirstNight)
        XCTAssertEqual(FirstWeekLine.state(days: [day("2026-11-27", hrv: 60), day("2026-11-28", hrv: 62)],
                                           todayKey: "2026-11-28"), .learning(day: 2))
        let five = (22...26).map { day("2026-11-\($0)", hrv: 60) } + [day("2026-11-27", hrv: 61, recovery: 70)]
        XCTAssertEqual(FirstWeekLine.state(days: five, todayKey: "2026-11-27"), .settling(day: 6))
    }

    func testTheFirstWeekLineGoesAfterSevenDays() {
        let days = (20...28).map { day("2026-11-\($0)", hrv: 60, recovery: 70) }
        XCTAssertNotNil(FirstWeekLine.state(days: Array(days.dropFirst(2)), todayKey: "2026-11-28"))
        XCTAssertEqual(FirstWeekLine.state(days: days, todayKey: "2026-11-28"), .recap(nights: 7), "day 9 looks back once")
        XCTAssertNil(FirstWeekLine.state(days: days, todayKey: "2026-11-28", recapSeen: true))
        XCTAssertNil(FirstWeekLine.state(days: days, todayKey: "2026-12-01"), "the look back goes after day ten")
    }

    // MARK: - The tour and the tips

    private func freshDefaults() -> UserDefaults {
        let name = "help-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    func testTheTourWalksItsStepsByWhatTheWearerDid() {
        let d = freshDefaults()
        XCTAssertNil(HelpTour.current(coachAvailable: true, defaults: d), "the tour never starts by itself")
        HelpTour.mark(.editTiles, defaults: d)
        HelpTour.start(defaults: d)
        XCTAssertEqual(HelpTour.current(coachAvailable: true, defaults: d), .rings)
        HelpTour.mark(.logEntry, defaults: d)
        HelpTour.mark(.bell, defaults: d)
        XCTAssertEqual(HelpTour.current(coachAvailable: true, defaults: d), .rings, "steps can be done in any order")
        HelpTour.mark(.rings, defaults: d)
        HelpTour.mark(.startWorkout, defaults: d)
        XCTAssertEqual(HelpTour.current(coachAvailable: true, defaults: d), .editTiles)
        HelpTour.mark(.editTiles, coachAvailable: false, defaults: d)
        XCTAssertNil(HelpTour.current(coachAvailable: false, defaults: d), "the coach is no step, so the tour ends without one")
        XCTAssertFalse(HelpTour.isActive(defaults: d))
    }

    func testInboxTipsComeOneADayThenOneAWeekNeverDuringTheTourAndNeverTwice() {
        let d = freshDefaults()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        HelpTour.start(now: start, defaults: d)
        XCTAssertNil(HelpTips.inboxTip(now: start, dayKey: "d0", defaults: d), "not in the first days of the tour")
        HelpTour.skip(defaults: d)
        let first = HelpTips.inboxTip(now: start, dayKey: "d0", defaults: d)
        XCTAssertEqual(first?.kind, .helpTip)
        XCTAssertFalse(HelpTour.steps.contains(first!.topic), "a tour step is never a tip")
        XCTAssertNotNil(first?.topic.target, "every tip leads somewhere")
        XCTAssertNil(HelpTips.inboxTip(now: start, dayKey: "d0", defaults: d), "one a day")
        let second = HelpTips.inboxTip(now: start.addingTimeInterval(86_400), dayKey: "d1", defaults: d)
        XCTAssertNotNil(second)
        XCTAssertNotEqual(second?.topic, first?.topic, "never twice")
        // After the first fourteen days: "Did you know?" at most once a week.
        let later = start.addingTimeInterval(15 * 86_400)
        XCTAssertEqual(HelpTips.inboxTip(now: later, dayKey: "d15", defaults: d)?.kind, .didYouKnow)
        XCTAssertNil(HelpTips.inboxTip(now: later.addingTimeInterval(6 * 86_400), dayKey: "d21", defaults: d))
        XCTAssertEqual(HelpTips.inboxTip(now: later.addingTimeInterval(7 * 86_400), dayKey: "d22", defaults: d)?.kind,
                       .didYouKnow)
        HelpTips.setEnabled(false, defaults: d)
        XCTAssertNil(HelpTips.inboxTip(now: later.addingTimeInterval(30 * 86_400), dayKey: "d45", defaults: d),
                     "the tips switch covers both")
    }

    func testATourLeftAloneDoesNotHoldTheHintsBackForGood() {
        let d = freshDefaults()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        HelpTour.start(now: start, defaults: d)
        XCTAssertNil(HelpTips.inboxTip(now: start.addingTimeInterval(86_400), dayKey: "d1", defaults: d))
        XCTAssertEqual(HelpTips.inboxTip(now: start.addingTimeInterval(2 * 86_400), dayKey: "d2", defaults: d)?.topic, .firstDays)
        XCTAssertTrue(HelpTour.isActive(defaults: d), "the tour itself waits")
    }

    /// `FirstTwoWeeks` names topics by their raw value; a renamed one would silently drop out of the two weeks.
    func testTheHintsOfTwoWeeksAreRealTopicsThatLeadSomewhere() {
        for device in SetupDevice.allCases {
            for package in OnboardingPackage.allCases {
                let d = freshDefaults()
                var answers = SetupAnswers()
                answers.device = device
                answers.save(d)
                OnboardingPriorities.save([package], defaults: d)
                for name in FirstTwoWeeks.plan(goals: [package.rawValue], answers: answers) {
                    XCTAssertNotNil(HelpTopic(rawValue: name)?.target, name)
                }
                let start = Date(timeIntervalSince1970: 1_800_000_000)
                var topics: [HelpTopic] = []
                for day in 0..<FirstTwoWeeks.days {
                    let tip = HelpTips.inboxTip(now: start.addingTimeInterval(Double(day) * 86_400), dayKey: "d\(day)", defaults: d)
                    XCTAssertEqual(tip?.kind, .helpTip, "\(package) \(device) day \(day)")
                    if let topic = tip?.topic { topics.append(topic) }
                }
                XCTAssertEqual(Set(topics).count, FirstTwoWeeks.days)
                XCTAssertTrue(FirstTwoWeeks.leftOut(device).isDisjoint(with: topics.map(\.rawValue)))
            }
        }
    }

    func testATipMessageCarriesItsTopicInItsId() {
        let m = HelpTips.message(for: .backup, kind: .didYouKnow)
        XCTAssertEqual(m.id, "did-you-know:backup")
        XCTAssertEqual(m.body, HelpTopic.backup.body)
        var inbox = AppMessageInbox()
        _ = inbox.upsert(kind: .didYouKnow, id: m.id, title: m.title, body: m.body, now: 1_800_000_000)
        XCTAssertEqual(HelpTips.topic(ofMessage: inbox.messages[0]), .backup)
        XCTAssertEqual(AppMessageKind.didYouKnow.priority.notificationKind, nil, "a tip never notifies")
    }

    /// A tip raised before the language changed reads in the new one: its words come from the topic, not from storage.
    func testAStoredTipIsWrittenAgainFromItsTopic() {
        var inbox = AppMessageInbox()
        _ = inbox.upsert(kind: .helpTip, id: "help-tip:backup", title: "Alter Titel", body: "Alter Text", now: 1_800_000_000)
        XCTAssertEqual(inbox.messages[0].shownTitle, HelpTopic.backup.title)
        XCTAssertEqual(inbox.messages[0].shownBody, HelpTopic.backup.body)
        _ = inbox.upsert(kind: .smartAlarm, id: "smart-alarm:1", title: "Alter Titel", body: "Alter Text", now: 1_800_000_000)
        XCTAssertEqual(inbox.messages.last?.shownBody, AppMessageText.smartAlarm().body)
    }
}
