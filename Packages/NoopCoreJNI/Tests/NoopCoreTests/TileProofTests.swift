import XCTest
@testable import NoopCore
import StrandCore
import StrandImport
import WhoopStore

/// The owner's test (2026-12-27): every measure the gallery offers, hidden or placed, shows today's value whenever the
/// store holds one, whichever source it came from; the value and the day its own page has; and a reason when there is
/// none. The list is the gallery's own (`TileMeasures.all`), so a new tile fails here by name until it is proven.
///
/// A blood oxygen the strap measured stood on the page and not on the tile, because each read its own mix of sources.
final class TileProofTests: XCTestCase {
    private static let today = "2026-10-20"
    private static let strap = "my-whoop", computed = "my-whoop-noop"

    /// One place a measure can be stored in, and what today's value is there.
    private struct Source {
        let name: String
        let value: Double
        let write: (WhoopStore) async throws -> Void
    }

    /// Today's daily row with only what a test names.
    private static func row(sleep: Double? = nil, restingHr: Int? = nil, hrv: Double? = nil, recovery: Double? = nil,
                            strain: Double? = nil, spo2: Double? = nil, skinDev: Double? = nil, resp: Double? = nil,
                            steps: Int? = nil, kcal: Double? = nil, skin: Double? = nil) -> DailyMetric {
        DailyMetric(day: today, totalSleepMin: sleep, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                    disturbances: nil, restingHr: restingHr, avgHrv: hrv, recovery: recovery, strain: strain, exerciseCount: nil,
                    spo2Pct: spo2, skinTempDevC: skinDev, respRateBpm: resp, steps: steps, activeKcalEst: kcal, skinTempC: skin)
    }

    /// The daily row, once from the strap's own export and once as worked out here.
    private static func rows(_ value: Double, _ row: DailyMetric) -> [Source] {
        [(strap, "imported row only"), (computed, "row worked out here only")].map { id, name in
            Source(name: name, value: value) { _ = try await $0.upsertDailyMetrics([row], deviceId: id) }
        }
    }

    private static func series(_ id: String, _ key: String, _ value: Double, name: String) -> Source {
        Source(name: name, value: value) {
            _ = try await $0.upsertMetricSeries([MetricPoint(day: today, key: key, value: value)], deviceId: id)
        }
    }

    /// The two phone health stores.
    private static func health(_ key: String, _ value: Double) -> [Source] {
        [series(MetricResolver.appleHealthSource, key, value, name: "Apple Health only"),
         series(MetricResolver.healthConnectSource, key, value, name: "Health Connect only")]
    }

    private static func appleDaily(_ value: Double, steps: Int? = nil, kcal: Double? = nil) -> [Source] {
        [(MetricResolver.appleHealthSource, "Apple Health's day only"),
         (MetricResolver.healthConnectSource, "Health Connect's day only")].map { id, name in
            Source(name: name, value: value) {
                _ = try await $0.upsertAppleDaily([AppleDaily(day: today, steps: steps, activeKcal: kcal, basalKcal: nil,
                                                              vo2max: nil, avgHr: nil, maxHr: nil, walkingHr: nil, weightKg: nil)],
                                                  deviceId: id)
            }
        }
    }

    /// Every source a measure can come from alone. A key without an entry fails the test below.
    private static func sources(_ key: String) -> [Source] {
        switch key {
        case "recovery": return rows(71, row(recovery: 71))
        case "strain": return rows(43, row(strain: 43))
        case "sleep_performance": return [series(strap, key, 88, name: "imported series only"),
                                          series(computed, key, 82, name: "series worked out here only")]
        case "sleep_total_min": return rows(431, row(sleep: 431))
        case "sleep_debt_min": return [series(strap, key, 65, name: "imported series only"),
                                       series(computed, key, 40, name: "series worked out here only")]
        case "steps": return rows(6_400, row(steps: 6_400)) + appleDaily(5_200, steps: 5_200)
        // Health Connect's import keeps active energy in its daily row alone; Apple's import writes both. The strap's
        // daily row is no source of it (`testTheStrapsWholeDayBurnIsNeverActiveEnergy`).
        case "active_kcal": return health(key, 505) + appleDaily(480, kcal: 480)
        case "hr_zones13_min", "hr_zones45_min": return [series(strap, key, 34, name: "imported series only")]
        case "hrv": return rows(58, row(hrv: 58)) + [series(NightVitals.bandSource, key, 51, name: "another band only")]
        case "rhr": return rows(52, row(restingHr: 52)) + [series(NightVitals.bandSource, key, 57, name: "another band only")]
        case "resp_rate": return rows(14.6, row(resp: 14.6))
        case "spo2": return rows(96, row(spo2: 96)) + health(key, 95)
            + [series(computed, "spo2_candidate", 94, name: "the strap's own reading only"),
               series(NightVitals.bandSource, key, 97, name: "another band only")]
        case "skin_temp": return rows(0.3, row(skinDev: 0.3)) + rows(33.8, row(skin: 33.8))
        case "vo2max": return health(key, 46.2)
        case "stress", "vitality": return [series(strap, key, 1.4, name: "imported series only"),
                                           series(computed, key, 1.2, name: "series worked out here only")]
        case "weight": return health(key, 81.5) + [series(WhoopStore.noopWeightSourceId, key, 80.9, name: "typed weigh-in only")]
        case "body_fat", "lean_mass": return health(key, 21.4) + [Source(name: "typed on the Body page only", value: 20.7) {
                _ = try await $0.upsertLabMarkers([LabMarkerRow(id: "typed", deviceId: strap, markerKey: key,
                                                                category: LabMarkerCategory.bodyMeasurement.rawValue, day: today,
                                                                takenAt: 1_792_500_000, value: 20.7, valueText: nil, unit: "",
                                                                source: "manual", note: nil, referenceText: nil)])
            }]
        case "calories_in", "protein_g": return health(key, 1_900)
            + [series("nutrition-csv", key, 2_050, name: "imported food diary only"),
               series(WhoopStore.foodLogSourceId, key, 2_100, name: "own food log only")]
        case "mood": return [series("noop-mood", key, 72, name: "check-in only")]
        default: return []
        }
    }

    private func history(_ key: String, _ store: WhoopStore, from: String) async -> TileHistory {
        let reader = StoreReader(store: store, activeDeviceId: Self.strap, registeredWhoopIds: [Self.strap])
        return await reader.tileHistory(key: key, from: from, to: Self.today,
                                        dailyRows: await CoreRead.dailyRows(from: from, to: Self.today, reader: reader),
                                        suppressedSleepWakeDays: [])
    }

    private func tile(_ key: String, _ store: WhoopStore) async -> TileReading {
        await history(key, store, from: MeasureFacts.dayKey(Self.today, minusDays: TileMeasures.windowDays(forKey: key) - 1))
            .reading(key: key, todayKey: Self.today)
    }

    func testEveryTileShowsTodaysValueFromEachSourceItCanComeFrom() async throws {
        for key in TileMeasures.keys {
            let sources = Self.sources(key)
            XCTAssertFalse(sources.isEmpty, "the tile \(key) has no proof: name where its value can come from in TileProofTests.sources")
            for source in sources {
                let store = try await WhoopStore.inMemory()
                try await source.write(store)
                let shown = await tile(key, store)
                XCTAssertEqual(shown.state, .today, "the tile \(key) shows nothing for today with \(source.name)")
                XCTAssertEqual(shown.value ?? -1, source.value, accuracy: 0.001, "the tile \(key) with \(source.name)")
                XCTAssertEqual(shown.day, Self.today, "the tile \(key) with \(source.name)")
                XCTAssertNil(shown.line(key: key, todayKey: Self.today), "a figure of today's needs no words: \(key)")
                // The page reads the same measure over all of its days, not the tile's window.
                let page = await history(key, store, from: "0001-01-01")
                XCTAssertEqual(page.days.last, shown.day, "the page of \(key) ends on another day with \(source.name)")
                XCTAssertEqual(page.values.last, shown.value, "the page of \(key) has another value with \(source.name)")
            }
        }
    }

    /// `activeKcalEst` holds the whole burn of the worn day, resting part included, whatever its name says. As active
    /// energy it would count the resting part twice, so the tile stays without a value until the energy model has one.
    func testTheStrapsWholeDayBurnIsNeverActiveEnergy() async throws {
        for id in [Self.strap, Self.computed] {
            let store = try await WhoopStore.inMemory()
            _ = try await store.upsertDailyMetrics([Self.row(kcal: 2_310)], deviceId: id)
            let shown = await tile("active_kcal", store)
            XCTAssertEqual(shown, .nothing, id)
        }
    }

    /// Apple Health's figure stands before Health Connect's, and a store's series before its daily row.
    func testActiveEnergyTakesOneSourceADay() async throws {
        let store = try await WhoopStore.inMemory()
        for source in Self.appleDaily(480, kcal: 480) + Self.health("active_kcal", 505).suffix(1) { try await source.write(store) }
        let fromAppleRow = await tile("active_kcal", store)
        XCTAssertEqual(fromAppleRow.value, 480)
        try await Self.health("active_kcal", 520)[0].write(store)
        let fromAppleSeries = await tile("active_kcal", store)
        XCTAssertEqual(fromAppleSeries.value, 520)
    }

    func testEveryTileSaysWhyItIsEmpty() async throws {
        let store = try await WhoopStore.inMemory()
        for key in TileMeasures.keys {
            let shown = await tile(key, store)
            XCTAssertEqual(shown, .nothing, key)
            XCTAssertFalse((shown.line(key: key, todayKey: Self.today) ?? "").isEmpty, "the empty tile \(key) says nothing")
        }
    }

    /// What is stored belongs to an earlier day: the tile dates it, or says that today has none yet, never passes it off
    /// as today's.
    func testEveryTileDatesAnOlderValue() async throws {
        for key in TileMeasures.keys {
            for (days, name) in [(1, "yesterday"), (20, "three weeks ago")] {
                let day = MeasureFacts.dayKey(Self.today, minusDays: days)
                let shown = TileReading.of(key: key, points: [(day: day, value: 50)], todayKey: Self.today)
                XCTAssertNotEqual(shown.state, .today, "\(key) \(name)")
                XCTAssertNotNil(shown.line(key: key, todayKey: Self.today), "the tile \(key) shows a value of \(name) without its day")
                XCTAssertEqual(shown.day, day, key)
                switch TileMeasures.standing(forKey: key) {
                case .dayTotal: XCTAssertNil(shown.value, "\(key): \(name)'s total is not today's")
                case .night: XCTAssertEqual(shown.value != nil, days == 1, "\(key) \(name)")
                case .lasting: XCTAssertNotNil(shown.value, "\(key) \(name)")
                }
            }
        }
    }

    /// In a full store the tile, the day document, and the score and vital pages name one value for one day.
    func testATileSaysWhatTheOtherReadersOfItsMeasureSay() async throws {
        let store = try await WhoopStore.inMemory()
        let noon = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12)))
        try await DemoDataset.seed(store: store, today: noon)
        // A night whose saturation only the strap's own reading has, over a month of imported ones: the reported case.
        _ = try await store.upsertMetricSeries([MetricPoint(day: Self.today, key: "spo2_candidate", value: 94)],
                                               deviceId: DemoDataset.computedDeviceId)
        let reader = StoreReader(store: store, activeDeviceId: DemoDataset.deviceId, registeredWhoopIds: [DemoDataset.deviceId])
        let pages: [String: CoreRead.Metric] = ["recovery": .charge, "strain": .effort, "sleep_performance": .rest, "hrv": .hrv,
                                                "rhr": .restingHr, "resp_rate": .respRate, "spo2": .spo2, "steps": .steps]
        for (key, metric) in pages.sorted(by: { $0.key < $1.key }) {
            let from = MeasureFacts.dayKey(Self.today, minusDays: TileMeasures.windowDays(forKey: key) - 1)
            let history = await reader.tileHistory(key: key, from: from, to: Self.today,
                                                   dailyRows: await CoreRead.dailyRows(from: from, to: Self.today, reader: reader),
                                                   suppressedSleepWakeDays: [])
            let shown = history.reading(key: key, todayKey: Self.today)
            let page = await CoreRead.series(metric, from: from, to: Self.today, reader: reader)
            XCTAssertFalse(page.isEmpty, "the demo has no \(key)")
            XCTAssertEqual(history.days, page.map(\.day), "the tile and the page of \(key) hold different days")
            XCTAssertEqual(shown.day, page.last?.day, key)
            XCTAssertEqual(shown.lastValue ?? -1, page.last?.value ?? -2, accuracy: 0.001, key)
        }
    }

    // MARK: Where a tile leads

    /// Android keeps the same places in `TileTargets.kt` and is tested against this file. After a change here run the
    /// test once with NOOP_WRITE_TILE_TARGETS=1 and bring Android along.
    func testBothPhonesHaveOneTableOfWhereATileLeads() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        url.appendPathComponent("android/app/src/test/resources/tile_targets.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if ProcessInfo.processInfo.environment["NOOP_WRITE_TILE_TARGETS"] == "1" {
            try (encoder.encode(TileTargets.all) + Data("\n".utf8)).write(to: url)
        }
        let kept = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        XCTAssertEqual(Set(kept.keys).symmetricDifference(TileTargets.all.keys).sorted(), [], "tiles only one side names")
        for (tile, target) in TileTargets.all.sorted(by: { $0.key < $1.key }) {
            XCTAssertEqual(kept[tile], target, "Android's file sends \(tile) elsewhere")
        }
    }

    /// A tile of a measure opens that measure's page, or one of the few pages that say more about the same measure.
    func testAMeasuresTileLeadsToThatMeasure() {
        let pages: [String: AppPages.ID] = ["weight": .weight, "stress": .stress, "mood": .mood, "energy_kcal": .energyDay]
        for key in TileMeasures.keys + ["energy_kcal"] {
            XCTAssertEqual(TileTargets.measure(key), pages[key].map { .page($0) } ?? .measure(key), "the tile \(key)")
        }
        // Every measure a card names is one the gallery or the classic cards can show.
        let known = Set(TileMeasures.keys + ["fitness_age"])
        for (tile, target) in TileTargets.all where target.hasPrefix("measure:") {
            XCTAssertTrue(known.contains(String(target.dropFirst("measure:".count))), "\(tile) leads to an unknown measure, \(target)")
        }
    }
}
