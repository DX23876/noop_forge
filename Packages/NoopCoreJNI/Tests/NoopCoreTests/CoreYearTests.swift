import StrandCore
import WhoopStore
import XCTest
@testable import NoopCore

/// The year in sport through the operation Android calls.
@MainActor
final class CoreYearTests: XCTestCase {
    private func dict(_ out: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testAYearItsSharedVersionAndAnEmptyOne() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        // 3 March 2025, 08:00 UTC, and every third day after it.
        let start = 1_740_988_800, now = start + 60 * 86_400
        try await store.upsertWorkouts((0..<15).map { i in
            WorkoutRow(startTs: start + i * 3 * 86_400, endTs: start + i * 3 * 86_400 + 1_800, sport: "Running", source: "manual", durationS: 1_800, energyKcal: nil,
                       avgHr: nil, maxHr: nil, strain: nil, distanceM: 5_000, zonesJSON: nil, notes: nil, steps: nil)
        }, deviceId: "my-whoop")
        func read(_ more: [String: Any]) async throws -> [String: Any] {
            try dict(await CoreYear.run("year.read", ["now": now, "timeZone": "UTC"].merging(more) { $1 }, store: store, reader: reader))
        }
        func chapter(_ page: [String: Any], _ kind: String) -> [String: Any]? {
            (page["chapters"] as? [[String: Any]])?.first { ($0["chapter"] as? [String: Any])?["kind"] as? String == kind }
        }

        let own = try await read([:])
        XCTAssertEqual((own["page"] as? [String: Any])?["year"] as? Int, 2025, "the running year without one")
        XCTAssertNil(own["emptyText"])
        let distance = try XCTUnwrap(chapter(own, "distance"))
        XCTAssertEqual((distance["chapter"] as? [String: Any])?["value"] as? Double, 75)
        XCTAssertNotNil(distance["title"] as? String)
        XCTAssertNotNil(distance["line"] as? String)
        XCTAssertEqual(chapter(own, "sport")?["nameText"] as? String, "Running")
        XCTAssertNotNil((chapter(own, "partOfDay")?["chapter"] as? [String: Any])?["hours"])

        // The cards both phones draw: the cover first, then every chapter with a figure, a picture and shares between 0 and 1.
        func cards(_ page: [String: Any]) throws -> [[String: Any]] { try XCTUnwrap((page["deck"] as? [String: Any])?["cards"] as? [[String: Any]]) }
        let deck = try cards(own)
        XCTAssertEqual(deck.first?["id"] as? String, "cover")
        XCTAssertEqual(deck.dropFirst().map { $0["id"] as? String }, (own["chapters"] as? [[String: Any]])?.map { ($0["chapter"] as? [String: Any])?["kind"] as? String })
        for card in deck {
            XCTAssertTrue((card["photo"] as? String)?.hasPrefix("msg_") == true)
            XCTAssertTrue(card["value"] != nil || (card["figures"] as? [Any])?.isEmpty == false, "\(card["id"] ?? "")")
            for bar in ((card["chart"] as? [String: Any])?["bars"] as? [[String: Any]]) ?? [] {
                if let share = bar["share"] as? Double { XCTAssertTrue((0...1).contains(share)) }
            }
        }
        let time = try XCTUnwrap(deck.first { $0["id"] as? String == "time" })
        let months = try XCTUnwrap((time["chart"] as? [String: Any])?["bars"] as? [[String: Any]])
        XCTAssertEqual(months.count, 12)
        XCTAssertNil(months[0]["share"], "before the first training nothing is known")
        XCTAssertNil(months[11]["share"], "still to come")
        let grid = try XCTUnwrap(deck.first { $0["id"] as? String == "days" }?["grid"] as? [[String: Any]])
        XCTAssertEqual(grid.compactMap { ($0["cells"] as? String)?.count }, [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        XCTAssertEqual(grid.compactMap { $0["cells"] as? String }.joined().filter { $0 == "1" }.count, 15)

        let miles = try await read(["distanceUnit": "imperial"])
        XCTAssertEqual(try cards(miles).first { $0["id"] as? String == "distance" }.flatMap { ($0["value"] as? String)?.replacingOccurrences(of: ",", with: ".") }, "46.6 mi", "the decimal sign follows the machine's region")
        _ = try await read(["distanceUnit": "metric"])

        let shared = try await read(["forSharing": true])
        XCTAssertNil(try cards(shared).first { $0["id"] as? String == "partOfDay" })
        XCTAssertEqual((shared["page"] as? [String: Any])?["isForSharing"] as? Bool, true)
        XCTAssertNil(chapter(shared, "partOfDay"), "the note says the hours are left out")

        let empty = try await read(["year": 2021])
        XCTAssertEqual((empty["chapters"] as? [Any])?.count, 0)
        XCTAssertNotNil(empty["emptyText"] as? String)
        XCTAssertEqual((empty["deck"] as? [String: Any])?["have"] as? Int, 0)
        XCTAssertEqual((empty["deck"] as? [String: Any])?["need"] as? Int, 10)

        let entry = try dict(await CoreYear.run("year.entry", ["now": now, "timeZone": "UTC"], store: store, reader: reader))
        XCTAssertEqual((entry["door"] as? [String: Any])?["year"] as? Int, 2025)
        XCTAssertEqual((entry["door"] as? [String: Any])?["isPicture"] as? Bool, false, "May is a row")
        let early = try dict(await CoreYear.run("year.entry", ["now": start + 86_400, "timeZone": "UTC"], store: store, reader: reader))
        XCTAssertNil(early["door"], "no way in before there is a page")

        let args = await CoreYear.run("year.read", ["year": 0], store: store, reader: reader)
        XCTAssertEqual(args, #"{"error":"args"}"#)
        let unknown = await CoreYear.run("year.write", [:], store: store, reader: reader)
        XCTAssertEqual(unknown, #"{"error":"unknownOp"}"#)
    }
}
