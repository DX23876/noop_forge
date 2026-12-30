import XCTest
import StrandAnalytics
import StrandCore
import WhoopProtocol
import WhoopStore
@testable import NoopCore

/// The energy battery, the meal plan and the body age with sliders through the operations Android calls.
@MainActor
final class CoreEverydayTests: XCTestCase {
    private func object(_ out: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testTheEnergyBatteryUsesTheAppsStressAndIsQuick() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let calendar = Calendar.current
        let wake = Int(calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 8))!.timeIntervalSince1970)
        func read(_ now: Int) async throws -> [String: Any] {
            try object(await CoreEnergyBattery.read(["now": now, "timeZone": calendar.timeZone.identifier, "maxHR": 190, "sex": "female"], reader: reader))
        }
        let none = try await read(wake)
        XCTAssertEqual(none["missing"] as? String, "night")
        XCTAssertEqual(none["title"] as? String, "Not enough data yet")
        try await store.upsertSleepSessions((0..<5).map {
            CachedSleepSession(startTs: wake - $0 * 86_400 - 8 * 3_600, endTs: wake - $0 * 86_400, efficiency: 0.95, restingHr: nil, avgHrv: nil,
                               stagesJSON: #"{"awake":24,"light":256,"deep":100,"rem":100}"#)
        }, deviceId: "my-whoop-noop")
        try await store.upsertDailyMetrics([DailyMetric(day: "2026-06-17", totalSleepMin: 456, efficiency: 0.95, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                                                        restingHr: 55, avgHrv: 60, recovery: 70, strain: nil, exerciseCount: nil)], deviceId: "my-whoop-noop")
        // A second by second day until one in the night: calm at 65, two tense hours at 95 in the afternoon.
        let end = wake + 17 * 3_600
        try await store.insert(Streams(hr: (wake..<end).map { HRSample(ts: $0, bpm: (8 * 3_600..<10 * 3_600).contains($0 - wake) ? 95 : 65) }), deviceId: "my-whoop")
        // Without the calm pulse of earlier weeks there is no stress in it, and it says so.
        let young = try await read(wake + 14 * 3_600)
        XCTAssertNotNil(young["stressText"])
        // Android draws the battery from these shares.
        let picture = try XCTUnwrap(young["picture"] as? [String: Any])
        XCTAssertGreaterThan(try XCTUnwrap(picture["morning"] as? Double), try XCTUnwrap(picture["filled"] as? Double))
        XCTAssertEqual((picture["used"] as? [[String: Any]])?.first?["cause"] as? String, "awake")
        XCTAssertEqual((young["portions"] as? [[String: Any]])?.first { $0["cause"] as? String == "stress" }?["points"] as? Double ?? 0, 0)
        for back in 1...20 {
            let day = wake - back * 86_400
            try await store.insert(Streams(hr: stride(from: day, to: day + 14 * 3_600, by: 10).map { HRSample(ts: $0, bpm: 66) }), deviceId: "my-whoop")
        }
        let start = Date(), evening = try await read(wake + 14 * 3_600), first = Date().timeIntervalSince(start)
        let portions = try XCTUnwrap(evening["portions"] as? [[String: Any]])
        let stress = try XCTUnwrap(portions.first { $0["cause"] as? String == "stress" }?["points"] as? Double)
        XCTAssertLessThan(stress, -3)
        XCTAssertNil(evening["stressText"])
        XCTAssertTrue(try XCTUnwrap(evening["stretches"] as? [[String: Any]]).contains { $0["phase"] as? String == "stress" })
        let reading = try XCTUnwrap(evening["reading"] as? [String: Any]), now = try XCTUnwrap(reading["now"] as? Double), morning = try XCTUnwrap(reading["start"] as? Double)
        XCTAssertEqual(portions.compactMap { $0["shown"] as? Int }.reduce(0, +), Int(now.rounded()) - Int(morning.rounded()))
        XCTAssertNotNil(evening["bedtimeText"])
        // After midnight the tense afternoon of the day before is still in it.
        let night = try await read(end)
        let kept = try XCTUnwrap((night["portions"] as? [[String: Any]])?.first { $0["cause"] as? String == "stress" }?["points"] as? Double)
        XCTAssertEqual(kept, stress, accuracy: 0.01)
        print("energy battery read: \(first) s")
        XCTAssertLessThan(first, 5)
    }

    func testTheMealPlanFromTheQuestionToTheFoodLog() async throws {
        let store = try await WhoopStore.inMemory()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("meal-plan-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let catalog = FoodCatalog(directory: dir), calendar = Calendar.current
        let now = Int(calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 9))!.timeIntervalSince1970)
        func run(_ op: String, _ more: [String: Any] = [:]) async throws -> [String: Any] {
            let args: [String: Any] = ["now": now, "timeZone": calendar.timeZone.identifier, "goals": [["day": "2026-06-17", "kcal": 2_100, "proteinG": 110]]]
            return try object(await CoreMealPlan.run("mealPlan." + op, args.merging(more) { $1 }, store: store, catalog: catalog))
        }
        func day(_ out: [String: Any]) throws -> [String: Any] { try XCTUnwrap((out["days"] as? [[String: Any]])?.first) }
        func items(_ out: [String: Any]) throws -> [[String: Any]] { try XCTUnwrap(try day(out)["items"] as? [[String: Any]]) }
        let empty = try await run("read")
        XCTAssertEqual(try day(empty)["state"] as? String, "empty")
        let room = try await run("card", ["day": "2026-06-17", "goalKcal": 2_100, "eatenKcal": 0])
        XCTAssertEqual(room["shown"] as? Bool, true); XCTAssertEqual((room["planned"] as? [Any])?.count, 0)
        let left = try await run("setExclusions", ["diets": ["vegetarian"], "foods": ["mushrooms", "xyzzy"]])
        XCTAssertEqual((left["unmatched"] as? [[String: Any]])?.map { $0["word"] as? String }, ["xyzzy"])
        let made = try await run("make")
        XCTAssertEqual(try day(made)["state"] as? String, "fits"); XCTAssertNotNil(made["citation"])
        XCTAssertEqual(try day(made)["replans"] as? Bool, false); XCTAssertEqual((try day(made)["pickable"] as? [String])?.count, 0); XCTAssertNil(made["sameText"])
        let meals = try items(made), first = try XCTUnwrap(meals.first?["id"] as? String), dish = try XCTUnwrap(meals.first?["dish"] as? [String: Any])
        XCTAssertEqual(meals.count, 4); XCTAssertFalse((dish["steps"] as? [String] ?? []).isEmpty)
        XCTAssertTrue((dish["ingredients"] as? [[String: Any]] ?? []).allSatisfy { $0["amount"] is String })

        let others = try await run("alternatives", ["id": first]), pick = try XCTUnwrap((others["dishes"] as? [[String: Any]])?.last)
        let swapped = try await run("swap", ["id": first, "source": pick["source"]!, "sourceId": pick["sourceId"]!])
        XCTAssertEqual((try items(swapped).first?["dish"] as? [String: Any])?["sourceId"] as? String, pick["sourceId"] as? String)
        let logged = try await run("eat", ["id": first])
        XCTAssertFalse((logged["entries"] as? [[String: Any]] ?? []).isEmpty)
        let twice = try await run("eat", ["id": first])
        XCTAssertEqual(twice["error"] as? String, "eaten"); XCTAssertNotNil(twice["text"])
        let after = try await run("read")
        XCTAssertEqual(try items(after).first?["eaten"] as? Bool, true)

        let list = try await run("shopping", ["imperial": true]), need = try XCTUnwrap((list["items"] as? [[String: Any]])?.first)
        let ticked = try await run("tick", ["id": need["id"]!, "on": true])
        XCTAssertEqual((ticked["items"] as? [[String: Any]])?.first { $0["id"] as? String == need["id"] as? String }?["ticked"] as? Bool, true)
        let bad = try await run("setExclusions", ["diets": ["paleo"], "foods": []])
        XCTAssertEqual(bad["error"] as? String, "args")
        let removed = try await run("remove", ["id": try XCTUnwrap(meals.last?["id"] as? String)])
        XCTAssertEqual(try items(removed).count, 3); XCTAssertEqual(try day(removed)["state"] as? String, "short")
        XCTAssertEqual(try day(removed)["replans"] as? Bool, true)
    }

    func testTheAgeSlidersStartAtThePagesNumber() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Date(), day = StoreReader.localDayKey(now.addingTimeInterval(-2 * 86_400))
        func run(_ op: String, _ more: [String: Any] = [:]) async throws -> [String: Any] {
            let args: [String: Any] = ["now": Int(now.timeIntervalSince1970), "age": 44.4, "sex": "male", "weightKg": 82, "heightCm": 176]
            return try object(await CoreAgeSliders.run("ageSliders." + op, args.merging(more) { $1 }, reader: reader))
        }
        let none = try await run("read")
        XCTAssertEqual(none["error"] as? String, "noAge")
        _ = try await store.upsertMetricSeries([MetricPoint(day: day, key: DailyAnalysis.healthspanAgeKey, value: 45)]
            + [(HealthspanEngine.Component.sleepDuration, 6.2), (.sleepConsistency, 61), (.dailySteps, 5_400), (.restingHR, 62), (.leanMass, 74)].map {
                MetricPoint(day: day, key: DailyAnalysis.healthspanInputKey($0.0), value: $0.1)
            }, deviceId: "my-whoop-noop")
        let latest = await CoreAgeLess.latest(reader: reader, age: 44.4, sex: "male", now: now)
        let page = try XCTUnwrap(latest.weeks.last?.age)
        let read = try await run("read"), still = try await run("outcome")
        XCTAssertEqual(read["today"] as? Double, page); XCTAssertEqual(still["age"] as? Double, page)
        XCTAssertEqual((read["sliders"] as? [[String: Any]])?.count, 5)
        for s in try XCTUnwrap(read["sliders"] as? [[String: Any]]) {
            let stops = try XCTUnwrap(s["stops"] as? [[String: Any]])
            XCTAssertEqual(stops[try XCTUnwrap(s["now"] as? Int)]["value"] as? Double, s["value"] as? Double)
        }
        let nobody = try await run("read", ["sex": "nonbinary"])
        XCTAssertEqual(nobody["error"] as? String, "noAge", "the AgeLess page shows no age without a sex, so the sliders have none")
        let moved = try await run("outcome", ["values": ["dailySteps": 8_000, "leanMass": 78]])
        XCTAssertLessThan(try XCTUnwrap(moved["age"] as? Double), page)
        XCTAssertTrue((moved["text"] as? String ?? "").contains("would be"))
        let changes = try XCTUnwrap(moved["changes"] as? [[String: Any]])
        XCTAssertEqual((changes.first?["lever"] as? [String: Any])?["goalTemplate"] as? String, GoalTemplateID.stepsAverage.rawValue)
        XCTAssertEqual(try XCTUnwrap(changes.last?["weightKg"] as? Double), 82 * 74 / 78, accuracy: 1e-6)
        let way = try await run("way", ["wished": page - 1, "imperial": true]), steps = try XCTUnwrap(way["steps"] as? [[String: Any]])
        XCTAssertEqual(way["state"] as? String, "way"); XCTAssertEqual(try XCTUnwrap(way["age"] as? Double), page - 1, accuracy: 0.001)
        XCTAssertFalse(steps.isEmpty)
        for s in steps where s["studied"] as? Bool == true { XCTAssertNotNil(s["url"]) }
        let fat = try await run("way", ["wished": page - 0.2, "using": ["leanMass"], "imperial": true])
        XCTAssertTrue(((fat["steps"] as? [[String: Any]])?.first?["text"] as? String ?? "").contains(" lb "))
        for body in [["heightCm": 0], ["weightKg": 52]] {
            let light = try await run("way", ["wished": page - 0.2, "using": ["leanMass"]].merging(body) { $1 })
            XCTAssertEqual(light["state"] as? String, "nothingToGain")
            let slid = try await run("outcome", ["values": ["leanMass": 78]].merging(body) { $1 }), change = (slid["changes"] as? [[String: Any]])?.first
            XCTAssertNotNil(change); XCTAssertNil(change?["lever"]); XCTAssertNil(change?["weightKg"])
        }
        let unknown = try await run("nothing")
        XCTAssertEqual(unknown["error"] as? String, "unknownOp")
    }
}
