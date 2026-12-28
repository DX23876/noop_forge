import StrandAnalytics
import StrandCore
import XCTest
@testable import NoopCore

/// What Android's day page gets (`day.page`): the same rows and entries the iPhone draws, with the pulse around each.
final class CoreDayPageTests: XCTestCase {
    private let from = 1_700_000_000

    func testInputReadsWhatTheHostHandsIn() {
        let input = CoreDayPage.input([
            "nights": [["start": from, "end": from + 28_800, "asleep": 440.0]],
            "workouts": [["start": from + 40_000, "end": from + 43_600, "sport": "Running", "name": "Evening run", "detail": "60 min", "effort": "54"]],
            "drinks": [["id": "a", "at": from + 30_000, "ml": 250], ["id": "broken"]],
            "caffeine": [["id": "c", "at": from + 31_000, "mg": 80]],
            "bedtime": from + 86_000])
        XCTAssertEqual(input.nights, [.init(start: from, end: from + 28_800, minutes: 440)])
        XCTAssertEqual(input.workouts.first?.id, "\(from + 40_000)|Running")
        XCTAssertEqual(input.workouts.first?.name, "Evening run")
        XCTAssertEqual(input.drinks, [.init(id: "a", at: from + 30_000, ml: 250)])
        XCTAssertEqual(input.caffeine.first?.mg, 80)
        XCTAssertEqual(input.bedtime, from + 86_000)
    }

    func testThePageCarriesTheLineTheRowsAndThePulseAroundAnEntry() {
        var input = DayPage.Input()
        input.workouts = [.init(id: "w", start: from + 7_200, end: from + 9_000, sport: "Running", name: "Running", detail: nil, effort: "40")]
        input.bedtime = from + 86_400 + 1_800
        let to = from + 86_400, now = from + 14_400
        let samples = stride(from: from, to: now, by: DayTrail.step).map { (ts: $0, bpm: $0 >= from + 7_200 && $0 < from + 9_000 ? 150.0 : 60.0) }
        let entries = DayPage.entries(input, from: from, to: to, now: now, units: .metric)
        let page = CoreDayPage.page(entries, asleep: [], samples: samples, from: from, to: to, now: now,
                                    anchors: CoreDayPage.anchors(["zoneLowerBpm": [95, 114, 133, 152, 171], "restingHR": 52]))
        XCTAssertEqual(page.around["workout-w"]?.before, 60)
        XCTAssertEqual(page.around["workout-w"]?.during, 150)
        XCTAssertEqual(page.around["workout-w"]?.after, 60)
        XCTAssertNil(page.around["bedtime"], "nothing is said about what has not happened")
        XCTAssertTrue(page.rows.contains { $0.kind == "item" && $0.entry == "workout-w" })
        XCTAssertEqual(page.rows.filter { $0.kind == "now" }.count, 1)
        XCTAssertEqual(page.levels.count, page.states.count)
        XCTAssertEqual(page.states.last, "ahead")
        XCTAssertGreaterThan(page.levels[(7_500) / DayTrail.step] ?? 0, page.levels[0] ?? 9)
        XCTAssertNil(page.levels.last ?? 1, "the coming hours have no pulse")
    }

    func testTheEntryTravelsWithTheKeysAndroidReads() throws {
        let entry = DayPage.Entry(id: "meal-1", kind: .meal, start: 5, title: "Lunch", value: "500 kcal", refs: ["x"])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(entry)) as? [String: Any])
        XCTAssertEqual(json["kind"] as? String, "meal")
        XCTAssertEqual(json["refs"] as? [String], ["x"])
        XCTAssertEqual(json["ahead"] as? Bool, false)
        XCTAssertNil(json["end"])
    }
}
