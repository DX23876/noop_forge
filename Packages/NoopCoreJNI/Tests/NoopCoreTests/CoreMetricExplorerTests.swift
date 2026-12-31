import XCTest
import WhoopStore
import StrandCore
@testable import NoopCore

/// "All metrics" on Android: the search and both filters over the catalogue, and what a row says.
final class CoreMetricExplorerTests: XCTestCase {
    private func reader() async throws -> StoreReader {
        let store = try await WhoopStore.inMemory()
        let today = StoreReader.localDayKey(Date())
        _ = try await store.upsertMetricSeries([MetricPoint(day: today, key: "mood", value: 4)], deviceId: "noop-mood")
        _ = try await store.upsertMetricSeries([MetricPoint(day: "2024-01-05", key: "vo2max", value: 44.2)],
                                               deviceId: "health-connect")
        return StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
    }

    private func rows(_ page: CoreMetricExplorer.Page) -> [CoreMetricExplorer.Row] { page.categories.flatMap(\.rows) }

    func testTheSearchKeepsWhatMatches() async throws {
        let page = await CoreMetricExplorer.page(["query": "mood"], reader: try await reader())
        XCTAssertEqual(rows(page).map(\.key), ["mood"])
        XCTAssertNotNil(rows(page).first?.latest)
        let none = await CoreMetricExplorer.page(["query": "zzzz"], reader: try await reader())
        XCTAssertTrue(none.categories.isEmpty)
    }

    func testWithDataKeepsAMeasureWhoseReadingsAreOld() async throws {
        let page = await CoreMetricExplorer.page(["withData": true], reader: try await reader())
        XCTAssertEqual(Set(rows(page).map(\.key)), ["mood", "vo2max"])
        let vo2 = rows(page).first { $0.key == "vo2max" }
        XCTAssertNil(vo2?.latest)
        XCTAssertEqual(vo2?.sources, "Health Connect")
    }

    func testTheSourceFilterAndTheHistoryOfOneEntry() async throws {
        let reader = try await reader()
        let logged = await CoreMetricExplorer.page(["source": "logged"], reader: reader)
        XCTAssertFalse(rows(logged).contains { $0.source == "my-whoop" })
        let points = await CoreMetricExplorer.series(key: "vo2max", source: "apple-health", reader: reader)
        XCTAssertEqual(points.map(\.day), ["2024-01-05"])
    }

    func testTheCoachIsAskedAboutTheMoveThatHappened() {
        let down = MetricDetailInsights.coachQuestions(hasDelta: true, direction: -1, higherIsBetter: true)
        XCTAssertEqual(down.first, String(localized: "Why is this going down?"))
        XCTAssertEqual(down.count, 3)
        let flat = MetricDetailInsights.coachQuestions(hasDelta: true, direction: 0, higherIsBetter: true)
        XCTAssertEqual(flat.first, String(localized: "What is driving this?"))
    }
}
