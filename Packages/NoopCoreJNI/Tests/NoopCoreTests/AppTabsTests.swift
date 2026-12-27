import XCTest
@testable import NoopCore

/// The tab in Nutrition's place (`AppTabs`): what stands there, and where each page is found while it does or does not.
final class AppTabsTests: XCTestCase {
    func testNutritionStandsThereUntilSomethingElseIsChosen() {
        for stored in [nil, "", "nonsense", "today", "sleep", "food"] as [String?] {
            XCTAssertEqual(AppTabs.chosen(stored, coachOn: true), .food, "\(stored ?? "nil")")
        }
        for page in AppTabs.offered { XCTAssertEqual(AppTabs.chosen(page.rawValue, coachOn: true), page) }
        XCTAssertEqual(AppTabs.offered.first, .food)
    }

    /// Every offered page is the tab exactly while it is chosen, so each way to it knows whether to open the page.
    func testEveryWayToAPageKnowsWhetherItIsTheTab() {
        for stored in AppTabs.offered {
            for page in AppTabs.offered {
                XCTAssertEqual(AppTabs.isTab(page, stored: stored.rawValue, coachOn: true), page == stored, "\(page) with \(stored)")
            }
        }
        XCTAssertFalse(AppTabs.isTab(.water, stored: "water", coachOn: true), "a page under a fixed tab is none of the choices")
    }

    func testWithTheCoachOffItsPlaceGoesBackToNutrition() {
        XCTAssertEqual(AppTabs.chosen("coach", coachOn: false), .food)
        XCTAssertTrue(AppTabs.isTab(.food, stored: "coach", coachOn: false))
        XCTAssertFalse(AppTabs.choices(coachOn: false).contains(.coach))
        XCTAssertEqual(AppTabs.choices(coachOn: true), AppTabs.offered)
        // The other choices do not depend on it.
        XCTAssertEqual(AppTabs.chosen("trends", coachOn: false), .trends)
    }

    /// Every offered page has a name, words to be found by, and the search opens it.
    func testEveryChoiceIsFoundByTheSearchToo() {
        let found = AppPages.searchable(AppPages.Switches(nutritionTab: false))
        for page in AppTabs.offered {
            XCTAssertTrue(found.contains(page), "\(page)")
            XCTAssertFalse(AppPages.keywords(page).isEmpty)
        }
    }

    func testNutritionLeadsTheYouPageWhileItIsNoTab() async throws {
        XCTAssertFalse(AppPages.list(.you).flatMap(\.rows).map(\.id).contains(.food))
        let away = AppPages.Switches(nutritionTab: false)
        XCTAssertEqual(AppPages.list(.you, away).flatMap(\.rows).first?.id, .food)
        XCTAssertEqual(AppPages.place(.food), "Nutrition")
        XCTAssertEqual(AppPages.place(.food, nutritionTab: false), "You")
        // No page stands in two lists then either, and no colour twice in the group.
        let rows = AppPages.Tab.allCases.flatMap { AppPages.list($0, away) }.flatMap(\.rows)
        XCTAssertEqual(Set(rows.map(\.id)).count, rows.count)
        let topics = AppPages.list(.you, away).flatMap(\.rows).map(\.topic)
        XCTAssertEqual(Set(topics).count, topics.count)

        let text = await CoreCall.run("pages.all", #"{"nutritionTab":false}"#)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let lists = try XCTUnwrap(json["lists"] as? [String: [[String: Any]]])
        let you = try XCTUnwrap(lists["you"]?.first?["rows"] as? [[String: Any]])
        XCTAssertEqual(you.first?["id"] as? String, "food")
    }
}
