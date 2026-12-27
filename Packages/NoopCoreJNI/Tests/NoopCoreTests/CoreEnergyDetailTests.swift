import XCTest
import StrandAnalytics
import StrandCore
import WhoopStore
@testable import NoopCore

/// The Energy detail screen on Android (parity plan 2.3): a day without a minute-by-minute record says so, and the
/// comparison falls back to what the store can honestly show.
@MainActor
final class CoreEnergyDetailTests: XCTestCase {
    func testADayWithoutBucketsHasNoCurveAndSaysWhyTheComparisonIsMissing() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let settings = CoreGoalEnergy.settings(["sex": "male", "energyProfile":
            ["weightKg": 90.0, "heightCm": 180.0, "age": 40.0, "maxHR": 185.0]])
        let noProfile = await CoreEnergyDetail.read(reader: reader, settings: CoreGoalEnergy.settings([:]), day: nil,
                                                    comparison: "")
        XCTAssertTrue(noProfile.summaries.isEmpty)
        XCTAssertEqual(noProfile.comparison, "sevenDay")

        let week = await CoreEnergyDetail.read(reader: reader, settings: settings, day: nil, comparison: "sevenDay")
        XCTAssertEqual(week.day, week.today)
        XCTAssertTrue(week.points.isEmpty)
        XCTAssertTrue(week.comparisonPoints.isEmpty)
        XCTAssertEqual(week.comparisonUnavailable, "Not enough fully measured days yet to show a 7-day average.")

        let previous = await CoreEnergyDetail.read(reader: reader, settings: settings, day: "2026-10-20",
                                                   comparison: "previousDay")
        XCTAssertEqual(previous.day, "2026-10-20")
        XCTAssertEqual(previous.comparisonUnavailable, "The day before has no minute-by-minute record.")
        XCTAssertEqual(CoreEnergyDetail.previousDay("2026-03-01"), "2026-02-28")
    }

    /// A strap alone counts no active energy into the store: the tile and its page then stand on the energy model's days,
    /// and a health store's own figure keeps its day.
    func testActiveEnergyFillsOnlyTheDaysNoStoreCounted() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let settings = CoreGoalEnergy.settings(["sex": "male", "energyProfile":
            ["weightKg": 90.0, "heightCm": 180.0, "age": 40.0, "maxHR": 185.0]])
        let today = LogicalDay.key(Date())
        let from = MeasureFacts.dayKey(today, minusDays: 6)
        let counted = MeasureFacts.dayKey(today, minusDays: 2)
        _ = try await store.upsertMetricSeries([MetricPoint(day: counted, key: "active_kcal", value: 412)],
                                           deviceId: "apple-health")

        // Health Connect's import leaves active energy in its daily row alone.
        let connected = MeasureFacts.dayKey(today, minusDays: 3)
        _ = try await store.upsertAppleDaily([AppleDaily(day: connected, steps: nil, activeKcal: 377, basalKcal: nil,
                                                         vo2max: nil, avgHr: nil, maxHr: nil, walkingHr: nil, weightKg: nil)],
                                             deviceId: "health-connect")

        let summaries = await CoreEnergyDetail.read(reader: reader, settings: settings, day: nil, comparison: "").summaries
        let history = await CoreEnergyDetail.activeHistory(reader: reader, settings: settings, from: from, today: today)
        let byDay = Dictionary(uniqueKeysWithValues: zip(history.days, history.values))
        XCTAssertEqual(byDay[counted], 412)
        XCTAssertEqual(byDay[connected], 377)
        for summary in summaries where summary.day >= from && summary.day <= today && ![counted, connected].contains(summary.day) {
            XCTAssertEqual(byDay[summary.day], summary.active, "active energy of \(summary.day)")
        }

        let plain = await CoreEnergyDetail.activeHistory(reader: reader, settings: CoreGoalEnergy.settings([:]), from: from,
                                                         today: today)
        XCTAssertEqual(plain.days, [connected, counted], "without a profile only what a store counted")
    }
}
