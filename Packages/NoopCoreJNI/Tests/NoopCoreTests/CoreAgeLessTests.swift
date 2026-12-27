import XCTest
import StrandAnalytics
import StrandCore
import WhoopStore
@testable import NoopCore

/// AgeLess on Android (parity plan 2.3): the core reads the stored week through the shared snapshot and hands the
/// screen every resolved number.
@MainActor
final class CoreAgeLessTests: XCTestCase {
    func testStoredWeekIsPricedWithItsMeasures() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Date()
        let day = StoreReader.localDayKey(now.addingTimeInterval(-2 * 86_400))
        _ = try await store.upsertMetricSeries([
            MetricPoint(day: day, key: DailyAnalysis.healthspanAgeKey, value: 38),
            MetricPoint(day: day, key: DailyAnalysis.healthspanInputKey(.sleepDuration), value: 6.5),
            MetricPoint(day: day, key: DailyAnalysis.healthspanInputKey(.dailySteps), value: 6_000),
            MetricPoint(day: day, key: DailyAnalysis.healthspanInputKey(.restingHR), value: 62),
            MetricPoint(day: day, key: DailyAnalysis.healthspanCoveredDaysKey, value: 40),
        ], deviceId: "my-whoop-noop")

        let none = await CoreAgeLess.snapshot(reader: reader, age: 0, sex: "male", now: now)
        XCTAssertTrue(none.weeks.isEmpty)
        let output = await CoreAgeLess.snapshot(reader: reader, age: 40, sex: "male", now: now)
        let week = try XCTUnwrap(output.weeks.last)
        XCTAssertEqual(week.day, day)
        XCTAssertEqual(week.actualAge, 40)
        XCTAssertTrue(week.provisional)
        let steps = try XCTUnwrap(week.details.first { $0.component == "dailySteps" })
        XCTAssertNotNil(steps.valueText)
        XCTAssertNotNil(steps.position)
        XCTAssertNotNil(steps.place)
        XCTAssertEqual(steps.of, 3)
        // Better is to the right on every curve, also where lower is better.
        XCTAssertEqual(output.measures.count, HealthspanEngine.Component.allCases.count)
        for m in output.measures { XCTAssertGreaterThanOrEqual(m.ticks.first ?? 0, m.ticks.last ?? 0, m.component) }
        XCTAssertNil(output.building)
        XCTAssertNotNil(week.levers.first?.goalTemplate)
        XCTAssertFalse(week.levers.isEmpty)
        XCTAssertEqual(week.delta, week.age - week.actualAge, accuracy: 1e-9)
    }

    /// Before the first age: the count and the missing parts of the last pass, or that the age is being worked out when
    /// the nights are there and no pass has stored a count (the iPhone's `ForgeAgeLessBuilding`).
    func testFirstNightsSayWhatIsMissing() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Date()
        let none = await CoreAgeLess.snapshot(reader: reader, age: 40, sex: "male", now: now)
        let empty = try XCTUnwrap(none.building)
        XCTAssertFalse(empty.calculating)
        XCTAssertEqual(empty.nights, 0)
        XCTAssertEqual(empty.need, HealthspanWindow.minimumNights)
        XCTAssertTrue(empty.parts.allSatisfy(\.missing))

        let gap = HealthspanWindow.Gap(nights: 12, missing: [.dailySteps])
        let some = CoreAgeLess.building(gap: gap, slept: 12)
        XCTAssertEqual(some.nights, 12)
        XCTAssertEqual(some.parts.filter(\.missing).map(\.component), ["dailySteps"])
        XCTAssertTrue(CoreAgeLess.building(gap: nil, slept: 30).calculating)
        XCTAssertFalse(CoreAgeLess.building(gap: nil, slept: 29).calculating)
        XCTAssertFalse(CoreAgeLess.building(gap: gap, slept: 30).calculating)
    }

    /// The weekly fitness age beside it: a value at the end of the scale is a bound, and without one the rows say what
    /// is missing.
    func testFitnessAgeStates() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Date()
        let none = await CoreAgeLess.fitness(reader: reader, age: 40, sex: "male", heightCm: 180, weightKg: 80,
                                             waistCm: 0, manualVO2: nil, now: now)
        XCTAssertNil(none.value)
        XCTAssertEqual(none.confidence, "notReady")
        XCTAssertEqual(none.rows.filter(\.fixable).map(\.key), ["waist"])
        XCTAssertTrue(none.needsWaist)

        let day = StoreReader.localDayKey(now.addingTimeInterval(-86_400))
        _ = try await store.upsertMetricSeries([MetricPoint(day: day, key: "fitness_age", value: 20)],
                                               deviceId: "my-whoop-noop")
        let floor = await CoreAgeLess.fitness(reader: reader, age: 40, sex: "male", heightCm: 180, weightKg: 80,
                                              waistCm: 90, manualVO2: (day: day, value: 55), now: now)
        XCTAssertEqual(floor.value, "≤20")
        XCTAssertEqual(floor.younger, true)
        XCTAssertEqual(floor.vo2max, 55)
        XCTAssertTrue(floor.stops)
    }
}

/// The daily-rhythm readout on Android (parity plan 2.3): a stored reading crosses with its words resolved.
@MainActor
final class CoreRhythmAgeTests: XCTestCase {
    func testStoredReadingCrossesWithItsWords() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Date()
        let day = StoreReader.localDayKey(now.addingTimeInterval(-86_400))
        let empty = await CoreRhythmAge.snapshot(reader: reader, now: now)
        XCTAssertEqual(empty.state, "empty")
        var points = [MetricPoint(day: day, key: DailyAnalysis.rhythmHoursKey, value: 160),
                      MetricPoint(day: day, key: DailyAnalysis.rhythmAdvanceKey, value: 2.5),
                      MetricPoint(day: day, key: DailyAnalysis.rhythmMesorKey, value: 20),
                      MetricPoint(day: day, key: DailyAnalysis.rhythmAmplitudeKey, value: 15),
                      MetricPoint(day: day, key: DailyAnalysis.rhythmPeakKey, value: 14)]
        for h in 0..<24 { points.append(MetricPoint(day: day, key: DailyAnalysis.rhythmHourKey(h), value: Double(h % 12) * 3)) }
        _ = try await store.upsertMetricSeries(points, deviceId: "my-whoop-noop")
        let output = await CoreRhythmAge.snapshot(reader: reader, now: now)
        XCTAssertEqual(output.state, "reading")
        XCTAssertEqual(output.advance, 2.5)
        XCTAssertEqual(output.hourly.count, 24)
        XCTAssertEqual(output.typical.count, 24)
        XCTAssertNotNil(output.lever)
        XCTAssertEqual(output.history.map(\.advance), [2.5])
    }
}
