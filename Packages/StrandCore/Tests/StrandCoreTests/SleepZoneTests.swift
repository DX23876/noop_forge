import XCTest
import StrandAnalytics
@testable import StrandCore
import WhoopStore

final class SleepZoneTests: XCTestCase {
    private let day = 1_735_689_600 // 2025-01-01 00:00 UTC
    private let home = TimeZone(secondsFromGMT: 0)!
    private let west = TimeZone(identifier: "America/Los_Angeles")!

    func testLocalNightsAcrossTripsAndReturn() throws {
        var history = SleepZones()
        var nights: [(start: Int, end: Int)] = []
        for (index, zone) in [home, west, TimeZone(identifier: "Asia/Kolkata")!, home].enumerated() {
            let arrival = day + index * 5 * 86400
            XCTAssertTrue(history.observe(zone, now: arrival, previous: .init()))
            let raw = String(decoding: try JSONEncoder().encode(history), as: UTF8.self)
            let saved = SleepZones.read(raw)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let window = SleepWindow.resolve(nights: nights, now: arrival, calendar: calendar,
                                             zoneAt: { saved.zone(at: $0, fallback: zone) })
            let offset = zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(arrival)))
            let bedtime = arrival + 20 * 3600 - offset
            if index > 0 {
                XCTAssertEqual(window, SleepWindow(bedtimeMinute: 1200, wakeMinute: 360, source: .measured))
                let settings = QuietHours.Settings(enabled: true, times: .sleep)
                XCTAssertFalse(QuietHours.isAlertQuiet(at: bedtime - 1, settings: settings, sleep: window, calendar: calendar))
                XCTAssertTrue(QuietHours.isAlertQuiet(at: bedtime, settings: settings, sleep: window, calendar: calendar))
            }
            for i in 0..<3 {
                let start = bedtime + i * 86400
                nights.append((start, start + 10 * 3600))
            }
        }
    }




    func testDetectedTripSeedsOlderNights() {
        let trip = JetLag.Trip(id: "trip", homeOffsetMinutes: 0, destinationOffsetMinutes: -480,
                               startDay: "2025-01-01", createdAt: day, source: .detected)
        var history = SleepZones()
        XCTAssertTrue(history.observe(west, now: day + 3600, previous: .init(trip: trip)))
        XCTAssertEqual(history.zone(at: day - 1, fallback: west), home)
        XCTAssertEqual(history.zone(at: day, fallback: home), west)
    }

}
