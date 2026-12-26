@testable import StrandAnalytics
import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

final class NotificationPictureTests: XCTestCase {
    private typealias Iv = SleepNight.Interval
    /// Monday 2026-08-17, 06:30 UTC.
    private let monday = 1_786_948_200
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; c.firstWeekday = 2; return c }

    private func main(_ intervals: [Iv], hours: Double = 8, asleep: Double = 450) -> SleepNight.Main {
        SleepNight.Main(onset: 0, wake: Int(hours * 3_600), minutes: .init(awake: 30, light: asleep), intervals: intervals, group: [], shown: [])
    }

    func testTheNightIsDrawnAsShares() throws {
        let n = try NotificationPicture.night(main([
            Iv(stage: "light", start: 0, end: 7_200), Iv(stage: "deep", start: 7_200, end: 14_400), Iv(stage: "wake", start: 14_400, end: 14_430),
            Iv(stage: "deep", start: 14_430, end: 18_000), Iv(stage: "rem", start: 20_000, end: 28_800),
        ]), day: "2026-08-17", usualMinutes: 440.4).get()
        XCTAssertEqual(n.pieces.map(\.phase), [.light, .deep, .rem], "half a minute awake is a hairline")
        XCTAssertEqual(n.pieces[1].to, 18_000 / 28_800, accuracy: 0.0001)
        XCTAssertEqual(n.pieces[2].from, 20_000 / 28_800, accuracy: 0.0001, "nothing is drawn where nothing was recorded")
        XCTAssertEqual(n.pieces.last?.to, 1); XCTAssertEqual(n.asleepMinutes, 450); XCTAssertEqual(n.usualMinutes, 440)
        XCTAssertEqual(NotificationPicture.Phase.allCases.map(\.row), [0, 1, 2, 3])
    }

    func testWhenANightIsNotWorthAPicture() {
        func why(_ m: SleepNight.Main?) -> NotificationPicture.Nothing? { if case .failure(let e) = NotificationPicture.night(m, day: "d", usualMinutes: nil) { return e }; return nil }
        XCTAssertEqual(why(nil), .noNight)
        XCTAssertEqual(why(main([Iv(stage: "light", start: 0, end: 5_000)], hours: 1.5, asleep: 80)), .tooShort)
        XCTAssertEqual(why(main([])), .noPhases)
        XCTAssertEqual(why(main([Iv(stage: "light", start: 0, end: 20_000), Iv(stage: "awake", start: 20_000, end: 28_800)])), .noPhases)
    }

    func testTheWeekDrawsRestAndUnknownNightsApart() throws {
        let finding = WeekRecapRule.Finding(weekStart: "2026-08-10", numbers: ["sleepMin": 431, "charge": 60])
        let nights = [WeekRecapRule.Day(day: "2026-08-10", sleepMin: 480, charge: nil, steps: nil), .init(day: "2026-08-11", sleepMin: 600, charge: nil, steps: nil), .init(day: "2026-08-12", sleepMin: 0, charge: nil, steps: nil)]
        let w = try NotificationPicture.week(finding, nights: nights, sessions: [
            .init(day: "2026-08-10", minutes: 30, family: .strength), .init(day: "2026-08-10", minutes: 60, family: .running), .init(day: "2026-08-14", minutes: 45, family: .running),
            .init(day: "2026-08-17", minutes: 45, family: .running),
        ]).get()
        XCTAssertEqual(w.days.count, 7); XCTAssertEqual(w.sessions, 3); XCTAssertEqual(w.trainingMinutes, 135); XCTAssertEqual(w.asleepMinutes, 431)
        XCTAssertEqual(w.days[0].families, [.running, .strength]); XCTAssertEqual(w.days[0].trainingShare, 1); XCTAssertEqual(w.days[4].trainingShare, 0.5)
        XCTAssertEqual(w.days[1].asleepShare, 1); XCTAssertEqual(w.days[0].asleepShare, 0.8)
        XCTAssertNil(w.days[2].asleepMinutes); XCTAssertNil(w.days[2].asleepShare); XCTAssertTrue(w.days[1].families.isEmpty)
        XCTAssertThrowsError(try NotificationPicture.week(nil, nights: nights, sessions: []).get()) { XCTAssertEqual($0 as? NotificationPicture.Nothing, .noReview) }
    }

    func testOnePictureAMorningAndTheWeekComesFirst() async throws {
        let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        // Two weeks of nights from 22:00 to 06:00, the last one ending this Monday and one on Tuesday.
        for back in -1...14 {
            let wake = monday - 1_800 - back * 86_400, start = wake - 28_800
            let stages = "[{\"stage\":\"light\",\"start\":\(start),\"end\":\(start + 14_400)},{\"stage\":\"deep\",\"start\":\(start + 14_400),\"end\":\(start + 20_000)},{\"stage\":\"rem\",\"start\":\(start + 20_000),\"end\":\(wake)}]"
            try await store.upsertSleepSessions([CachedSleepSession(startTs: start, endTs: wake, efficiency: 1, restingHr: nil, avgHrv: nil, stagesJSON: stages)], deviceId: "my-whoop")
            try await store.upsertDailyMetrics([DailyMetric(day: StudioDay.add("2026-08-17", -back), totalSleepMin: 480, efficiency: 1, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                                                            restingHr: nil, avgHrv: nil, recovery: 60, strain: nil, exerciseCount: nil)], deviceId: "my-whoop")
        }
        func night(_ v: NotificationVoice, now: Int, lock: Bool = false, week: Bool = false) async throws -> Result<NotificationPicture.Night, NotificationPicture.Nothing> {
            try await NotificationPicture.morning(for: v, reader: reader, now: now, calendar: utc, privacyLock: lock, weekNotifies: week)
        }
        let locked = try await night(.morningReport, now: monday, lock: true); XCTAssertEqual(locked, .failure(.privacyLock))
        let advice = try await night(.morningAdvice, now: monday); XCTAssertEqual(advice, .failure(.otherVoice))
        let week = try await night(.morningReport, now: monday, week: true); XCTAssertEqual(week, .failure(.weekToday))
        let mine = try await night(.morningReport, now: monday).get()
        XCTAssertEqual(mine.day, "2026-08-17"); XCTAssertEqual(mine.asleepMinutes, 480); XCTAssertEqual(mine.pieces.count, 3)
        try await NotificationPicture.markShown(store: store, now: monday, timeZone: utc.timeZone)
        let twice = try await night(.morningLetter, now: monday + 600); XCTAssertEqual(twice, .failure(.alreadyShown))
        let late = try await NotificationPicture.week(reader: reader, now: monday + 9_000, calendar: utc, privacyLock: false, dismissedDetectedSpans: []); XCTAssertEqual(late, .failure(.alreadyShown))
        // On Tuesday no week is due.
        let tuesday = try await night(.morningReport, now: monday + 86_400, week: true).get(); XCTAssertEqual(tuesday.day, "2026-08-18")
        let none = try await NotificationPicture.week(reader: reader, now: monday + 86_400, calendar: utc, privacyLock: false, dismissedDetectedSpans: []); XCTAssertEqual(none, .failure(.noReview))
        // Shortly before one at night the night of Tuesday is not over.
        let before = try await night(.morningReport, now: monday + 86_400 - 20_000); XCTAssertEqual(before, .failure(.noNight))
    }
}
