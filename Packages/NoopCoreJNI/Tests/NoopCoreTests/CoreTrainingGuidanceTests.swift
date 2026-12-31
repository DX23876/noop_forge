import Foundation
import XCTest
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopProtocol
import WhoopStore
@testable import NoopCore

/// Android's `training.guidance` reads the same snapshot as the iPhone (Training Load plan, phase 2).
@MainActor
final class CoreTrainingGuidanceTests: XCTestCase {
    private struct Out: Decodable {
        struct Advice: Decodable { var stance: String; var reason: String; var state: String; var effortLow: Double? }
        struct Offer: Decodable { var kind: String; var minutes: Int? }
        struct Focus: Decodable { var focus: String; var source: String }
        struct Week: Decodable { var targetLow: Int; var complete: Bool; var minutes: Int }
        var advice: Advice
        var offers: [Offer]
        var cardioFocus: Focus
        var weeks: [Week]
    }

    /// The day's advice is held in the process's defaults, so another test asking about today would answer for this one.
    override func setUp() async throws {
        UserDefaults.standard.removeObject(forKey: TrainingGuidanceAdviceStore.key)
        CoreReadFixture.forgetHeldAdvice(after: self)
    }

    private func read(_ args: [String: Any], store: WhoopStore) async throws -> Out {
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let json = CoreRead.json(await CoreTrainingGuidance.read(args, store: store, reader: reader))
        return try JSONDecoder().decode(Out.self, from: Data(json.utf8))
    }

    func testANewWearerGetsTheGuidelineAndAStartingWalk() async throws {
        let store = try await WhoopStore.inMemory()
        let out = try await read(["maxHR": 190, "sex": "male"], store: store)
        XCTAssertEqual(out.cardioFocus.focus, "health")
        XCTAssertEqual(out.weeks.count, TrainingGuidanceReader.weeksRead)
        XCTAssertEqual(out.weeks.first?.targetLow, 150)
        XCTAssertEqual(out.weeks.last?.complete, false, "the running week is not complete")
        XCTAssertNotEqual(out.advice.stance, "push", "no night measured never pushes")
        XCTAssertEqual(out.offers.first?.kind, "startWalk")
        XCTAssertEqual(out.offers.first?.minutes, 30)
    }

    func testADietPlanToLoseWeightRaisesTheTarget() async throws {
        let store = try await WhoopStore.inMemory()
        let plan = DietPlan(goal: .lose, pacePercent: 0.5, form: .balanced, goalWeightKg: 90, startDay: "2026-09-01",
                            startWeightKg: 100)
        let out = try await read(["maxHR": 190, "sex": "male", "plan": plan.encoded()!], store: store)
        XCTAssertEqual(out.cardioFocus.focus, "loseWeight")
        XCTAssertEqual(out.cardioFocus.source, "dietPlan")
        XCTAssertEqual(out.weeks.first?.targetLow, 250)
    }

    /// Q17, Q27: a hard planned session on a held-back day can be moved to tomorrow; on a steady day it stays.
    func testAHardPlanOnAnEasyDayIsOfferedToMove() {
        var o = TrainingGuidanceReader.Options(maxHR: 190, sex: "male")
        o.plannedProposalId = UUID()
        o.plannedTitle = "Intervals"
        o.plannedHard = true
        let easy = MorningAdvice.resolve(.init(charge: 20, night: .scored, plannedToday: true))
        XCTAssertEqual(TrainingGuidanceReader.movable(options: o, advice: easy, today: "2026-11-28")?.tomorrow, "2026-11-29")
        let steady = MorningAdvice.resolve(.init(charge: 80, night: .scored, plannedToday: true))
        XCTAssertNil(TrainingGuidanceReader.movable(options: o, advice: steady, today: "2026-11-28"))
    }

    /// The question about a session names that session's day: this morning's swim was not yesterday.
    func testTheRatingQuestionNamesTheDayOfItsSession() {
        let now = Date()
        let today = TrainingFlagshipText.checkTitle(startTs: Int(now.timeIntervalSince1970), now: now)
        let yesterday = TrainingFlagshipText.checkTitle(startTs: Int(now.timeIntervalSince1970) - 86_400, now: now)
        XCTAssertEqual(yesterday, String(localized: "How was yesterday?"))
        XCTAssertNotEqual(today, yesterday)
    }

    func testTheActiveMinutesSeriesFillsTheWeek() async throws {
        let store = try await WhoopStore.inMemory()
        let today = StoreReader.localDayKey(Date())
        let keys = ActiveMinutesDay.seriesKeys
        _ = try await store.upsertMetricSeries([MetricPoint(day: today, key: keys.everydayModerate, value: 20),
                                                MetricPoint(day: today, key: keys.sessionVigorous, value: 10)],
                                               deviceId: StoreReader.computedReadIds(activeDeviceId: "my-whoop").first!)
        let out = try await read(["maxHR": 190, "sex": "male"], store: store)
        XCTAssertEqual(out.weeks.last?.minutes, 40, "vigorous minutes count double")
    }

    /// Lifting has its own scale: its pulse is taken out of the active minutes, a run at the same time stays in, and a
    /// day nobody measured is not a day without movement.
    func testTheMinutesLeaveLiftingOutAndKnowTheirGaps() async throws {
        await SpanMinutes.shared.forget()
        let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let start = 1_780_000_000 / 86_400 * 86_400 + 12 * 3_600
        let day = AnalyticsEngine.dayString(start, offsetSec: 0), id = StoreReader.computedReadIds(activeDeviceId: "my-whoop").first!
        let keys = ActiveMinutesDay.seriesKeys
        // Forty hard minutes in the gym and thirty hard minutes elsewhere, as the daily pass stored them.
        _ = try await store.upsertMetricSeries([MetricPoint(day: day, key: keys.sessionVigorous, value: 70),
                                                MetricPoint(day: day, key: EffortRestingHR.seriesKey, value: 60)], deviceId: id)
        _ = try await store.insert(Streams(hr: (0..<40 * 60).map { HRSample(ts: start + $0, bpm: 160) }), deviceId: "my-whoop")
        func session(_ id: String, _ kind: TrainingActivityKind, _ from: Int, _ minutes: Int) -> UnifiedTrainingSession {
            UnifiedTrainingSession(id: id, kind: kind, row: WorkoutRow(startTs: from, endTs: from + minutes * 60, sport: kind == .strength ? "Strength Training" : "Running",
                                                                       source: "test", durationS: nil, energyKcal: nil, avgHr: nil, maxHr: nil,
                                                                       strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil), components: [], fusionOrigin: "test")
        }
        // The run is a twin of another record, so no rated minutes stand in for its pulse.
        var twins = TrainingCardioLoadResolution()
        twins.duplicateSessionIds = ["run"]
        let resolution = twins
        func count(_ sessions: [UnifiedTrainingSession]) async -> ActiveMinutesCount {
            await TrainingGuidanceReader.activeMinutes(
                reader: reader, from: WeeklyDigestEngine.addDays(day, -1), options: .init(maxHR: 190, sex: "male"),
                today: WeeklyDigestEngine.addDays(day, 1), sessions: sessions,
                resolution: resolution, ratings: [],
                strengthWorkouts: [], offset: 0, days: [])
        }
        let lifting = session("gym", .strength, start, 40)
        let out = await count([lifting])
        XCTAssertEqual(out.byDay[day]?.total, 60, "only the thirty hard minutes outside the gym, counted double")
        XCTAssertEqual(out.unmeasured, [WeeklyDigestEngine.addDays(day, -1)], "today is still running")
        let both = await count([lifting, session("run", .endurance, start + 30 * 60, 10)])
        XCTAssertEqual(both.byDay[day]?.total, 80, "the ten minutes of running stay in")

        XCTAssertEqual(TrainingGuidanceReader.strengthAmounts(sessions: [lifting], strengthWorkouts: [], offset: 0)[day]?.isStrengthDay, true)
        XCTAssertEqual(TrainingGuidanceReader.strengthAmounts(sessions: [session("s", .strength, start, 5)], strengthWorkouts: [], offset: 0)[day]?.isStrengthDay,
                       false, "five minutes without a set are no strength day")
    }

    /// A rested day at the end of a week behind the goal pushes, but not in the easier days after an injury the wearer trained around, and
    /// not while the pauses cannot be read.
    func testTheEasierDaysAfterAPauseNeverPush() async throws {
        var c = Calendar(identifier: .gregorian); c.timeZone = .current
        let now = Int(try XCTUnwrap(c.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 14))).timeIntervalSince1970), today = "2026-12-13"
        func stance(_ pause: PlanPause?, plannedTitle: String? = nil) async throws -> (stance: AdviceStance, figure: Figure.Facts) {
            let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
            // The week was measured and quiet. Days nobody measured would not count as behind the goal.
            _ = try await store.upsertMetricSeries((0..<7).map {
                MetricPoint(day: WeeklyDigestEngine.addDays(today, -$0), key: ActiveMinutesDay.seriesKeys.everydayModerate, value: 0)
            }, deviceId: StoreReader.computedReadIds(activeDeviceId: "my-whoop").first!)
            if let pause { _ = try await PlanPauseBook.set(pause, store: store, today: today, now: now) }
            let defaults = try XCTUnwrap(UserDefaults(suiteName: "guidance.\(UUID().uuidString)"))
            let days = [DailyMetric(day: today, totalSleepMin: 480, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: 50, avgHrv: 70, recovery: 90,
                                    strain: nil, exerciseCount: nil)]
            var options = TrainingGuidanceReader.Options(maxHR: 190, sex: "male"); options.plannedTitle = plannedTitle
            let snap = await TrainingGuidanceReader.read(reader: reader, days: days, options: options, now: now, defaults: defaults)
            return (snap.advice.stance, try await Figure.facts(reader: reader, advice: snap.forFigure, now: now, calendar: c, dismissedDetectedSpans: []))
        }
        let free = try await stance(nil); XCTAssertEqual(free.stance, .push); XCTAssertFalse(free.figure.easing)
        XCTAssertFalse(free.figure.planned)
        let planned = try await stance(nil, plannedTitle: "Push day"); XCTAssertTrue(planned.figure.planned, "the figure knows the plan as the advice does")
        let knee = try await stance(PlanPause(id: "k", reason: .injured, from: "2026-11-20", back: "2026-12-05", parts: [.knee]))
        XCTAssertNotEqual(knee.stance, .push); XCTAssertTrue(knee.figure.easing); XCTAssertFalse(knee.figure.quiet)
        let over = try await stance(PlanPause(id: "k", reason: .injured, from: "2026-10-20", back: "2026-10-24", parts: [.knee])); XCTAssertEqual(over.stance, .push)
    }
}
