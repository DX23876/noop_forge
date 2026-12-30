import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// Medals and suggestions through the operations Android calls.
@MainActor
final class CoreMedalsTests: XCTestCase {
    private func dict(_ run: () async -> String) async throws -> [String: Any] {
        let out = await run()
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    /// The screen rounds down, so a step a hair under its round number would read "149 mi".
    func testEveryStepInPoundsAndMilesReadsAsARoundNumber() {
        let units = MedalSeries.Units(pounds: true, miles: true)
        for series in MedalSeries.allCases {
            for mark in series.marks {
                let reach = series.reach(mark, units), shown: Double
                switch series.unit {
                case .kilograms: shown = reach * UnitFormatter.poundsPerKilogram
                case .kilometres: shown = UnitFormatter.kmToMiles(reach)
                case .metres: shown = reach * UnitFormatter.feetPerMeter
                default: continue
                }
                XCTAssertEqual(shown, shown.rounded(), accuracy: 1e-7, "\(series) \(mark)")
            }
        }
    }

    func testAReachedGoalAndARecordAreMedalsAndSeenOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let now = Int(Date().timeIntervalSince1970), week = 7 * 86_400
        let rows = [4, 3, 2, 1, 0].map { back in
            WorkoutRow(startTs: now - back * week - 7200, endTs: now - back * week - 5400, sport: "Running", source: "manual",
                       durationS: 1800, energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: back == 0 ? 9000 : 6000,
                       zonesJSON: nil, notes: nil, steps: nil)
        }
        try await store.upsertWorkouts(rows, deviceId: "my-whoop")
        let goal = CoachGoal(kind: .custom, title: "First race")
        try await CoreGoalState.change(store: store) { context in
            guard !context.goals.goals.contains(where: { $0.id == goal.id }) else { return }
            context.goals.commit(goal)
            context.goals.markAchieved(goal.id)
        }

        let args: [String: Any] = ["now": now, "timeZone": "UTC"]
        let read = try await dict { await CoreMedals.run("medals.series", args, store: store, reader: reader) }
        let all = try XCTUnwrap(read["areas"] as? [[String: Any]]).flatMap { $0["series"] as? [[String: Any]] ?? [] }
        func moments(_ id: String) throws -> [[String: Any]] {
            try XCTUnwrap(XCTUnwrap(all.first { $0["id"] as? String == id })["moments"] as? [[String: Any]])
        }
        // What used to be a medal of its own stands behind the growing one that counts it.
        let farthest = try XCTUnwrap(moments("farthest").first)
        XCTAssertEqual(farthest["title"] as? String, "Running")
        XCTAssertEqual((farthest["value"] as? String)?.replacingOccurrences(of: ",", with: "."), "9.0 km", "the decimal sign follows the machine's region")
        XCTAssertEqual(try moments("goals").map { $0["title"] as? String }, ["First race"])
        XCTAssertEqual(try moments("runs").count, 0)
        XCTAssertTrue(all.allSatisfy { ($0["name"] as? String)?.isEmpty == false }, "every medal has a name")
        let ids = try XCTUnwrap(read["seenIds"] as? [String])
        XCTAssertTrue(Set(ids).isSuperset(of: ["goal.\(goal.id.uuidString)", "record.distance.running", "series.farthest.1", "series.goals.1"]))

        let news = try await dict { await CoreAfterWorkout.read((["deviceId": "my-whoop", "startTs": rows[4].startTs, "sport": "Running", "source": "manual"] as [String: Any])
            .merging(args) { $1 }, store: store, reader: reader) }
        XCTAssertNotNil((news["news"] as? [String: Any])?["title"] as? String, "\(news)")
        XCTAssertNotNil((news["news"] as? [String: Any])?["medal"] as? [String: Any], "the line shows the medal itself")

        let bare = try await dict { await CoreAfterWorkout.read((["startTs": rows[4].startTs] as [String: Any]).merging(args) { $1 }, store: store, reader: reader) }
        XCTAssertEqual((bare["news"] as? [String: Any])?["title"] as? String, (news["news"] as? [String: Any])?["title"] as? String,
                       "a page that knows only the start finds the same workout")

        let seen = await CoreMedals.run("medals.seen", ["ids": ids], store: store, reader: reader)
        XCTAssertEqual(seen, #"{"ok":true}"#)
        let again = try await dict { await CoreMedals.run("medals.series", args, store: store, reader: reader) }
        XCTAssertEqual(again["seenIds"] as? [String], [])

        let board = try await dict { await CoreMedals.run("quests.read", args, store: store, reader: reader) }
        XCTAssertNotNil(board["weekStart"])
        XCTAssertNotNil(board["quests"])
        let wrong = await CoreMedals.run("quests.choose", ["kind": "x", "choice": "accepted"], store: store, reader: reader)
        XCTAssertEqual(wrong, #"{"error":"args"}"#)
    }

    func testAMillionIsWrittenShortOnTheMedalAndInFullBesideIt() {
        XCTAssertLessThanOrEqual(MedalCollection.onTheMedal(2_500_000, .count).figure.count, 8)
        XCTAssertLessThan(MedalCollection.onTheMedal(1_000_000, .count).figure.count, MedalCollection.amount(1_000_000, .count).figure.count)
        XCTAssertEqual(MedalCollection.onTheMedal(500_000, .count).figure, MedalCollection.amount(500_000, .count).figure)
    }

    func testTheGrowingMedalsCarryTheirNumbersAndTheNextStep() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let now = Int(Date().timeIntervalSince1970)
        try await store.upsertWorkouts([1, 2].map { back in
            WorkoutRow(startTs: now - back * 86_400, endTs: now - back * 86_400 + 3_600, sport: "Running", source: "manual", durationS: 3_600,
                       energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: 7_000, zonesJSON: nil, notes: nil, steps: nil)
        }, deviceId: "my-whoop")
        let args: [String: Any] = ["now": now, "timeZone": "UTC"]
        let read = try await dict { await CoreMedals.run("medals.series", args, store: store, reader: reader) }
        let areas = try XCTUnwrap(read["areas"] as? [[String: Any]])
        XCTAssertEqual(areas.map { $0["id"] as? String }, MedalSeries.Area.allCases.map(\.rawValue))
        let endurance = try XCTUnwrap(areas[1]["series"] as? [[String: Any]])
        let far = try XCTUnwrap(endurance.first { $0["id"] as? String == "runDistance" })
        XCTAssertEqual((far["steps"] as? [[String: Any]])?.map { $0["figure"] as? String }, ["10"])
        XCTAssertEqual((far["ahead"] as? [String: Any])?["figure"] as? String, "50")
        XCTAssertEqual(far["share"] as? Double ?? 0, 0.1, accuracy: 1e-9)
        let stored = try await store.medals().map(\.id)
        XCTAssertTrue(stored.contains("series.runDistance.10"))
    }

    func testLiftedWeightIsWrittenInTonnesFromTheFirstOne() {
        XCTAssertEqual(MedalCollection.amount(999, .kilograms).unit, "kg")
        XCTAssertEqual(MedalCollection.amount(1_000_000, .kilograms).unit, "t")
        XCTAssertEqual(MedalCollection.amount(1_000, .kilograms).figure, "1")
    }
}
