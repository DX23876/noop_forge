import Foundation
import XCTest
import StrandAnalytics
@testable import StrandCore
import StrandImport
import StrandTraining
import WhoopStore
@testable import NoopCore

/// Writes what the coach's tools answer for four invented people, for the test material of `CoachFigureCheck`
/// (`StrandCoreTests/CoachReplies/evidence-*.txt`). Runs only with `COACH_EVIDENCE_OUT` set to a folder; the files are
/// frozen in the repository, since the tools read the wall clock. Everything here is made up from a counter.
@MainActor
final class CoachEvidenceDumpTests: XCTestCase {
    private struct Person {
        let name: String, seed: UInt64, charge: Double, sleep: Double, hrv: Double, rhr: Double, effort: Double
        let weight: Double, slope: Double, days: Int, gaps: Set<Int>, sports: [(String, Double, Double, Int)]
        let lifts: [(String, Double)], food: Bool
        let calls: [(String, [String: Any])]
    }

    private struct Dice { var s: UInt64
        mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double((s >> 33) % 10_000) / 10_000 }
        mutating func around(_ v: Double, _ spread: Double) -> Double { v + (next() + next() - 1) * spread } }

    private let people: [Person] = [
        Person(name: "a", seed: 11, charge: 62, sleep: 432, hrv: 54, rhr: 53, effort: 41, weight: 81.6, slope: -0.05, days: 60,
               gaps: [9], sports: [("Running", 48, 8.4, 146), ("Cycling", 75, 27.5, 131)],
               lifts: [("Bench Press", 80), ("Back Squat", 105), ("Lat Pulldown", 62.5)], food: true,
               calls: [("get_biometric_summary", [:]), ("get_recent_workouts", [:]), ("get_sleep_detail", ["nights": 7]),
                       ("get_readiness", [:]), ("get_charge_drivers", [:]), ("get_strength_history", ["days": 60, "limit": 3])]),
        Person(name: "b", seed: 77, charge: 71, sleep: 465, hrv: 78, rhr: 47, effort: 52, weight: 64.2, slope: 0.01, days: 120,
               gaps: [], sports: [("Running", 62, 11.2, 151), ("Running", 38, 6.7, 139), ("Yoga", 40, 0, 96)], lifts: [], food: false,
               calls: [("get_range_report", ["days": 30]), ("get_metric_history", ["metric": "hrv", "days": 120]),
                       ("get_recent_workouts", ["limit": 10]), ("get_training_load", [:]), ("get_zone_minutes", ["days": 14]),
                       ("get_session_outlook", ["sport": "Running", "planned_effort": 60, "planned_sleep_hours": 8]),
                       ("get_tonight_sleep", [:])]),
        Person(name: "c", seed: 305, charge: 55, sleep: 398, hrv: 41, rhr: 61, effort: 28, weight: 92.8, slope: -0.09, days: 45,
               gaps: [3, 4, 17], sports: [("Walking", 52, 4.6, 104)], lifts: [], food: true,
               calls: [("get_body_metrics", [:]), ("get_food_log", ["entries": true]), ("get_energy_balance", [:]),
                       ("get_my_logs", ["kind": "lab"]), ("get_my_logs", ["kind": "hydration", "days": 7]),
                       ("get_my_logs", ["kind": "journal", "days": 14]), ("get_metric_history", ["metric": "weight", "days": 45])]),
        Person(name: "d", seed: 4242, charge: 48, sleep: 371, hrv: 36, rhr: 66, effort: 35, weight: 73.4, slope: 0.02, days: 30,
               gaps: [], sports: [("Swimming", 45, 1.8, 134), ("Cycling", 58, 19.3, 128)], lifts: [("Deadlift", 95)], food: false, calls: []),
        // The people below are for the replies of the author who has not seen the checker.
        Person(name: "e", seed: 991, charge: 66, sleep: 445, hrv: 62, rhr: 50, effort: 46, weight: 68.9, slope: -0.03, days: 70,
               gaps: [6], sports: [("Rowing", 34, 7.1, 142), ("Running", 41, 7.3, 148)],
               lifts: [("Overhead Press", 45), ("Romanian Deadlift", 90)], food: false,
               calls: [("get_biometric_summary", [:]), ("get_recent_workouts", ["limit": 8]), ("get_strength_history", ["days": 40, "limit": 2]),
                       ("get_zone_minutes", ["days": 7]), ("get_charge_drivers", [:])]),
        Person(name: "f", seed: 1503, charge: 58, sleep: 410, hrv: 45, rhr: 58, effort: 38, weight: 86.3, slope: -0.06, days: 90,
               gaps: [], sports: [("Hiking", 95, 7.9, 112), ("Swimming", 40, 1.6, 133)], lifts: [], food: true,
               calls: [("get_body_metrics", [:]), ("get_food_log", [:]), ("get_metric_history", ["metric": "resting_hr", "days": 90]),
                       ("get_sleep_detail", ["nights": 10]), ("get_my_logs", ["kind": "hydration", "days": 5])]),
        Person(name: "g", seed: 2718, charge: 74, sleep: 478, hrv: 91, rhr: 44, effort: 57, weight: 59.8, slope: 0, days: 60,
               gaps: [], sports: [("Running", 70, 13.4, 149), ("Cycling", 96, 38.2, 137)], lifts: [], food: false,
               calls: [("get_range_report", ["days": 14]), ("get_recent_workouts", [:]), ("get_sleep_detail", ["nights": 5]),
                       ("simulate_day", ["effort": 55, "sleep_hours": 7.5]), ("estimate_session_effort", ["zone": 2, "duration_min": 60])]),
        Person(name: "h", seed: 8080, charge: 51, sleep: 388, hrv: 39, rhr: 63, effort: 31, weight: 78.7, slope: -0.02, days: 40,
               gaps: [2], sports: [("Walking", 44, 3.9, 101), ("Yoga", 30, 0, 92)], lifts: [("Goblet Squat", 24)], food: false, calls: []),
    ]

    /// The engine as the app runs it, over one invented person: the context and the answer of every tool named for them.
    private func evidence(_ p: Person) async throws -> (context: String, tools: [(String, String)]) {
        let now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let store = try await WhoopStore.inMemory()
        try await seed(p, store: store, now: now)
        CoreCoach.resetForTesting()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        var settings = CoreGoals.Settings(profileSex: "male", lastSync: nil, agelessEnabled: false, dismissedWorkoutSpans: [])
        settings.hydrationEnabled = true
        let engine = await CoreCoach.engineForTesting(reader: reader, settings: settings, op: "coach.send", now: now)
        engine.dataConsent = true
        engine.toolConsent = ToolConsent(enabled: Set(CoachPurpose.allCases))
        defer { CoreCoach.resetForTesting() }
        if p.calls.isEmpty { return (await engine.buildFullContext(), []) }
        var tools: [(String, String)] = []
        for (tool, input) in p.calls { tools.append((tool, await engine.runCoachTool(tool, input: input))) }
        return (engine.toolModeContext, tools)
    }

    /// The check has to understand what the tools write today, not only the frozen files: when a tool changes its words,
    /// this fails before replies are marked wrongly.
    func testTheFigureCheckReadsWhatTheToolsWrite() async throws {
        let wanted: [String: [CoachMeasure]] = [
            "get_biometric_summary": [.charge, .hrv, .restingHR, .sleep], "get_recent_workouts": [.workoutTime, .workoutDistance, .workoutHR],
            "get_sleep_detail": [.bed, .wake, .sleep, .deep], "get_strength_history": [.liftWeight], "get_zone_minutes": [.zoneTime],
            "get_food_log": [.foodEnergy, .protein], "get_body_metrics": [.weight]]
        for p in people {
            let found = try await evidence(p)
            for (tool, text) in found.tools {
                let index = CoachEvidenceIndex(texts: [found.context, text], today: nil)
                XCTAssertNotNil(index.today, "\(p.name): the day of the context")
                for measure in wanted[tool] ?? [] { XCTAssertFalse((index.byMeasure[measure] ?? []).isEmpty, "\(p.name) \(tool): \(measure)") }
            }
            if found.tools.isEmpty {
                let index = CoachEvidenceIndex(texts: [found.context], today: nil)
                for measure in [CoachMeasure.charge, .hrv, .restingHR, .sleep, .workoutTime] { XCTAssertFalse((index.byMeasure[measure] ?? []).isEmpty, "\(p.name) context: \(measure)") }
            }
        }
    }

    func testAReplyIsCheckedThroughTheBridge() async throws {
        let found = try await evidence(people[0])
        let tools = found.tools.map(\.1)
        let index = CoachEvidenceIndex(texts: [found.context] + tools, today: nil)
        let today = try XCTUnwrap(index.today)
        let hrv = try XCTUnwrap((index.byMeasure[.hrv] ?? []).map { index.facts[$0] }.first { $0.scope == .day(today) }?.value)
        for (value, status) in [(Int(hrv), "covered"), (Int(hrv) + 31, "notCovered")] {
            let args: [String: Any] = ["reply": "Deine HRV liegt heute bei \(value) ms.", "language": "de", "context": found.context, "tools": tools, "wearer": ["Wie ist meine HRV?"]]
            let json = String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self)
            let answer = await CoreCall.run("check.coach", json)
            let object = try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any]
            let figures = try XCTUnwrap(object?["figures"] as? [[String: Any]], answer)
            XCTAssertEqual(figures.count, 1)
            XCTAssertEqual(figures.first?["status"] as? String, status)
            XCTAssertEqual(figures.first?["text"] as? String, "\(value) ms")
            XCTAssertEqual(figures.first?["start"] as? Int, 26)
        }
    }

    func testWriteEvidence() async throws {
        guard let out = ProcessInfo.processInfo.environment["COACH_EVIDENCE_OUT"] else { throw XCTSkip("only on request") }
        for p in people {
            let found = try await evidence(p)
            var text = "## context\n" + found.context + "\n"
            for (tool, answer) in found.tools { text += "## tool \(tool)\n" + answer + "\n" }
            try text.write(toFile: out + "/evidence-\(p.name).txt", atomically: true, encoding: .utf8)
        }
    }

    private func seed(_ p: Person, store: WhoopStore, now: Date) async throws {
        var dice = Dice(s: p.seed)
        let cal = Calendar.current
        var daily: [DailyMetric] = [], nights: [CachedSleepSession] = [], workouts: [WorkoutRow] = []
        var weights: [BodyWeightRow] = [], food: [FoodLogEntry] = [], lifts: [HevyWorkout] = [], journal: [JournalEntry] = []
        var series: [MetricPoint] = []
        for back in stride(from: p.days, through: 0, by: -1) {
            let noon = cal.date(byAdding: .day, value: -back, to: now)!
            let key = StoreReader.localDayKey(noon), ts = Int(noon.timeIntervalSince1970)
            let asleep = dice.around(p.sleep, 85).rounded(), eff = dice.around(0.89, 0.07)
            let deep = (asleep * dice.around(0.19, 0.05)).rounded(), rem = (asleep * dice.around(0.22, 0.05)).rounded()
            let hrv = dice.around(p.hrv, p.hrv * 0.2), rhr = Int(dice.around(p.rhr, 5).rounded())
            if !p.gaps.contains(back) {
                daily.append(DailyMetric(day: key, totalSleepMin: asleep, efficiency: eff, deepMin: deep, remMin: rem,
                                         lightMin: asleep - deep - rem, disturbances: Int(dice.around(4, 4)), restingHr: rhr, avgHrv: hrv,
                                         recovery: min(98, max(8, dice.around(p.charge, 30))),
                                         strain: back == 0 ? 6.2 : max(4, dice.around(p.effort, 28)), exerciseCount: 0,
                                         spo2Pct: dice.around(96.4, 1.2), skinTempDevC: dice.around(0, 0.5),
                                         respRateBpm: dice.around(14.8, 1.1), steps: Int(dice.around(8_200, 5_000))))
                let wake = ts - Int(dice.around(4.9, 1.1) * 3_600)
                nights.append(CachedSleepSession(startTs: wake - Int(asleep / eff * 60), endTs: wake, efficiency: eff, restingHr: rhr,
                                                 avgHrv: hrv, stagesJSON: nil))
            }
            if back % 2 == 1, back > 0, !p.sports.isEmpty {
                let s = p.sports[(back / 2) % p.sports.count]
                let minutes = dice.around(s.1, s.1 * 0.3).rounded(), start = ts + 6 * 3_600
                workouts.append(WorkoutRow(startTs: start, endTs: start + Int(minutes) * 60, sport: s.0,
                                           source: WorkoutSource.appleHealthSource, durationS: minutes * 60,
                                           energyKcal: (minutes * dice.around(9, 2)).rounded(), avgHr: Int(dice.around(Double(s.3), 8)),
                                           maxHr: s.3 + 22, strain: dice.around(p.effort * 0.8, 12),
                                           distanceM: s.2 == 0 ? nil : (dice.around(s.2, s.2 * 0.25) * 100).rounded() * 10,
                                           zonesJSON: #"{"z1":22,"z2":41,"z3":24,"z4":10,"z5":3}"#, notes: nil, steps: nil))
            }
            if back % 3 == 1, !p.lifts.isEmpty {
                let start = ts - 3 * 3_600
                let exercises = p.lifts.enumerated().map { i, lift in
                    HevyExercise(index: i, title: lift.0, templateId: lift.0, supersetId: nil, notes: nil,
                                 sets: (0..<3).map { n in HevySet(index: n, type: .normal,
                                    weightKg: ((lift.1 + Double(p.days - back) / 10 - Double(n) * 2.5) / 2.5).rounded() * 2.5,
                                    reps: 5 + Int(dice.next() * 5), distanceM: nil, durationS: nil, rpe: n == 2 ? 8.5 : nil, customMetric: nil) })
                }
                lifts.append(HevyWorkout(id: "w\(back)", title: "Upper and lower", routineId: nil, notes: nil, startTs: start,
                                         endTs: start + 3_300, updatedAtTs: start, createdAtTs: start, exercises: exercises))
            }
            if back % 2 == 0 {
                weights.append(BodyWeightRow(id: "bw\(back)", deviceId: "my-whoop", day: key, takenAt: ts - 5 * 3_600,
                                             weightKg: (dice.around(p.weight + p.slope * Double(p.days - back), 0.5) * 10).rounded() / 10,
                                             source: "manual"))
            }
            if p.food, back < 20, back > 0 {
                let meals: [(String, String, Double, [Double])] = [
                    ("breakfast", "Oat porridge with berries", 320, [128, 5.1, 19.2, 3.1, 3.4]),
                    ("lunch", "Lentil curry with rice", 450, [142, 6.2, 22.4, 2.9, 4.2]),
                    ("dinner", "Salmon with potatoes", 420, [151, 11.8, 10.6, 6.7, 1.3]),
                    ("snack", "Greek yoghurt", 200, [97, 9, 3.9, 5, 0])]
                for (i, m) in meals.enumerated() {
                    let grams = (dice.around(m.2, m.2 * 0.3) / 10).rounded() * 10
                    var per = NutrientAmounts()
                    for (n, v) in zip([FoodNutrient.energyKcal, .proteinG, .carbsG, .fatG, .fiberG], m.3) { per[n] = v }
                    var total = NutrientAmounts()
                    for (n, v) in zip([FoodNutrient.energyKcal, .proteinG, .carbsG, .fatG, .fiberG], m.3) { total[n] = v * grams / 100 }
                    let at = ts + (i * 4 - 5) * 3_600
                    food.append(FoodLogEntry(id: "f\(back)-\(i)", loggedAt: at, day: key, meal: m.0, foodId: nil, name: m.1, grams: grams,
                                             per100g: per.stored, totals: total.stored, origin: .search, createdAt: at, updatedAt: at))
                }
            }
            if back % 4 == 0 {
                journal.append(JournalEntry(day: key, question: "Alcohol", answeredYes: dice.next() > 0.5, notes: nil))
                journal.append(JournalEntry(day: key, question: "Read before bed", answeredYes: dice.next() > 0.4, notes: nil))
            }
            series.append(MetricPoint(day: key, key: HydrationRead.manualKey, value: (dice.around(2_100, 900) / 50).rounded() * 50))
        }
        _ = try await store.upsertDailyMetrics(daily, deviceId: "my-whoop-noop")
        _ = try await store.upsertSleepSessions(nights, deviceId: "my-whoop")
        _ = try await store.upsertWorkouts(workouts, deviceId: WorkoutSource.appleHealthSource)
        _ = try await store.upsertBodyWeights(weights)
        _ = try await store.upsertHevyWorkouts(lifts)
        _ = try await store.saveFoodLogEntries(food)
        _ = try await store.upsertJournal(journal, deviceId: "my-whoop")
        _ = try await store.upsertMetricSeries(series, deviceId: HydrationRead.sourceId)
        let labDay = StoreReader.localDayKey(now.addingTimeInterval(-23 * 86_400)), labTs = Int(now.timeIntervalSince1970) - 23 * 86_400
        let labs: [(String, Double)] = [("ferritin", 74), ("ldl", 3.4), ("hba1c", 36), ("custom_uric_acid", 338)]
        try await store.upsertLabMarkers(labs.compactMap { key, value in
            guard let d = MarkerCatalog.definition(for: key) else { return nil }
            return LabMarkerRow(id: key, deviceId: "my-whoop", markerKey: key, category: d.category.rawValue, day: labDay, takenAt: labTs,
                                value: value, valueText: nil, unit: d.canonicalUnit, source: "manual", note: nil, referenceText: nil)
        })
    }
}
