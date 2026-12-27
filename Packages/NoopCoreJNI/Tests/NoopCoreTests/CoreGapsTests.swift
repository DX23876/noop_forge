import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore
@testable import StrandCore

/// Part C of round B through the operations Android calls: one card after a workout, one line during it, "No, thanks", past weather,
/// medicines of the journal.
@MainActor
final class CoreGapsTests: XCTestCase {
    private var store: WhoopStore!
    private var reader: StoreReader { StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []) }
    private let now = 1_797_768_000
    override func setUp() async throws { store = try await WhoopStore.inMemory() }
    private func object(_ text: String) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text) }
    private func args(_ a: [String: Any]) -> [String: Any] { ["now": now, "timeZone": "UTC"].merging(a) { $1 } }

    func testOneCardAfterAWorkout() async throws {
        // Four runs over five kilometres, today's the fastest, and by distance no longer than the others.
        for (back, seconds) in [(20, 1_800), (12, 1_760), (6, 1_740), (0, 1_600)] {
            let start = now - back * 86_400 - 7_200
            try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: "Running", source: "manual", durationS: Double(seconds), energyKcal: nil, avgHr: 150, maxHr: nil,
                                                       strain: nil, distanceM: 5_100, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
            try await RouteDigests.put((0...510).map { TimedFix(lat: 48.13 + Double($0) * 10 / 111_195, lon: 11.57, ts: Double(start) + Double($0 * seconds) / 510) },
                                       for: WorkoutKey(deviceId: "my-whoop", startTs: start, sport: "Running"), store: store, now: now)
        }
        let id: [String: Any] = ["deviceId": "my-whoop", "startTs": now - 7_200, "sport": "Running", "source": "manual"]
        let a = try object(await CoreAfterWorkout.read(args(id), store: store, reader: reader))
        XCTAssertEqual(a["card"] as? String, "bestTime", "\(a)")
        XCTAssertEqual((a["bests"] as? [[String: Any]])?.first?["distanceM"] as? Double, 5_000)
        XCTAssertEqual(a["voiceId"] as? String, "workoutMoment.\(now - 7_200)")
        let old = try object(await CoreAfterWorkout.read(args(id.merging(["startTs": now - 12 * 86_400 - 7_200]) { $1 }), store: store, reader: reader))
        XCTAssertNotEqual(old["card"] as? String, "bestTime", "\(old)")
        let bad = try object(await CoreAfterWorkout.read(args([:]), store: store, reader: reader))
        XCTAssertEqual(bad["error"] as? String, "args")
    }

    func testOneLineDuringAWorkout() throws {
        let first = try object(CoreLiveLine.pick(["at": 100, "beat": true, "lapSince": 2]))
        let shown = try XCTUnwrap(first["shown"] as? [String: Any])
        XCTAssertEqual(shown["kind"] as? String, "lap")
        let next = try object(CoreLiveLine.pick(["at": 101, "beat": true, "lapSince": 3, "offRouteFor": 0, "before": shown]))
        XCTAssertEqual((next["shown"] as? [String: Any])?["kind"] as? String, "offRoute")
        let none = try object(CoreLiveLine.pick(["at": 102, "before": shown]))
        XCTAssertNil(none["shown"] as? [String: Any])
    }

    func testNoThanksIsKept() async throws {
        func call(_ op: String, _ a: [String: Any]) async throws -> [String: Any] { try object(await CoreOffers.run(op, args(a), store: store)) }
        _ = try await call("offers.answer", ["offer": "runWalk", "answer": "no"])
        let a = try await call("offers.read", ["offer": "runWalk"]); XCTAssertEqual(a["answer"] as? String, "no")
        _ = try await call("offers.answer", ["offer": "runWalk", "answer": "open"])
        let b = try await call("offers.read", ["offer": "runWalk"]); XCTAssertNil(b["answer"] as? String)
        let bad = try await call("offers.answer", ["offer": "runWalk", "answer": "perhaps"]); XCTAssertEqual(bad["error"] as? String, "args")
    }

    func testPastWeatherIsAskedOnceForBothPages() async throws {
        let start = now - 3 * 86_400
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 4_500, sport: "Running", source: "manual", durationS: 4_500, energyKcal: nil, avgHr: 150, maxHr: nil,
                                                   strain: nil, distanceM: 13_500, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        try await RouteDigests.put((0...450).map { TimedFix(lat: 48.13 + Double($0) * 30 / 111_195, lon: 11.57, ts: Double(start + $0 * 10)) },
                                   for: WorkoutKey(deviceId: "my-whoop", startTs: start, sport: "Running"), store: store, now: now)
        func heat() async throws -> (ask: Bool?, needs: Int?) {
            let p = try object(await CoreHeat.run("heat.read", args([:]), store: store))
            return (p["askWeather"] as? Bool, ((p["page"] as? [String: Any])?["needs"] as? [Any])?.count)
        }
        var h = try await heat(); XCTAssertEqual(h.ask, true); XCTAssertEqual(h.needs, 0)
        _ = await CorePastWeather.run("weather.past.set", args(["on": true]), store: store)
        h = try await heat(); XCTAssertEqual(h.ask, false); XCTAssertGreaterThan(h.needs ?? 0, 0)
        _ = await CorePastWeather.run("weather.past.set", args(["on": false]), store: store)
        h = try await heat(); XCTAssertEqual(h.ask, false); XCTAssertEqual(h.needs, 0)
        let read = try object(await CorePastWeather.run("weather.past.read", args([:]), store: store))
        XCTAssertEqual(read["consent"] as? Bool, false)
    }

    func testAMedicineOfTheJournalMovesIntoTheList() async throws {
        let entries = await JournalBook.entries(reader: reader, today: "2026-12-20", languageTag: "en")
        let id = try XCTUnwrap(entries.first { $0.category == "medication" }?.id)
        try await store.upsertJournalEvents((1...5).map { i in
            let day = WallClock.shift("2026-12-20", by: -i), ts = WallClock.moment(day: day, minute: 480, timeZone: TimeZone(identifier: "UTC")!)!
            return JournalEvent(id: "e\(i)", behaviourId: id, day: day, ts: ts, amount: 400, unit: "mg", createdTs: ts, updatedTs: ts)
        })
        func call(_ op: String, _ a: [String: Any] = [:]) async throws -> [String: Any] { try object(await CoreMedications.run(op, args(a), store: store, reader: reader)) }
        let j = try await call("medications.journal")
        XCTAssertEqual(j["offer"] as? Bool, true, "\(j)")
        let found = try XCTUnwrap(((j["items"] as? [[String: Any]])?.first)?["found"] as? [String: Any])
        XCTAssertEqual(found["minute"] as? Int, 480)
        let saved = try await call("medications.takeOver", ["behaviourId": id, "amount": 400, "unit": "mg", "name": "Mine", "times": [480], "startDay": "2026-12-20"])
        let medication = try XCTUnwrap((saved["medication"] as? [String: Any])?["id"] as? String, "\(saved)")
        let state = try await call("medications.state")
        XCTAssertEqual(state["inJournal"] as? [String], [id])
        // Added at noon, the 08:00 dose of today is not asked for; tomorrow's is.
        let tomorrow = ["now": now + 86_400] as [String: Any], dose: [String: Any] = ["medicationId": medication, "day": "2026-12-21", "minute": 480]
        _ = try await call("medications.answer", tomorrow.merging(["doses": [dose], "answer": "taken"]) { $1 })
        var marks = try await store.journalEvents(from: "2026-12-21", to: "2026-12-21")
        XCTAssertEqual(marks.map(\.behaviourId), [id]); XCTAssertEqual(marks.first?.amount, 400)
        _ = try await call("medications.answer", tomorrow.merging(["doses": [dose], "answer": "open"]) { $1 })
        marks = try await store.journalEvents(from: "2026-12-21", to: "2026-12-21")
        XCTAssertTrue(marks.isEmpty)
    }
}
