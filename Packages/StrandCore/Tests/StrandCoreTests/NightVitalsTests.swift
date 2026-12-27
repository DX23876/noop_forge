import WhoopStore
import XCTest
@testable import StrandCore

/// The one rule for a night's vitals: which source gives a night its value, and which night a tile shows.
final class NightVitalsTests: XCTestCase {
    private func merged(_ lanes: [(NightVitals.Origin, [(String, Double)])]) -> [NightVitals.Point] {
        NightVitals.merged(lanes.map { (origin: $0.0, values: $0.1.map { (day: $0.0, value: $0.1) }) })
    }

    func testTheFirstLaneThatHasTheNightGivesIt() {
        let points = merged([(.imported, [("2026-06-10", 97)]), (.computed, []), (.strapOxygen, [("2026-06-10", 94), ("2026-06-12", 95)])])
        XCTAssertEqual(points, [.init(day: "2026-06-10", value: 97, origin: .imported),
                                .init(day: "2026-06-12", value: 95, origin: .strapOxygen)])
    }

    /// The report from Spain: an imported figure of a few days ago stood in front of what the strap measured last night.
    func testTheNewestNightWinsOverABetterSource() {
        let points = merged([(.imported, [("2026-06-10", 97)]), (.strapOxygen, [("2026-06-13", 94)])])
        let shown = NightVitals.current(points, todayKey: "2026-06-13")
        XCTAssertEqual(shown?.day, "2026-06-13")
        XCTAssertEqual(shown?.value, 94)
    }

    func testAnOldNightIsNotTheCurrentOne() {
        XCTAssertNil(NightVitals.current(merged([(.imported, [("2026-05-01", 97)])]), todayKey: "2026-06-13"))
    }

    func testWhatIsNoReadingFillsNoNight() {
        XCTAssertEqual(merged([(.imported, [("a", 0), ("b", .nan)]), (.health, [("a", 60), ("b", 61)])]).map(\.origin), [.health, .health])
    }

    /// Only the strap's own series holds the night, which never changes a daily row.
    func testTheStrapsOwnOxygenIsReadFromItsSeries() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertMetricSeries([MetricPoint(day: "2026-06-13", key: "spo2_candidate", value: 94)], deviceId: "strap-noop")
        let reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        let points = await reader.nightVital(key: "spo2", from: "2026-06-01", to: "2026-06-30")
        XCTAssertEqual(points, [.init(day: "2026-06-13", value: 94, origin: .strapOxygen)])
        let none = await reader.nightVital(key: "steps", from: "2026-06-01", to: "2026-06-30")
        XCTAssertTrue(none.isEmpty)
    }
}
