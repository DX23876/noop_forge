import XCTest
@testable import StrandTraining

/// The heat load against the output of other people's programs. The numbers were printed on 2026-12-26 by
/// pythermalcomfort 4.9.1 (wet bulb and radiant temperature) and by an implementation of Liljegren 2008.
final class HeatLoadTests: XCTestCase {
    func testTheWetBulbIsTheOriginals() {
        for (t, h, wet) in [(11.3, 27.0, 3.9342), (10.9, 97, 10.5311), (34.4, 65, 28.8346), (14.6, 86, 13.0068), (16.9, 42, 10.0507), (0.3, 40, -3.7015),
                            (18.9, 95, 18.2935), (7.9, 28, 1.5152), (4.2, 42, -0.4051), (35.7, 24, 21.0121), (16.1, 8, 4.3091), (24.5, 29, 14.0254),
                            (25.2, 41, 16.7157), (40.6, 66, 34.7059), (2.5, 81, 0.8061), (9.2, 40, 3.5369)] {
            XCTAssertEqual(HeatLoad.wetBulb(t, humidity: h), wet, accuracy: 0.0001)
        }
    }

    func testTheGlobeIsTheOriginalsAndTurnsRound() {
        for (g, t, v, r) in [(26.5, 5.6, 3.63, 99.9523), (33.1, 11.4, 0.68, 65.1450), (25.2, 18.8, 2.56, 48.7226), (34.5, 18.8, 1.62, 72.0318),
                             (34.8, 26.6, 1.45, 54.7009), (29.0, 20.8, 2.60, 57.6097), (37.4, 26.3, 3.55, 78.1530), (15.8, 12.8, 3.19, 30.2550),
                             (9.0, 9.7, 3.09, 5.0897), (25.0, 16.5, 0.76, 40.7032), (11.8, 8.4, 0.42, 17.1034), (24.1, 17.8, 2.08, 45.0299),
                             (30.3, 21.1, 0.44, 42.1516), (45.1, 30.2, 1.66, 78.5683), (39.3, 35.3, 4.47, 57.7179), (18.8, 6.8, 3.33, 67.3010)] {
            XCTAssertEqual(HeatLoad.radiant(globe: g, air: t, wind: v), r, accuracy: 0.0002)
            XCTAssertEqual(HeatLoad.globe(radiant: r, air: t, wind: v), g, accuracy: 0.001)
        }
    }

    func testTheLoadFollowsThePhysicalMethod() {
        var squares = 0.0, n = 0.0
        // Air, humidity, wind at 10 m, radiation, height of the sun, load.
        for (t, h, v, s, el, load) in [
            (26.9, 64.0, 1.7, 35.0, 8.0, 23.43), (21.5, 29, 1.9, 316, 20, 17.86), (39.1, 78, 2.7, 326, 65, 38.62), (33.9, 38, 6.8, 653, 65, 28.63),
            (19.2, 76, 1.8, 398, 35, 20.68), (36.9, 48, 2.1, 100, 8, 31.40), (29.7, 21, 4.7, 349, 75, 21.83), (30.3, 49, 2.6, 316, 20, 27.15),
            (35.3, 70, 6.5, 398, 35, 33.60), (12.4, 29, 4.0, 653, 65, 11.49), (39.7, 29, 1.4, 779, 50, 34.32), (22.8, 58, 1.9, 199, 35, 20.57),
            (32.0, 67, 4.6, 932, 65, 31.80), (31.2, 68, 2.4, 653, 65, 31.83), (36.4, 30, 1.8, 221, 20, 28.51), (14.2, 16, 3.5, 779, 50, 12.02),
            (31.0, 89, 6.6, 326, 65, 31.45), (23.9, 72, 5.6, 199, 35, 22.38), (13.8, 43, 2.0, 0, -20, 9.07), (22.7, 88, 5.9, 100, 8, 22.49),
            (30.2, 69, 5.9, 221, 20, 28.09), (38.5, 54, 5.8, 35, 8, 32.59), (21.3, 54, 4.8, 70, 8, 17.49), (23.9, 69, 1.7, 779, 50, 26.28)] {
            let e = h / 100 * exp(17.62 * t / (243.12 + t)), x = log(e), dew = 243.12 * x / (17.62 - x)
            let mine = HeatLoad.outdoor(RaceConditions(temperatureC: t, dewPointC: dew, windMps: v, radiationWm2: s), sunHeightDeg: el)!
            XCTAssertEqual(mine, load, accuracy: 1.8, "\(t) degrees, \(h) percent")
            squares += (mine - load) * (mine - load); n += 1
        }
        XCTAssertLessThan((squares / n).squareRoot(), 0.75)
    }

    func testSunCloudWindAndNightMoveItTheRightWay() {
        let c = RaceConditions(temperatureC: 28, dewPointC: 17, windMps: 2)
        func load(_ change: (inout RaceConditions) -> Void, _ el: Double = 55) -> Double { var x = c; change(&x); return HeatLoad.outdoor(x, sunHeightDeg: el)! }
        let clear = load { _ in }
        XCTAssertGreaterThan(clear, load { $0.cloud = 1 })
        XCTAssertGreaterThan(load { $0.cloud = 1 }, load({ _ in }, -10))
        XCTAssertGreaterThan(clear, load { $0.windMps = 8 })
        XCTAssertGreaterThan(load { $0.dewPointC = 22 }, clear)
        XCTAssertEqual(load({ $0.radiationWm2 = 900 }, -10), load({ _ in }, -10), "no sun at night, whatever the value says")
        XCTAssertGreaterThan(c.heatLoad, load({ _ in }, -10) + 3, "the race warning assumes full sun")
        XCTAssertNil(HeatLoad.outdoor(RaceConditions(temperatureC: .nan, dewPointC: 1), sunHeightDeg: 1))
        XCTAssertNil(HeatLoad.outdoor(RaceConditions(temperatureC: 90, dewPointC: 1), sunHeightDeg: 1))
        // The class of a race did not change.
        XCTAssertEqual(HeatClass.of(c), HeatClass.of(load: c.heatLoad))
    }

    func testTheSunStandsWhereItShould() {
        // Noon on the days of the solstices at 48 north: 90 - 48 +- 23.4.
        XCTAssertEqual(Daylight.sunHeightDeg(lat: 48, lon: 0, ts: 1_782_043_320), 65.4, accuracy: 0.3)      // 2026-06-21 12:02
        XCTAssertEqual(Daylight.sunHeightDeg(lat: 48, lon: 0, ts: 1_797_854_280), 18.6, accuracy: 0.3)      // 2026-12-21 11:58
        XCTAssertLessThan(Daylight.sunHeightDeg(lat: 48, lon: 0, ts: 1_782_000_000), -15)
        // Rising and setting agree with the page for a race.
        for (lat, lon, day) in [(48.1, 11.6, "2026-07-14"), (-33.9, 151.2, "2026-01-26"), (40.7, -74, "2026-11-01")] {
            guard case .rises(let up, let down)? = Daylight.sun(lat: lat, lon: lon, day: day, utcOffsetSeconds: 0) else { return XCTFail(day) }
            let midnight = Double(StudioDay.days(from: "1970-01-01", to: day)! * 86_400)
            for m in [up, down] { XCTAssertEqual(Daylight.sunHeightDeg(lat: lat, lon: lon, ts: midnight + m * 60), -0.83, accuracy: 0.4, day) }
        }
    }
}

final class HeatFormTests: XCTestCase {
    private let today = "2026-08-20"
    private func hot(_ back: Int, _ minutes: Double = 70) -> SessionHeat {
        SessionHeat(day: StudioDay.add(today, -back), source: .weather, load: 26, peak: 27, hotMinutes: minutes)
    }

    func testItGrowsOverOneToTwoWeeksAndFades() {
        func after(_ days: Int) -> HeatForm.State { HeatForm.state((0..<days).map { hot($0) }, today: today) }
        XCTAssertEqual(after(0).phase, .none)
        XCTAssertEqual(after(0).daysToGo, 7)
        XCTAssertEqual(after(3).phase, .building)
        XCTAssertEqual(after(3).daysToGo, 4)
        XCTAssertFalse(after(5).usedToHeat)
        XCTAssertTrue(after(7).usedToHeat, "a week in a row")
        XCTAssertGreaterThan(after(14).form, 0.9)
        XCTAssertGreaterThan(after(14).form - after(7).form, 0.15, "the second week still adds")
        XCTAssertEqual(after(14).heatDays14, 14)
        // Every other day for two weeks gets there too.
        XCTAssertTrue(HeatForm.state((0..<9).map { hot($0 * 2) }, today: today).usedToHeat)
        // Two weeks of heat, then none.
        func faded(_ since: Int) -> HeatForm.State { HeatForm.state((0..<14).map { hot($0 + since) }, today: today) }
        XCTAssertEqual(faded(3).phase, .used)
        XCTAssertEqual(faded(10).phase, .fading)
        XCTAssertEqual(faded(10).daysSinceHeat, 10)
        XCTAssertTrue(faded(20).usedToHeat)
        XCTAssertFalse(faded(35).usedToHeat)
        XCTAssertEqual(faded(11).form / faded(1).form, pow(0.975, 10), accuracy: 0.001, "2.5 percent a day")
    }

    func testADayNeedsAboutAnHour() {
        XCTAssertEqual(HeatForm.state([hot(1, 40)], today: today).heatDays14, 0)
        XCTAssertEqual(HeatForm.state([hot(1, 30), hot(1, 30)], today: today).heatDays14, 1, "two sessions of one day")
        XCTAssertEqual(HeatForm.state([hot(1, 60), hot(1, 60)], today: today).heatDays14, 1)
        // The day that is running takes nothing away.
        let s = HeatForm.state([hot(1)], today: today)
        XCTAssertEqual(s.form, 0.18, accuracy: 0.0001)
        XCTAssertEqual(s.course.count, 90)
    }

    /// 14 o'clock in summer at 48 north, 11 east.
    private let start = 1_787_227_200
    private func hour(_ i: Int, _ t: Double, lat: Double = 48.13, lon: Double = 11.57) -> HeatHour {
        HeatHour(lat: lat, lon: lon, ts: start + i * 3_600, conditions: RaceConditions(temperatureC: t, dewPointC: 18, windMps: 1.5, cloud: 0.2))
    }
    private var spot: HeatForm.Spot { .init(ts: Double(start), lat: 48.1312, lon: 11.5689) }

    func testASessionReadsItsHours() throws {
        guard case .heat(let s) = HeatForm.session(day: today, startTs: start + 1_800, endTs: start + 7_200, spots: [spot], weather: [hour(0, 33), hour(1, 32)]) else { return XCTFail() }
        XCTAssertEqual(s.hotMinutes, 90)
        XCTAssertGreaterThan(try XCTUnwrap(s.load), 23)
        XCTAssertFalse(s.sunEstimated)
        guard case .heat(let cool) = HeatForm.session(day: today, startTs: start, endTs: start + 7_200, spots: [spot], weather: [hour(0, 33), hour(1, 12)]) else { return XCTFail() }
        XCTAssertEqual(cool.hotMinutes, 60, "only the hot hour")
    }

    func testMissingWeatherNamesRoundedPlacesAndHours() {
        // A ride that leaves the first place after an hour.
        let far = HeatForm.Spot(ts: Double(start + 3_600), lat: 48.4449, lon: 11.9)
        XCTAssertEqual(HeatForm.session(day: today, startTs: start, endTs: start + 7_000, spots: [spot, far], weather: [hour(0, 30)]),
                       .needs([HeatNeed(lat: 48.4, lon: 11.9, ts: start + 3_600)]))
        guard case .needs(let all) = HeatForm.session(day: today, startTs: start + 100, endTs: start + 7_000, spots: [spot], weather: []) else { return XCTFail() }
        XCTAssertEqual(all, [HeatNeed(lat: 48.1, lon: 11.6, ts: start), HeatNeed(lat: 48.1, lon: 11.6, ts: start + 3_600)])
        // The neighbouring place serves, another day does not.
        guard case .heat = HeatForm.session(day: today, startTs: start, endTs: start + 3_600, spots: [spot], weather: [hour(0, 30, lat: 48.2, lon: 11.5)]) else { return XCTFail() }
    }

    func testIndoorsOnlyTheWearerCanSay() {
        XCTAssertEqual(HeatForm.session(day: today, startTs: start, endTs: start + 4_000, spots: [], weather: [hour(0, 35)]), .askWearer)
        XCTAssertEqual(HeatForm.session(day: today, startTs: start, endTs: start + 4_200, spots: [], weather: [], answer: true),
                       .heat(SessionHeat(day: today, source: .wearer, hotMinutes: 70)))
        XCTAssertEqual(HeatForm.session(day: today, startTs: start, endTs: start + 4_200, spots: [], weather: [], answer: false),
                       .heat(SessionHeat(day: today, source: .wearer, hotMinutes: 0)))
        // Their word also goes before the weather.
        guard case .heat(let s) = HeatForm.session(day: today, startTs: start, endTs: start + 3_600, spots: [spot], weather: [hour(0, 35)], answer: false) else { return XCTFail() }
        XCTAssertEqual(s.hotMinutes, 0)
        XCTAssertNotNil(s.load)
        guard case .heat(let long) = HeatForm.session(day: today, startTs: start, endTs: start + 90_000, spots: [], weather: [], answer: true) else { return XCTFail() }
        XCTAssertEqual(long.hotMinutes, 360)
    }

    func testExtremeHeatAlwaysAdvisesAgainst() {
        for load in stride(from: 28.1, through: 45, by: 0.7) { for used in [true, false] { XCTAssertEqual(HeatForm.advice(load: load, usedToHeat: used), .against) } }
        XCTAssertEqual(HeatForm.advice(load: 25, usedToHeat: true), .care)
        XCTAssertEqual(HeatForm.advice(load: 20, usedToHeat: true), .none)
        XCTAssertEqual(HeatForm.advice(load: 20, usedToHeat: false), .care)
        XCTAssertEqual(HeatForm.advice(load: 12, usedToHeat: false), .none)
    }

    func testThePulseIsComparedOnlyAtTheSameWorkAndWarmth() throws {
        func e(_ back: Int, _ bpm: Double, load: Double = 24, pace: Double = 3) -> HeatForm.Effort {
            .init(id: "\(back)", day: StudioDay.add(today, -back), family: .running, load: load, output: pace, heartRate: bpm)
        }
        for change in [-12.0, -6, -1, 2, 7] {
            let p = try XCTUnwrap(HeatForm.pulse([e(30, 150), e(25, 152), e(20, 151), e(5, 151 + change), e(2, 151 + change)], family: .running, today: today))
            XCTAssertEqual(p.beats, change, accuracy: 1)
            XCTAssertEqual(p.direction, change <= -3 ? .lower : (change >= 3 ? .higher : .same))
            XCTAssertEqual([p.now, p.before], [2, 3])
        }
        // Slower, or cooler: no comparison.
        XCTAssertNil(HeatForm.pulse([e(30, 150), e(25, 152), e(5, 140, pace: 2.7), e(2, 139, pace: 2.7)], family: .running, today: today))
        XCTAssertNil(HeatForm.pulse([e(30, 150), e(25, 152), e(5, 140, load: 19), e(2, 139, load: 19)], family: .running, today: today))
        XCTAssertNil(HeatForm.pulse([e(30, 150), e(25, 152), e(5, 140)], family: .running, today: today))
        XCTAssertNil(HeatForm.pulse([e(30, 150), e(25, 152), e(5, 140), e(2, 140)], family: .cycling, today: today))
    }

    func testTheSuggestionNeverOverrulesTheWearer() throws {
        var s = RaceSetup()
        XCTAssertFalse(s.heatIsAnswered)
        s.suggestHeat(true)
        XCTAssertTrue(s.usedToHeat)
        XCTAssertEqual(s.heatFrom, .sessions)
        s.suggestHeat(false)
        XCTAssertFalse(s.usedToHeat, "it follows the form while nobody answered")
        s.suggestHeat(true)
        s.usedToHeat = false
        s.suggestHeat(true)
        XCTAssertFalse(s.usedToHeat, "the wearer said no")
        let kept = try JSONDecoder().decode(RaceSetup.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(kept, s)
        XCTAssertTrue(kept.heatIsAnswered)
        s.forgetHeatAnswer()
        s.suggestHeat(true)
        XCTAssertTrue(s.usedToHeat)
        // A yes in a plan from before the suggestion is the wearer's.
        var old = try JSONDecoder().decode(RaceSetup.self, from: Data(#"{"usedToHeat":true}"#.utf8))
        old.suggestHeat(false)
        XCTAssertTrue(old.usedToHeat)
        var no = try JSONDecoder().decode(RaceSetup.self, from: Data(#"{"usedToHeat":false}"#.utf8))
        no.suggestHeat(true)
        XCTAssertTrue(no.usedToHeat, "a no was the preset, nobody had to answer")
    }
}
