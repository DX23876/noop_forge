@testable import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// What is said before a way is started, and what is left out.
final class WayOutlookTests: XCTestCase {
    /// 2026-08-20 18:10 UTC.
    private let now = 1_787_249_400, utc = TimeZone(identifier: "UTC")!

    func testTheNextStartAndItsDay() {
        XCTAssertEqual(WallClock.reading(now, timeZone: utc).minute, 18 * 60 + 10)
        XCTAssertEqual(WayOutlook.nextStart(now: now, timeZone: utc), 18 * 60 + 15)
        XCTAssertEqual(WayOutlook.nextStart(now: now + 60, timeZone: utc), 18 * 60 + 30)
        XCTAssertEqual(WayOutlook.nextStart(now: now + 5 * 3_600 + 45 * 60, timeZone: utc), 0, "over midnight")
        XCTAssertFalse(WayOutlook.day(18 * 60 + 10, now: now, timeZone: utc).isTomorrow)
        let next = WayOutlook.day(7 * 60, now: now, timeZone: utc)
        XCTAssertTrue(next.isTomorrow); XCTAssertEqual(next.day, "2026-08-21")
    }

    private func session(_ back: Int, minutes: Double, strain: Double?, pulse: Int? = 140, sport: String = "Running") -> [SessionMeasures.Stored] {
        let start = now - back * 86_400
        let row = WorkoutRow(startTs: start, endTs: start + Int(minutes * 60), sport: sport, source: "my-whoop", durationS: nil, energyKcal: nil, avgHr: pulse, maxHr: nil, strain: strain,
                             distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
        return [SessionMeasures.Stored(key: WorkoutKey(deviceId: "my-whoop", startTs: start, sport: sport), row: row)]
    }

    func testOnlySessionsLikeItSayWhatItAsks() throws {
        var past = (1...8).map { session($0, minutes: 60, strain: 39 + Double($0)) }
        past += [session(9, minutes: 20, strain: 5), session(10, minutes: 60, strain: 99, sport: "Cycling"), session(11, minutes: 60, strain: nil)]
        let a = try XCTUnwrap(WayOutlook.alike(past, family: .running, seconds: 3_600))
        XCTAssertEqual(a, WayOutlook.Alike(sessions: 8, low: 42, high: 45, pulse: 140))
        XCTAssertNil(WayOutlook.alike(Array(past.prefix(2)), family: .running, seconds: 3_600), "two are no pattern")
        XCTAssertNil(WayOutlook.alike(past, family: .running, seconds: 4 * 3_600))
        let silent = (1...3).map { session($0, minutes: 60, strain: 40, pulse: nil) }
        XCTAssertNil(try XCTUnwrap(WayOutlook.alike(silent, family: .running, seconds: 3_600)).pulse)
    }

    func testTheWeatherIsTodaysFromTheSamePlaceOrNone() async throws {
        let store = try await WhoopStore.inMemory()
        func read(_ lat: Double = 48.13, day: String = "2026-08-20", at: Int? = nil) async -> RaceWeather? {
            await WayOutlook.weather(lat: lat, lon: 11.58, day: day, startMinute: 18 * 60 + 30, store: store, now: at ?? now)
        }
        var none = await read(); XCTAssertNil(none)
        let wish = WeatherWish(id: WeatherWish.trainingId, lat: 48.1, lon: 11.6, day: "2026-08-20")
        let hours = [18, 19].map { OpenMeteo.Hour(day: "2026-08-20", hour: $0, conditions: RaceConditions(temperatureC: Double($0), dewPointC: 8)) }
        let saved = SavedWeather(wish: wish, kind: .forecast, answers: [OpenMeteo.Answer(hours: hours, utcOffsetSeconds: 0, timeZoneId: nil)], fetchedAt: now, triedAt: now, failed: false)
        try await store.upsertRaceRecord(.weather, RaceRecord(id: wish.id, json: String(decoding: try JSONEncoder().encode(saved), as: UTF8.self), updatedAt: now))
        let here = await read(); XCTAssertEqual(here?.hours.map(\.temperatureC), [18, 19])
        none = await read(48.6); XCTAssertNil(none, "another place")
        none = await read(day: "2026-08-21"); XCTAssertNil(none, "a day the answer does not hold")
        none = await read(at: now + 13 * 3_600); XCTAssertNil(none, "too old")
    }

    func testDrinkAndFood() throws {
        func fuel(_ hours: Double, _ family: PlannedDay.Family, safety: EnduranceSafety = EnduranceSafety()) -> WayOutlook.Fuel? {
            WayOutlook.fuel(seconds: hours * 3_600, family: family, weightKg: 70, heightCm: 178, safety: safety, heat: nil, sweatLitresPerHour: nil)
        }
        let run = try XCTUnwrap(fuel(2, .running))
        XCTAssertEqual(run.carbsPerHour, 30...60); XCTAssertEqual(run.drinkMlPerHour, 400...600); XCTAssertEqual(run.drinkMl, 1_000)
        XCTAssertNil(fuel(1, .running)?.carbsPerHour); XCTAssertNil(fuel(3, .hiking)?.carbsPerHour)
        XCTAssertNil(fuel(2, .running, safety: EnduranceSafety(knownCondition: true)))
        XCTAssertNil(fuel(2, .running, safety: EnduranceSafety(stop: true)))
    }

    func testAWayIsNamedAsThePagesNameIt() {
        XCTAssertEqual(WayRef("session:my-whoop|17|Trail Run"), .session(WorkoutKey(deviceId: "my-whoop", startTs: 17, sport: "Trail Run")))
        XCTAssertEqual(WayRef("plan:a:b"), .plan("a:b")); XCTAssertEqual(WayRef("course:x"), .course("x"))
        for bad in ["", "plan:", "session:a|b|c", "line:", "other:1", "plan"] { XCTAssertNil(WayRef(bad), bad) }
    }
}
