import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore
@testable import StrandCore

/// The picture of a workout, the picture of a notification and the figure, through the operations Android calls.
@MainActor
final class CoreSharingTests: XCTestCase {
    private var store: WhoopStore!
    private var reader: StoreReader { StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []) }
    private let now = 1_797_768_000
    override func setUp() async throws { store = try await WhoopStore.inMemory() }

    private func object(_ text: String) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text) }
    private var base: [String: Any] { ["now": now, "timeZone": "UTC"] }

    private func share(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
        try object(await CoreShare.run(op, base.merging(args) { $1 }, store: store))
    }

    /// Ten runs from the same door, a day apart, five kilometres straight north.
    private func runs() async throws -> WorkoutKey {
        var last: WorkoutKey?
        for back in 1...10 {
            let start = now - back * 86_400
            try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 1_800, sport: "Running", source: "manual", durationS: 1_800, energyKcal: nil, avgHr: 150, maxHr: nil,
                                                       strain: nil, distanceM: 5_000, zonesJSON: nil, notes: "my secret note", steps: nil)], deviceId: "my-whoop")
            let key = WorkoutKey(deviceId: "my-whoop", startTs: start, sport: "Running")
            try await RouteDigests.put((0...500).map { TimedFix(lat: 48.13 + Double($0) * 10 / 111_195, lon: 11.57, ts: Double(start) + Double($0) * 3.6) }, for: key, store: store, now: now)
            if last == nil { last = key }
        }
        return last!
    }

    func testThePictureOfAWorkoutKeepsTheDoorToItself() async throws {
        let key = try await runs(), id: [String: Any] = ["deviceId": key.deviceId, "startTs": key.startTs, "sport": key.sport]
        let ask = try await share("share.workout.place", id)
        XCTAssertEqual(ask["ask"] as? Bool, true, "\(ask)"); XCTAssertEqual(ask["sessions"] as? Int, 10)
        let p = try await share("share.workout.picture", id)
        XCTAssertEqual(p["isCut"] as? Bool, true)
        let meters = try XCTUnwrap(p["distanceM"] as? Double)
        XCTAssertLessThan(meters, 4_900); XCTAssertGreaterThan(meters, 4_000)
        XCTAssertNil(p["pulse"], "a health value waits for a yes"); XCTAssertNotNil(p["noteText"])
        XCTAssertFalse("\(p)".contains("secret"))
        let line = try XCTUnwrap((p["polylines"] as? [String])?.first)
        XCTAssertGreaterThan(try XCTUnwrap(RouteMatch.decode(line)?.map(\.lat).min()), 48.13 + 50 / 111_195)
        let again = try await share("share.workout.picture", id)
        XCTAssertEqual(p["polylines"] as? [String], again["polylines"] as? [String], "two pictures say no more than one")
        let whole = try await share("share.workout.picture", id.merging(["distance": "whole", "fields": ["distance", "pulse"]]) { $1 })
        XCTAssertEqual(whole["distanceM"] as? Double, 5_000); XCTAssertEqual(whole["pulse"] as? Double, 150); XCTAssertNil(whole["day"])
        let bad = try await share("share.workout.picture", id.merging(["distance": "x"]) { $1 })
        XCTAssertEqual(bad["error"] as? String, "args")

        _ = try await share("share.workout.notPrivate", ["lat": ask["lat"] as Any, "lon": ask["lon"] as Any])
        let quiet = try await share("share.workout.place", id)
        XCTAssertEqual(quiet["ask"] as? Bool, true, "the other end is a place of its own")
        XCTAssertNotEqual(quiet["lat"] as? Double, ask["lat"] as? Double)
    }

    func testAPictureWithNothingInIt() async throws {
        func call(_ op: String, _ args: [String: Any] = [:]) async throws -> [String: Any] { try object(await CoreNotificationPicture.run(op, base.merging(args) { $1 }, store: store, reader: reader)) }
        let locked = try await call("picture.night", ["voice": "morning-report"])
        XCTAssertEqual(locked["nothing"] as? String, "privacyLock"); XCTAssertNotNil(locked["text"], "a phone that does not say so gets the careful answer")
        let none = try await call("picture.night", ["voice": "morning-report", "privacyLock": false])
        XCTAssertNotNil(none["nothing"]); XCTAssertNil(none["night"])
        let week = try await call("picture.week", ["privacyLock": false])
        XCTAssertNotNil(week["nothing"])
        let bad = try await call("picture.night", ["voice": "nobody"])
        XCTAssertEqual(bad["error"] as? String, "args")
    }

    func testTheFigureWaitsForAYes() async throws {
        func call(_ op: String, _ args: [String: Any] = [:]) async throws -> [String: Any] { try object(await CoreFigure.run(op, base.merging(args) { $1 }, store: store, reader: reader)) }
        let early = try await call("figure.read")
        XCTAssertNil(early["pose"]); XCTAssertNil(early["askTitle"], "nobody is asked in the first days")
        let today = WallClock.reading(CoreClock(base).now, timeZone: CoreClock(base).timeZone).day
        _ = try await store.upsertDailyMetrics((0..<7).map { DailyMetric(day: StudioDay.add(today, -$0), totalSleepMin: 440, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: nil, avgHrv: nil, recovery: nil, strain: nil, exerciseCount: nil) }, deviceId: "my-whoop-noop")
        let ask = try await call("figure.read")
        XCTAssertNil(ask["pose"]); XCTAssertNotNil(ask["askTitle"])
        _ = try await call("figure.choose", ["person": "none"])
        let no = try await call("figure.read")
        XCTAssertEqual(no["answer"] as? String, "no"); XCTAssertNil(no["askTitle"], "asked once"); XCTAssertNil(no["pose"]); XCTAssertNil(no["spots"], "nobody anywhere")
        _ = try await call("figure.choose", ["person": "marv"])
        let yes = try await call("figure.read", ["poseOnly": true])
        XCTAssertNotNil(yes["pose"], "\(yes)"); XCTAssertNil(yes["text"]); XCTAssertEqual(yes["person"] as? String, "marv")
        XCTAssertTrue((yes["still"] as? String)?.hasPrefix("figure_marv") == true); XCTAssertNotNil(yes["enter"])
        let stills = yes["stills"] as? [String]; XCTAssertEqual(stills?.first, yes["still"] as? String); XCTAssertEqual(stills?.count, stills.map { Set($0).count })
        XCTAssertNotNil((yes["remarks"] as? [String: String])?["workoutMoment"], "\(yes)")
        XCTAssertTrue((yes["standing"] as? String)?.hasPrefix("figure_marv") == true)
        let spots = yes["spots"] as? [String: [[String: Any]]]
        XCTAssertEqual(Set((spots ?? [:]).keys), ["today", "pageEnd", "medal", "workout", "battery", "empty"])
        let step = (spots?["medal"]?.first?["steps"] as? [[String: Any]])?.first
        XCTAssertNotNil(step?["picture"] as? String); XCTAssertNotNil(step?["ms"] as? NSNumber); XCTAssertNotNil(step?["lift"]); XCTAssertNotNil(step?["lean"])
        XCTAssertNotNil(spots?["medal"]?.first?["end"] as? String); XCTAssertNotNil(spots?["medal"]?.first?["gesture"] as? String)
        _ = try await call("figure.choose", ["person": "svea"])
        for (gesture, painted) in [("relax", true), ("cheer", false)] {
            let scene = (try await call("figure.read", ["poseOnly": true, "play": gesture])["spots"] as? [String: [[String: Any]]])?["today"]?.first
            XCTAssertEqual(scene?["painted"] as? Bool, painted, "the phone is told what has no clip")
        }
        _ = try await call("figure.choose", ["person": "marv"])
        let choice = try await call("figure.choice")
        XCTAssertEqual(choice["last"] as? String, "marv"); XCTAssertEqual(choice["answered"] as? Bool, true)
        let first = try await call("figure.next", ["gestures": ["cheer", "proud"], "last": "cheer"])
        XCTAssertEqual(first["at"] as? Int, 1, "never the same twice")
        let tapped = try await call("figure.next", ["gestures": ["cheer", "proud"], "last": "proud", "tapped": true])
        XCTAssertEqual(tapped["at"] as? Int, 0)
        XCTAssertEqual(choice["chosen"] as? String, "marv"); XCTAssertEqual((choice["people"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["Svea", "Grist", "Marv"])
        let nobody = try await call("figure.choose", ["person": "tain"])
        XCTAssertEqual(nobody["error"] as? String, "args")
        let bad = try await call("figure.answer", ["answer": "maybe"])
        XCTAssertEqual(bad["error"] as? String, "args")
    }
}
