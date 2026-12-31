import Foundation
import StrandCore
import StrandTraining

/// Every state of the record day, the skill ladders and the quick counter for a photo round, on both phones. Only a start
/// route asks for one (`--demo-recordday`, `--demo-skills`, `--demo-counter`; on Android the extras `demo_recordday`,
/// `demo_skills` and `demo_counter` of the demo build). Nothing of it is stored.
///
/// Analysis migration required: no.
enum RecordDemoStates {
    static func record(_ name: String?, today: String) -> RecordDayAnswer? {
        guard let name else { return nil }
        func ago(_ n: Int) -> String { StudioDay.add(today, -n) }
        let run = RecordGoal.run(meters: 5_000, under: 1_500), bench = "noop:barbell-bench-press"
        func call(_ goal: RecordGoal, best: Double, _ chance: RecordCall.Chance, _ why: [RecordCall.Why], day: String? = nil,
                  _ outcome: RecordCall.Outcome? = nil, _ result: Double? = nil) -> RecordCall {
            RecordCall(day: day ?? today, goal: goal, best: best, bestDay: ago(90), chance: chance, why: why, evidenceDay: ago(4), madeAt: 0,
                       outcome: outcome, result: result)
        }
        let past = [call(.lift(exerciseId: bench, weightKg: 80, reps: 7), best: 6, .good, [.recentSet, .rested], day: ago(33), .reached, 7),
                    call(.run(meters: 1_000, under: 240), best: 243, .even, [.recentRun, .rested], day: ago(70), .close, 241),
                    call(.run(meters: 10_000, under: 3_120), best: 3_150, .good, [.recentRun, .coolAir], day: ago(120), .reached, 3_102),
                    call(.bodyweight(exerciseId: "noop:push-up", reps: 31), best: 30, .even, [.recentSet, .rested], day: ago(160), .notToday, 27)]
        func answer(_ c: RecordCall) -> RecordDayAnswer { .init(day: .call(c), calls: [c] + past) }
        switch name {
        case "run": return answer(call(run, best: 1_507, .good, [.recentRun, .coolAir]))
        case "lift": return answer(call(.lift(exerciseId: bench, weightKg: 82.5, reps: 6), best: 5, .strong, [.recentSet, .freshLegs]))
        case "body": return answer(call(.bodyweight(exerciseId: "noop:pull-up", reps: 9), best: 8, .even, [.recentSet, .rested]))
        case "reached": return answer(call(run, best: 1_507, .good, [.recentRun, .coolAir], .reached, 1_492))
        case "close": return answer(call(run, best: 1_507, .good, [.recentRun, .coolAir], .close, 1_504))
        case "missed": return answer(call(run, best: 1_507, .good, [.recentRun, .coolAir], .notToday, 1_561))
        case "empty": return .init(day: .quiet(.noData), calls: [])
        default: return .init(day: .quiet(RecordDay.Quiet(rawValue: name) ?? .notClose), calls: past)
        }
    }

    static func skills(_ name: String?, today: String) -> [SkillLadders.Progress]? {
        guard let name else { return nil }
        if name == "new" { return SkillLadder.allCases.map { SkillLadders.progress($0, sets: []) } }
        func days(_ id: String, _ reps: Int, _ ago: [Int]) -> [SkillLadders.LoggedSet] {
            ago.flatMap { d in (0..<3).map { _ in SkillLadders.LoggedSet(exerciseId: id, day: StudioDay.add(today, -d), reps: reps) } }
        }
        let sets = days("exdb:0688", 9, [40, 37]) + days("exdb:2300", 10, [20, 16]) + days("exdb:0499", 10, [3])
            + days("exdb:0659", 15, [60, 55]) + days("noop:push-up", 6, [12]) + days("exdb:3132", 12, [9])
        return SkillLadder.allCases.map { l in SkillLadders.progress(l, sets: sets.filter { s in l.steps.contains { $0.holds(s.exerciseId) } }) }
    }

    static func counter(_ name: String?, today: String, now: Int, timeZone: TimeZone = .current) -> RepCounterBook.Board? {
        guard let name else { return nil }
        var taps: [RepCounter.Tap] = [], settings = RepCounterSettings()
        if name != "new" {
            settings = RepCounterSettings(move: .pushUps, amounts: ["pushUps": 20], targets: ["pushUps": 100, "pullUps": 20])
            let reps = name == "met" ? [100, 100, 120, 100, 80, 100, 100] : [60, 100, 100, 120, 40, 100, 100]
            for (ago, n) in reps.enumerated() {
                taps.append(.init(id: "p\(ago)", move: .pushUps, day: StudioDay.add(today, -ago), ts: now - ago * 86_400, reps: n))
            }
            taps.append(.init(id: "u", move: .pullUps, day: today, ts: now - 600, reps: 10))
            taps.append(.init(id: "s", move: .squats, day: StudioDay.add(today, -1), ts: now - 86_400, reps: 40))
        }
        return RepCounterBook.board(taps: taps, workouts: [], settings: settings, today: today, now: now, timeZone: timeZone)
    }
}
