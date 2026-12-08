import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

/// Feeds `LighterWeekOffer` from the logged history, the same way on both platforms: the plan's main lifts, each
/// read under every catalogue id that is the same exercise (`ExerciseIdentity`), one best estimate per day.
///
/// Analysis migration required: no. Read on demand, nothing stored.
public enum LighterWeekReading {

    public static func offer(program: TrainingProgram, routines: [TrainingRoutine], library: [TrainingExercise],
                             workouts: [HevyWorkout], templates: [String: HevyExerciseTemplate],
                             dietPlanJSON: String?, today: String, tzOffsetSeconds: Int) -> LighterWeekOffer.Offer? {
        guard LighterWeekOffer.applies(to: program, today: today) else { return nil }
        let lifts = LighterWeekOffer.mainLifts(of: program, routines: routines).map { id in
            (id: id, sessions: sessions(of: id, library: library, workouts: workouts, templates: templates,
                                        tzOffsetSeconds: tzOffsetSeconds))
        }
        return LighterWeekOffer.evaluate(lifts: lifts, today: today, dieting: dieting(dietPlanJSON),
                                         answeredThrough: program.targets.lighterWeekAnsweredThrough)
    }

    /// A diet that takes weight off is the one in which falling numbers are expected.
    public static func dieting(_ dietPlanJSON: String?) -> Bool {
        DietPlan.decode(dietPlanJSON)?.goal == .lose
    }

    static func sessions(of id: String, library: [TrainingExercise], workouts: [HevyWorkout],
                         templates: [String: HevyExerciseTemplate],
                         tzOffsetSeconds: Int) -> [LighterWeekOffer.Session] {
        var best: [String: Double] = [:]
        for sibling in ExerciseIdentity.siblings(of: id, in: library) {
            for point in StrengthSession.exerciseHistory(templateId: sibling, workouts: workouts, templates: templates,
                                                         tzOffsetSeconds: tzOffsetSeconds) {
                guard let e1rm = point.bestE1RMKg else { continue }
                best[point.day] = max(best[point.day] ?? 0, e1rm)
            }
        }
        return best.map { LighterWeekOffer.Session(day: $0.key, e1rmKg: $0.value) }.sorted { $0.day < $1.day }
    }

    /// The plan after the wearer answered the offer: a yes starts the lighter week today, either answer holds the
    /// offer back until a newer session.
    public static func answered(_ program: TrainingProgram, throughDay: String, take: Bool,
                                today: String) -> TrainingProgram {
        var changed = program
        changed.targets.lighterWeekAnsweredThrough = throughDay
        if take { changed.targets.lighterWeekFrom = today }
        return changed
    }
}
