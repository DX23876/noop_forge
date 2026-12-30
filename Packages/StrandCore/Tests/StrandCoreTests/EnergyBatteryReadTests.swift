import StrandAnalytics
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// The energy battery over a real store: which sleep the day began with, across shifts, travel and clock changes.
final class EnergyBatteryReadTests: XCTestCase {
    private func calendar(_ zone: String) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c }
    private func ts(_ text: String, _ zone: String) -> Int {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; f.timeZone = TimeZone(identifier: zone)
        return Int(f.date(from: text)!.timeIntervalSince1970)
    }
    private func sleep(_ start: Int, _ end: Int, efficiency: Double = 0.95) -> CachedSleepSession {
        let minutes = Double(end - start) / 60, awake = minutes * (1 - efficiency)
        return CachedSleepSession(startTs: start, endTs: end, efficiency: efficiency, restingHr: nil, avgHrv: nil,
                                  stagesJSON: #"{"awake":\#(awake),"light":\#(minutes - awake),"deep":0,"rem":0}"#)
    }

    func testTheDayBeginsWithTheMainSleep() throws {
        let berlin = calendar("Europe/Berlin"), z = "Europe/Berlin"
        let nights = (10...16).map { sleep(ts("2026-06-\($0) 23:00", z), ts("2026-06-\($0 + 1) 07:00", z)) }
        let nap = sleep(ts("2026-06-17 13:00", z), ts("2026-06-17 13:40", z))
        let now = ts("2026-06-17 20:00", z)
        let s = try XCTUnwrap(EnergyBatteryRead.sleeps(nights + [nap], now: now, habitualMidsleepSec: nil, calendar: berlin))
        XCTAssertEqual(s.wakeTs, ts("2026-06-17 07:00", z))
        XCTAssertEqual(s.all.count, 8)
        // Before the night has ended, the day before is still running.
        XCTAssertEqual(EnergyBatteryRead.sleeps(nights, now: ts("2026-06-17 02:00", z), habitualMidsleepSec: nil, calendar: berlin)?.wakeTs, ts("2026-06-16 07:00", z))
        // A night without the strap: the nap does not become the night.
        XCTAssertEqual(EnergyBatteryRead.sleeps(Array(nights.dropLast()) + [nap], now: now, habitualMidsleepSec: nil, calendar: berlin)?.wakeTs, ts("2026-06-16 07:00", z))
        XCTAssertNil(EnergyBatteryRead.sleeps([nap], now: now, habitualMidsleepSec: nil, calendar: berlin))
        // After a night shift.
        let day = sleep(ts("2026-06-17 08:30", z), ts("2026-06-17 15:00", z))
        XCTAssertEqual(EnergyBatteryRead.sleeps(Array(nights.dropLast()) + [day], now: now, habitualMidsleepSec: nil, calendar: berlin)?.wakeTs, day.endTs)
    }

    func testBedtimeAcrossShiftsTravelAndClockChanges() {
        let window = SleepWindow(bedtimeMinute: 23 * 60, wakeMinute: 7 * 60, source: .measured)
        func hours(_ wake: String, _ zone: String) -> Double {
            let w = ts(wake, zone); return Double(EnergyBatteryRead.bedtime(after: w, window: window, calendar: calendar(zone)) - w) / 3_600
        }
        XCTAssertEqual(hours("2026-06-17 07:00", "Europe/Berlin"), 16)
        XCTAssertEqual(hours("2026-06-17 09:30", "Asia/Tokyo"), 13.5)
        XCTAssertEqual(hours("2026-06-17 15:00", "Europe/Berlin"), 16, "after a night shift 23:00 is no bedtime")
        // The days with 23 and 25 hours: the clock goes at 02:00 in Berlin and at midnight in Santiago.
        XCTAssertEqual(hours("2026-03-29 01:30", "Europe/Berlin"), 16, "20.5 hours by the clock is too far")
        XCTAssertEqual(hours("2026-10-25 07:00", "Europe/Berlin"), 16)
        XCTAssertEqual(hours("2026-09-05 08:00", "America/Santiago"), 15)
        let late = SleepWindow(bedtimeMinute: 60, wakeMinute: 9 * 60, source: .measured), w = ts("2026-10-31 09:00", "America/New_York")
        XCTAssertEqual(EnergyBatteryRead.bedtime(after: w, window: late, calendar: calendar("America/New_York")) - w, 16 * 3_600)
    }

    func testAStoredDayFollowsItsInputs() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        var utc = Calendar(identifier: .gregorian); utc.timeZone = .current
        let wake = Int(utc.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 7))!.timeIntervalSince1970), now = wake + 10 * 3_600
        func read(_ stress: [DaytimeStress.HourPoint] = [], calm: Double? = 75, maxHR: Double = 190) async -> Result<EnergyBattery.Reading, EnergyBattery.Missing> {
            await EnergyBatteryRead.read(reader: reader, now: now, calendar: utc, maxHR: maxHR, age: 40, sex: "male") { _, _ in .init(calmPulse: calm, hours: stress) }
        }
        func missing(_ r: Result<EnergyBattery.Reading, EnergyBattery.Missing>) -> EnergyBattery.Missing? { if case .failure(let m) = r { return m }; return nil }
        let empty = await read()
        XCTAssertEqual(missing(empty), .night)
        try await store.upsertSleepSessions((0..<5).map { sleep(wake - $0 * 86_400 - 8 * 3_600, wake - $0 * 86_400) }, deviceId: "my-whoop-noop")
        let noCharge = await read()
        XCTAssertEqual(missing(noCharge), .charge)
        try await store.upsertDailyMetrics([DailyMetric(day: "2026-06-17", totalSleepMin: 456, efficiency: 0.95, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                                                        restingHr: 55, avgHrv: 60, recovery: 70, strain: nil, exerciseCount: nil)], deviceId: "my-whoop-noop")
        let noPulse = await read()
        XCTAssertEqual(missing(noPulse), .readings)
        func pulse(_ from: Int, _ to: Int, _ bpm: Int) async throws {
            try await store.insert(Streams(hr: stride(from: from, to: to, by: 10).map { HRSample(ts: $0, bpm: bpm) }), deviceId: "my-whoop")
        }
        try await pulse(wake, wake + 4 * 3_600, 80)
        try await pulse(wake + 5 * 3_600, now, 80)
        guard case .success(let calm) = await read() else { return XCTFail("a reading") }
        XCTAssertEqual(calm.measured, 0.9, accuracy: 0.02)
        try await pulse(wake + 4 * 3_600, wake + 5 * 3_600, 150)
        guard case .success(let run) = await read(), case .success(let tense) = await read([.init(hour: 14, startTs: wake + 7 * 3_600, level: 2.5, meanHR: 80, rmssd: nil)]) else { return XCTFail("a reading") }
        XCTAssertLessThan(run.now, calm.now - 10)
        XCTAssertEqual(tense.points(.stress), -3, accuracy: 0.01)
        XCTAssertEqual(run.bedtimeTs, wake + 16 * 3_600)
        XCTAssertEqual(run.curve.first?.value, run.start)
        // No own calm pulse yet: no stress, and the page says so.
        guard case .success(let young) = await read(calm: nil) else { return XCTFail("a reading") }
        XCTAssertFalse(young.stressKnown); XCTAssertEqual(young.points(.stress), 0)
        // A maximum reached in training on two days counts when it lies above the profile's; one day proves nothing.
        func peak(_ day: String) async throws {
            _ = try await store.upsertMetricSeries([MetricPoint(day: day, key: DailyAnalysis.workoutPeakKey, value: 188)], deviceId: "my-whoop-noop")
        }
        try await peak("2026-06-03")
        guard case .success(let once) = await read(maxHR: 170) else { return XCTFail("a reading") }
        XCTAssertNil(once.measuredMaxHR)
        try await peak("2026-06-10")
        guard case .success(let twice) = await read(maxHR: 170), case .success(let enough) = await read(maxHR: 190) else { return XCTFail("a reading") }
        XCTAssertEqual(twice.measuredMaxHR ?? 0, 188, accuracy: 0.1); XCTAssertNil(enough.measuredMaxHR)
        XCTAssertGreaterThan(twice.points(.load), once.points(.load) + 2)
        XCTAssertEqual(EnergyBatteryText.maximum(twice)?.english, "Your pulse reached 188, more than the maximum in your profile. This page counts with the measured value.")
    }

    func testTheWordsDoNotClaimOrBlame() {
        XCTAssertEqual(EnergyBatteryText.value(61.6).english, "62 of 100")
        XCTAssertEqual(EnergyBatteryText.morningNote(charge: 80, start: 65, asleepMinutes: 440)?.id, "battery.belowCharge")
        XCTAssertEqual(EnergyBatteryText.morningNote(charge: 30, start: 60, asleepMinutes: 440)?.id, "battery.aboveCharge")
        XCTAssertNil(EnergyBatteryText.morningNote(charge: 20, start: 46, asleepMinutes: 150), "2.5 hours are not \"you have slept\"")
        for (charge, start) in [(80.0, 83.0), (60, 75), (30, 45)] { XCTAssertNil(EnergyBatteryText.morningNote(charge: charge, start: start, asleepMinutes: 440)) }
        let all = [EnergyBatteryText.what, EnergyBatteryText.estimate, EnergyBatteryText.training, EnergyBatteryText.noStress, EnergyBatteryText.missing,
                   EnergyBatteryText.morningNote(charge: 80, start: 65, asleepMinutes: 440)!, EnergyBatteryText.morningNote(charge: 30, start: 60, asleepMinutes: 440)!]
            + EnergyBattery.Phase.allCases.map(EnergyBatteryText.phase) + EnergyBattery.Cause.allCases.map(EnergyBatteryText.cause)
        XCTAssertEqual(EnergyBatteryText.name.key, "Core Battery")
        for p in all {
            XCTAssertFalse(p.key.contains("Core Battery"), "the name stands in one key; a sentence takes it as an argument")
            for word in ["percent", "%", "accura", "predict", "illness", "performance", "lost", "drain", "cost"] {
                XCTAssertFalse(p.english.lowercased().contains(word), "\(p.english): \(word)")
            }
        }
    }
}
