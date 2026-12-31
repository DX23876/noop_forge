import XCTest
@testable import NoopCore

/// The one page table both phones read (`AppPages`), and its way to Android (`pages.all`).
final class CoreAppPagesTests: XCTestCase {
    private let everything = AppPages.Switches(cycle: true, ageless: true, dailyRhythm: true, beatToBeat: true, coach: true,
                                               cycleOffered: true, sober: true, medication: true, forgecore: true)

    func testEveryPageInAListIsFoundByTheSearch() {
        let found = Set(AppPages.searchable(everything))
        for tab in AppPages.Tab.allCases {
            for row in AppPages.list(tab, everything).flatMap(\.rows) where !row.id.isAction {
                XCTAssertTrue(found.contains(row.id), "\(row.id) stands under \(tab) and the search misses it")
            }
        }
    }

    func testEveryPageHasWordsOfItsOwnAndEveryNameIsUsedOnce() {
        let pages = AppPages.searchable(everything)
        for id in pages { XCTAssertFalse(AppPages.keywords(id).isEmpty, "\(id) is found by its title only") }
        XCTAssertEqual(Set(pages.map(AppPages.title)).count, pages.count, "two pages share a name")
    }

    func testNoPageStandsTwiceAndNoColourTwiceInOneGroup() {
        let hue: [AppPages.Topic: AppPages.Hue] = [.heart: .red, .sleep: .indigo, .training: .orange, .food: .green, .water: .teal,
                                                   .coach: .purple, .body: .pink, .device: .blue, .mind: .mint, .journal: .brown,
                                                   .goals: .yellow, .neutral: .gray]
        let groups = AppPages.Tab.allCases.flatMap { AppPages.list($0, everything) }
        let rows = groups.flatMap(\.rows)
        XCTAssertEqual(Set(rows.map(\.id)).count, rows.count, "a page stands in two lists")
        for group in groups {
            let hues = group.rows.map { $0.hue ?? hue[$0.topic]! }
            XCTAssertEqual(Set(hues).count, hues.count, "a colour twice in \(group.title ?? "the list")")
        }
    }

    /// The two largest parts of Training were reached only through the followed plan's card (navigation round 2026-12-23).
    func testTheStudioAndTheRaceLeadTrainingsList() {
        XCTAssertEqual(AppPages.list(.training).first?.rows.prefix(2).map(\.id), [.trainingStudio, .race])
    }

    func testASwitchTakesItsRowOutOfTheListAndTheSearch() {
        let off = AppPages.Switches(cycle: false, ageless: false, dailyRhythm: false, beatToBeat: false, coach: false)
        let gone: Set<AppPages.ID> = [.cycle, .ageless, .dailyRhythm, .heartRhythm, .coach]
        XCTAssertTrue(gone.isDisjoint(with: AppPages.searchable(off)))
        XCTAssertTrue(gone.isDisjoint(with: AppPages.list(.health, off).flatMap(\.rows).map(\.id)))
    }

    func testAndroidGetsTheSameTable() async throws {
        let text = await CoreCall.run("pages.all", #"{"cycle":true,"dailyRhythm":true,"cycleOffered":true,"sober":true,"medication":true,"forgecore":true}"#)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let search = try XCTUnwrap(json["search"] as? [[String: Any]])
        var android = everything
        android.apple = false
        XCTAssertEqual(search.compactMap { $0["id"] as? String }, AppPages.searchable(android).map(\.rawValue))
        XCTAssertFalse(search.contains { $0["id"] as? String == "shortcutsExport" }, "Android has no page for it")
        XCTAssertEqual(search.first { $0["id"] as? String == "startWorkout" }?["opens"] as? String, "startWorkout")
        let lists = try XCTUnwrap(json["lists"] as? [String: [[String: Any]]])
        XCTAssertEqual(Set(lists.keys), Set(AppPages.Tab.allCases.map(\.rawValue)))
        func rows(_ list: String) throws -> [[String: Any]] { try XCTUnwrap(lists[list]).flatMap { $0["rows"] as? [[String: Any]] ?? [] } }
        XCTAssertEqual(try rows("health").compactMap { $0["id"] as? String }, AppPages.list(.health, everything).flatMap(\.rows).map(\.id.rawValue))
        // An import of a Mi Band has its page on Android too (missing until 2026-12-27).
        XCTAssertTrue(try rows("data").contains { $0["id"] as? String == "miBand" })
        XCTAssertEqual(try rows("history").first { $0["id"] as? String == "dailyRhythm" }?["subtitle"] as? String, "Experiment · When you move over the day")
    }

    /// The usability round (2026-12-26) moved these pages out of the tabs' lists. Each still has a home and the search.
    func testEveryPageThatMovedStandsInItsNewList() {
        func ids(_ tab: AppPages.Tab) -> Set<AppPages.ID> { Set(AppPages.list(tab, everything).flatMap(\.rows).map(\.id)) }
        XCTAssertTrue(ids(.health).contains(.history))
        XCTAssertEqual(ids(.history), [.trends, .weeklyReport, .dailyRhythm, .whatWorks, .allMetrics, .compare])
        XCTAssertTrue(ids(.you).isSuperset(of: [.strap, .data, .learned, .help, .achievements]))
        XCTAssertTrue(ids(.data).isSuperset(of: [.dataSources, .appleHealth, .backup, .exportAll, .deleteAll, .storage, .yourData]))
        XCTAssertEqual(AppPages.list(.health, everything).flatMap(\.rows).filter { ![.sober, .medication].contains($0.id) }.count, 13)
        let found = Set(AppPages.searchable(everything))
        XCTAssertTrue(found.isSuperset(of: [.live, .muscles, .arrangeToday, .data, .history, .trends, .backup, .dataSources]))
    }

    /// The Data page's permissions: each phone lists only what it has, and Android gets a word for every state.
    func testThePermissionsNameWhatEachIsFor() async throws {
        let text = await CoreCall.run("pages.permissions", "{}")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let rows = try XCTUnwrap(json["rows"] as? [[String: String]])
        XCTAssertEqual(rows.compactMap { $0["id"] }, ["bluetooth", "notifications", "location", "health", "microphone", "camera", "calendar",
                                                      "wristAlerts", "calls", "quiet"])
        XCTAssertEqual(rows.first { $0["id"] == "health" }?["title"], "Health Connect")
        XCTAssertTrue(rows.allSatisfy { !($0["purpose"] ?? "").isEmpty })
        XCTAssertEqual(Set((json["states"] as? [String: String] ?? [:]).keys), Set(AppPermissions.State.allCases.map(\.rawValue)))
        XCTAssertFalse(AppPermissions.kinds(apple: true).contains(.wristAlerts))
    }

    /// Round B: a page is in no list and in no search before its package has filled it, whatever is switched on.
    func testAPageWithoutContentIsFoundNowhere() {
        let ready: [AppPages.ID: Bool] = [
            .programmes: PageReady.programmes, .movementCheck: PageReady.programmes, .daySession: PageReady.daySession, .runWalk: PageReady.runWalk, .planPause: PageReady.planPause, .speed: PageReady.speed,
            .heat: PageReady.heat, .strengthTest: PageReady.strengthTest, .ways: PageReady.ways, .planRoute: PageReady.planRoute, .privatePlaces: PageReady.privatePlaces,
            .newRoutes: PageReady.newRoutes, .yearInSport: PageReady.yearInSport, .mealPlan: PageReady.mealPlan,
            .shoppingList: PageReady.shoppingList, .labReport: PageReady.labReport, .sober: PageReady.sober, .medication: PageReady.medication,
            .ageSliders: PageReady.ageSliders, .strapHelp: PageReady.strapHelp, .forgecore: PageReady.forgecore, .bodyScan: PageReady.bodyScan,
            .recordDay: PageReady.recordDay, .skillLadders: PageReady.skillLadders, .repCounter: PageReady.repCounter]
        let found = Set(AppPages.searchable(everything))
        let listed = Set(AppPages.Tab.allCases.flatMap { AppPages.list($0, everything) }.flatMap(\.rows).map(\.id))
        for (id, isReady) in ready {
            XCTAssertEqual(found.contains(id), isReady, "\(id)")
            if !isReady { XCTAssertFalse(listed.contains(id), "\(id) is a dead row") }
        }
    }

    /// Extras stands in You only while it has something to offer; Forgecore only while its switch is on.
    func testWhatThePersonHasToWantFirst() {
        func you(_ s: AppPages.Switches) -> [AppPages.ID] { AppPages.list(.you, s).flatMap(\.rows).map(\.id) }
        XCTAssertTrue(you(AppPages.Switches(cycleOffered: true)).contains(.extras))
        XCTAssertEqual(you(AppPages.Switches()).contains(.extras), PageReady.sober || PageReady.medication || PageReady.figure)
        let off = Set(AppPages.Tab.allCases.flatMap { AppPages.list($0, AppPages.Switches()) }.flatMap(\.rows).map(\.id))
        XCTAssertTrue(off.isDisjoint(with: [.sober, .medication, .forgecore]))
        XCTAssertFalse(AppPages.searchable(AppPages.Switches()).contains(.forgecore))
        // Somebody who looks for the counter finds it before it is on, and lands on Extras.
        XCTAssertEqual(AppPages.searchable(AppPages.Switches()).contains(.sober), PageReady.sober)
        XCTAssertEqual(AppPages.title(.forgecore), "Core Battery")
    }

    /// Something to do is carried out through the ways the help already knows, never through a page of its own.
    func testWhatTheSearchDoesHasAWay() {
        for id in [AppPages.ID.startWorkout, .status, .addDevice, .arrangeToday, .addSleep] { XCTAssertNotNil(id.opens, "\(id)") }
        XCTAssertNil(AppPages.ID.weight.opens)
    }
}
