import XCTest
import WhoopStore
@testable import NoopCore

/// The one help source (onboarding round 7): every topic is complete, search finds by any word, and the coach's
/// "Show me" marker never reaches the screen.
final class HelpCatalogTests: XCTestCase {
    func testEveryTopicHasTextASectionAndMostATarget() {
        XCTAssertEqual(HelpTopic.allCases.count, 20)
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
        XCTAssertEqual(HelpTour.current(coachAvailable: true, defaults: d), .editTiles)
        HelpTour.mark(.bell, defaults: d)
        XCTAssertEqual(HelpTour.current(coachAvailable: true, defaults: d), .editTiles, "steps can be done in any order")
        HelpTour.mark(.editTiles, defaults: d)
        HelpTour.mark(.logEntry, coachAvailable: false, defaults: d)
        XCTAssertNil(HelpTour.current(coachAvailable: false, defaults: d), "without a coach three steps finish it")
        XCTAssertFalse(HelpTour.isActive(defaults: d))
    }

    func testTipsComeOneADayNeverTwiceAndNeverDuringTheTour() {
        let d = freshDefaults()
        HelpTour.start(defaults: d)
        XCTAssertNil(HelpTips.next(visible: [.rings], dayKey: "2026-11-28", defaults: d))
        HelpTour.skip(defaults: d)
        XCTAssertEqual(HelpTips.next(visible: [.editTiles, .rings, .status], dayKey: "2026-11-28", defaults: d), .rings,
                       "a tour step is never a tip")
        HelpTips.dismiss(.rings, defaults: d)
        XCTAssertNil(HelpTips.next(visible: [.rings, .status], dayKey: "2026-11-28", defaults: d), "one a day")
        XCTAssertEqual(HelpTips.next(visible: [.rings, .status], dayKey: "2026-11-29", defaults: d), .status)
        HelpTips.setEnabled(false, defaults: d)
        XCTAssertNil(HelpTips.next(visible: [.status], dayKey: "2026-11-29", defaults: d))
    }
}
