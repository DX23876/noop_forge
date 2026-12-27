import XCTest
@testable import StrandCore
import StrandAnalytics
import WhoopProtocol
import WhoopStore

final class MetricStatesTests: XCTestCase {
    private struct Values { var totalSleepMin: Double?, restingHr: Int?, avgHrv: Double?, recovery: Double?, spo2Pct: Double?, respRateBpm: Double?, skinTempC: Double?, sleepHrOnly = false }
    private func row(_ day: String, _ change: (inout Values) -> Void = { _ in }) -> DailyMetric {
        var v = Values(); change(&v)
        return DailyMetric(day: day, totalSleepMin: v.totalSleepMin, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: v.restingHr, avgHrv: v.avgHrv, recovery: v.recovery,
                           strain: nil, exerciseCount: nil, spo2Pct: v.spo2Pct, respRateBpm: v.respRateBpm, skinTempC: v.skinTempC, sleepHrOnly: v.sleepHrOnly)
    }
    private func nights(_ n: Int, _ change: @escaping (inout Values) -> Void) -> [DailyMetric] { (0..<n).map { i in row(String(format: "2026-11-%02d", i + 1), change) } }
    private func facts(_ row: DailyMetric? = nil, _ days: [DailyMetric] = [], charge: TodaySnapshot.Charge = .noData, night: MetricStates.Night = .unknown) -> MetricStates.Facts { .init(row: row, days: days, charge: charge, night: night) }

    func testWhyANightLeftNoValue() {
        let old = nights(20) { $0.avgHrv = 50; $0.recovery = 60; $0.totalSleepMin = 400; $0.restingHr = 50; $0.respRateBpm = 14; $0.skinTempC = 34; $0.spo2Pct = 96 }
        for m in MetricStates.Metric.allCases where m.isNightly {
            XCTAssertEqual(MetricStates.resolve(m, facts(nil, old, night: .pending)), .notLoaded)
            XCTAssertEqual(MetricStates.resolve(m, facts(nil, old, night: .offWrist)), .notWorn)
            XCTAssertEqual(MetricStates.resolve(m, facts(nil, old, night: .hardlyRecorded)), .wornTooLittle(secondsLeft: nil), "no number: a night cannot be made up for in minutes")
            XCTAssertEqual(MetricStates.resolve(m, facts(nil, old, night: .ahead)), .afterNight)
            XCTAssertEqual(MetricStates.resolve(m, facts(nil, old)), .unclear, "nothing is claimed that is not known")
            XCTAssertEqual(MetricStates.resolve(m, facts(nil, [])), .neverRecorded)
        }
        var four = facts(nil, old, night: .offWrist); four.measuresOxygen = false
        XCTAssertEqual(MetricStates.resolve(.bloodOxygen, four), .notSupported, "wearing it more would not help")
    }

    func testLearning() {
        XCTAssertEqual(MetricStates.resolve(.charge, facts(nil, [], charge: .calibrating(nights: 1), night: .offWrist)), .learning(daysLeft: 3))
        let warm = nights(3) { $0.skinTempC = 34 }
        XCTAssertEqual(MetricStates.resolve(.skinTemperature, facts(warm.last, warm)), .learning(daysLeft: 1))
        var f = facts(); f.loadLearningDay = 20
        XCTAssertEqual(MetricStates.resolve(.trainingLoad, f), .learning(daysLeft: 9)); f.loadLearningDay = 28
        XCTAssertEqual(MetricStates.resolve(.trainingLoad, f), .learning(daysLeft: 1)); f.loadLearningDay = nil
        XCTAssertEqual(MetricStates.resolve(.trainingLoad, f), .neverRecorded); f.hasLoad = true
        XCTAssertEqual(MetricStates.resolve(.trainingLoad, f), .measured)
    }

    func testEstimates() {
        let few = nights(6) { $0.avgHrv = 50 }, many = nights(14) { $0.avgHrv = 50 }
        XCTAssertEqual(MetricStates.resolve(.charge, facts(nil, few, charge: .scored(pct: 60))), .estimated(.shortBaseline)); XCTAssertEqual(MetricStates.resolve(.charge, facts(nil, many, charge: .scored(pct: 60))), .measured)
        let r = row("2026-12-01") { $0.respRateBpm = 14; $0.avgHrv = 50; $0.totalSleepMin = 400; $0.sleepHrOnly = true }
        var f = facts(r); f.oxygenCandidate = 95
        XCTAssertEqual(MetricStates.resolve(.breathing, f), .estimated(.beats)); XCTAssertEqual(MetricStates.resolve(.hrv, f), .estimated(.pulseOnly)); XCTAssertEqual(MetricStates.resolve(.sleep, f), .estimated(.pulseOnly)); XCTAssertEqual(MetricStates.resolve(.bloodOxygen, f), .measured)
        f.oxygenUnconfirmed = true
        XCTAssertEqual(MetricStates.resolve(.bloodOxygen, f), .estimated(.unconfirmed))
        f.watch = true; XCTAssertEqual(MetricStates.resolve(.hrv, f), .estimated(.watch))
        var s = facts(row("2026-12-01") { $0.totalSleepMin = 400 }); s.sparseMotion = true
        XCTAssertEqual(MetricStates.resolve(.sleep, s), .estimated(.partial))
    }

    func testHowMuchLongerOnlyWhereTheRuleAllowsIt() {
        var f = facts()
        XCTAssertEqual(MetricStates.resolve(.effort, f), .wornTooLittle(secondsLeft: 600)); f.pulseReadings = 420; f.pulseSpan = 420
        XCTAssertEqual(MetricStates.resolve(.effort, f), .wornTooLittle(secondsLeft: 180)); f.effort = 3
        XCTAssertEqual(MetricStates.resolve(.effort, f), .measured)
        // Stress needs five minutes within one hour. With two minutes of the hour left they have to come from the next.
        f.stress = .empty; f.stressReadings = 60; f.minuteOfDay = 10 * 60 + 20
        XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: 240)); f.minuteOfDay = 10 * 60 + 58
        XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: 420)); f.minuteOfDay = 23 * 60
        XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: nil)); f.watch = true; f.minuteOfDay = 600
        XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: nil))
    }

    /// A morning worn while the phone was elsewhere is on the strap: "about 5 more minutes" was never true for it.
    func testHoursStillOnTheStrapAreNotTooLittleWear() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let midnight = cal.date(from: DateComponents(year: 2026, month: 12, day: 27))!, at = Int(midnight.timeIntervalSince1970)
        let now = midnight.addingTimeInterval(10 * 3_600 + 40 * 60)
        XCTAssertEqual(MetricStates.waitingHours(arrived: at + 5 * 3_600, now: now, calendar: cal), 4, "6 to 10")
        XCTAssertEqual(MetricStates.waitingHours(arrived: at + 9 * 3_600 + 60, now: now, calendar: cal), 0, "not one whole hour")
        XCTAssertEqual(MetricStates.waitingHours(arrived: at, now: midnight.addingTimeInterval(6 * 3_600 + 60), calendar: cal), 0)
        XCTAssertEqual(MetricStates.waitingHours(arrived: at, now: midnight.addingTimeInterval(23 * 3_600), calendar: cal), 16, "until 22")
        var f = facts(); f.stress = .empty; f.minuteOfDay = 640; f.stressHoursOnStrap = 4
        XCTAssertEqual(MetricStates.resolve(.stress, f), .notLoaded)
        f.stressHoursOnStrap = 0
        XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: 300))
    }

    /// The minutes left are true: a day with exactly so much more heart rate is scored.
    func testTheTimeLeftIsTheRulesOwn() {
        for have in [0, 5, 100, 599] {
            var f = facts(); f.pulseReadings = have; f.pulseSpan = max(0, have - 1)
            guard case .wornTooLittle(let left?) = MetricStates.resolve(.effort, f) else { return XCTFail() }
            XCTAssertNotNil(StrainScorer.strain((0..<(have + left)).map { .init(ts: $0, bpm: 120) }, maxHR: 190, restingHR: 50), "\(have)")
        }
    }

    /// "About 5 more minutes. Keep your strap on" was said while the strap was not connected.
    func testAStrapThatIsAwayPromisesNoMinutes() {
        var f = facts(); f.stress = .empty; f.minuteOfDay = 620; f.stressReadings = 60
        XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: 240), "nobody asked")
        f.connected = true; XCTAssertEqual(MetricStates.resolve(.stress, f), .wornTooLittle(secondsLeft: 240))
        f.connected = false
        XCTAssertEqual(MetricStates.resolve(.stress, f), .notConnected); XCTAssertEqual(MetricStates.resolve(.effort, f), .notConnected)
        XCTAssertEqual(ValueStateText.next(.notConnected, metric: .stress)?.id, "value.next.sync")
        f.watch = true; XCTAssertNotEqual(MetricStates.resolve(.stress, f), .notConnected)
    }

    func testEveryStateHasItsSentence() {
        let all: [ValueState] = ValueState.From.allCases.map { .estimated($0) } + [.learning(daysLeft: 1), .learning(daysLeft: 3), .wornTooLittle(secondsLeft: nil), .wornTooLittle(secondsLeft: 61), .moved, .notWorn, .neverRecorded, .notSupported, .afterNight, .notLoaded, .notConnected, .unclear]
        for s in all { for m in MetricStates.Metric.allCases { XCTAssertNotNil(ValueStateText.sentence(s, metric: m), s.id) } }
        XCTAssertNil(ValueStateText.sentence(.measured))
        XCTAssertEqual(ValueStateText.sentence(.wornTooLittle(secondsLeft: 61), metric: .effort)?.args, [.int(2)]); XCTAssertEqual(ValueStateText.sentence(.wornTooLittle(secondsLeft: 7_200))?.id, "value.wornTooLittle.hours")
        XCTAssertNil(ValueStateText.next(.unclear)); XCTAssertEqual(ValueStateText.next(.neverRecorded, metric: .trainingLoad)?.id, "value.next.train")
    }

    // MARK: Reading

    /// 2026-12-20 12:00 UTC.
    private let noon = 1_797_768_000
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private let window = SleepWindow(bedtimeMinute: 23 * 60, wakeMinute: 7 * 60, source: .standard)

    func testReadingFromAStore() async throws {
        let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        let snap = TodaySnapshot(days: [], logicalKey: "2026-12-20", localKey: "2026-12-20", importedRest: nil, restTraits: await reader.restTraits(from: "2026-12-01", to: "2026-12-20"), restSeries: [], hrvEpoch: 0, recoveryEpoch: 0)
        let now = Date(timeIntervalSince1970: Double(noon))
        let empty = await MetricStates.facts(reader: reader, snapshot: snap, days: [], window: window, now: now, calendar: utc)
        XCTAssertEqual(empty.night, .unknown, "a strap that never handed anything over holds nothing"); XCTAssertEqual(MetricStates.resolve(.hrv, empty), .neverRecorded)
        let early = await MetricStates.facts(reader: reader, snapshot: snap, days: [], window: window, now: now.addingTimeInterval(-5 * 3_600), calendar: utc)
        XCTAssertEqual(early.night, .ahead)
        // Off the wrist all night, and the history has arrived.
        let night = noon - 13 * 3_600
        let gravity = stride(from: noon - 3_600, to: noon - 600, by: 1).map { GravitySample(ts: $0, x: 0, y: 0, z: 1) }
        let events = [WhoopEvent(ts: night - 3_600, kind: "WRIST_OFF(10)", payload: [:]), WhoopEvent(ts: noon - 3_600, kind: "WRIST_ON(9)", payload: [:])]
        try await store.insert(Streams(gravity: gravity, events: events), deviceId: "strap")
        let off = await MetricStates.facts(reader: reader, snapshot: snap, days: nights(5) { $0.avgHrv = 50 }, window: window, now: now, calendar: utc)
        XCTAssertEqual(off.night, .offWrist); XCTAssertEqual(MetricStates.resolve(.hrv, off), .notWorn)
        let known = await CurveReasons.read(reader: reader, from: night, to: noon)
        XCTAssertEqual(known.map(\.why), [.notWorn, .notLoaded]); XCTAssertEqual(known[0].to, noon - 3_600); XCTAssertEqual(known[1].from, noon - 601)
        let s = CurveGaps.lay([], signal: .heartRate, from: night, to: noon, known: known); XCTAssertEqual(s.first?.why, .notWorn)
    }
}
