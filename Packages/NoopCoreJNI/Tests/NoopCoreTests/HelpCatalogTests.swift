import XCTest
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
}
