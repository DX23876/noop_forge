import StrandImport
@testable import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// The list of all routes: what a search finds, the order, and favourites that outlive the session they were set on.
final class RouteShelfTests: XCTestCase {
    private let now = 1_790_000_000

    private func item(_ id: String, _ words: String, _ meters: Double, climb: Double? = nil, north: Double = 0, family: String = "running", isFavourite: Bool = false) -> RouteShelf.Item {
        RouteShelf.Item(id: id, words: words, family: family, distanceM: meters, climbM: climb, start: RouteFix(lat: 50 + north, lon: 8), isFavourite: isFavourite)
    }

    func testTheOrderAndTheSearch() {
        let items = [item("a", "Café am See Running", 9_000, climb: 50, north: 0.3), item("b", "Forest Running", 5_000, north: 0.1, isFavourite: true),
                     item("c", "Pass Cycling", 60_000, climb: 900, north: 0.2, family: "cycling")]
        func ids(_ w: RouteShelf.Wish) -> [String] { RouteShelf.shown(items, w).map(\.id) }
        XCTAssertEqual(ids(.init()), ["b", "a", "c"]); XCTAssertEqual(ids(.init(order: .shortest)), ["b", "a", "c"]); XCTAssertEqual(ids(.init(order: .longest)), ["c", "a", "b"])
        XCTAssertEqual(ids(.init(order: .climb)), ["c", "a", "b"], "one without a known climb stands last")
        XCTAssertEqual(ids(.init(order: .nearest, from: RouteFix(lat: 50.21, lon: 8))), ["c", "a", "b"]); XCTAssertEqual(ids(.init(order: .nearest)), ["b", "a", "c"])
        XCTAssertEqual(ids(.init(search: "cafe run")), ["a"]); XCTAssertEqual(ids(.init(search: "  ")).count, 3); XCTAssertEqual(ids(.init(search: "river")), [])
        XCTAssertEqual(ids(.init(family: "cycling")), ["c"])
        XCTAssertEqual(Set(RouteShelf.Order.allCases.map { RouteShelfText.order($0).key }).count, RouteShelf.Order.allCases.count)
    }

    func testAFavouriteStaysOneWhenTheWayIsTakenAgain() async throws {
        let store = try await WhoopStore.inMemory()
        let line = (0...60).map { RouteFix(lat: 50 + Double($0) * 50 / 111_195, lon: 8) }, other = line.map { RouteFix(lat: $0.lat, lon: 8.1) }
        func own(_ id: String, _ line: [RouteFix]) -> OwnRoutes.Own {
            OwnRoutes.Own(sessionId: id, family: .running, distanceM: 3_000, climbM: nil, lastDay: "2026-06-01", times: 2, isLoop: false, line: line)
        }
        try await RouteShelf.mark("session:strap|1|Running", line: line, isFavourite: true, store: store, now: now)
        var page = OwnRouteBook.Page(routes: [own("strap|9|Running", line), own("strap|5|Running", other)], courses: [], planned: [], families: [.running])
        var marks = try await RouteShelf.favourites(store: store)
        XCTAssertEqual(RouteShelf.marked(page, by: marks), ["session:strap|9|Running"])
        page.favourites = RouteShelf.marked(page, by: marks)
        XCTAssertEqual(RouteShelf.items(page) { _ in "Run" }.map(\.isFavourite), [true, false])
        let isOne = try await RouteShelf.isFavourite("session:strap|9|Running", line: line, store: store); XCTAssertTrue(isOne)
        let isNone = try await RouteShelf.isFavourite("session:strap|5|Running", line: other, store: store); XCTAssertFalse(isNone)
        try await RouteShelf.mark("session:strap|9|Running", line: line, isFavourite: false, store: store, now: now)
        marks = try await RouteShelf.favourites(store: store)
        XCTAssertTrue(marks.isEmpty, "the mark set on the older session goes too")
    }

    func testADeletedPlanTakesItsMarkAlongAndASplitKeepsTheWhole() async throws {
        let store = try await WhoopStore.inMemory()
        let plan = [0.0, 0.02, 0.05].reduce(RoutePlan()) { $0.applying(.add(RouteFix(lat: 50 + $1, lon: 8))) }
        let whole = try await PlannedRouteBook.save(plan, name: "Canal", store: store, now: now)
        try await RouteShelf.mark("plan:\(whole.id)", line: whole.plan.line, isFavourite: true, store: store, now: now)
        let page = try await OwnRouteBook.page(store: store, now: now, timeZone: .current)
        XCTAssertEqual(page.favourites, ["plan:\(whole.id)"]); XCTAssertEqual(page.families, [.running])
        let parts = try await PlannedRouteBook.split(whole.plan, at: 1, name: whole.name, store: store, now: now + 5)
        XCTAssertEqual(parts.map(\.name), ["Canal 1", "Canal 2"])
        let all = try await PlannedRouteBook.all(store: store); XCTAssertEqual(all.map(\.name), ["Canal 1", "Canal 2", "Canal"])
        do { try await PlannedRouteBook.split(whole.plan, at: 0, name: "", store: store, now: now); XCTFail("nothing before the start") } catch { XCTAssertEqual(error as? PlannedRouteBook.Refusal, .notReady) }
        try await PlannedRouteBook.delete(whole.id, store: store)
        let marks = try await RouteShelf.favourites(store: store); XCTAssertTrue(marks.isEmpty)
    }
}
