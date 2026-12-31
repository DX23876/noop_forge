import Foundation
import StrandTraining
import WhoopStore

/// The sets the wearer logged, whichever app they came from, as one flat list: what the record day, the skill ladders and the
/// quick counter read. Warm-ups are left out. An imported workout that lies over one of Forge's own is a copy of it.
///
/// Analysis migration required: no. Read only.
public struct LoggedReps: Equatable, Sendable {
    /// The catalogue entry as it was logged, and the one its history is joined under (`ExerciseIdentity`).
    public var exerciseId: String
    public var shownId: String
    public var startTs: Int
    public var endTs: Int
    public var weightKg: Double?
    public var reps: Int
    /// Repetitions left at the end, when the set was rated.
    public var left: Double?

    /// The entry a rule knows, of the two this set stands for.
    public func id(where holds: (String) -> Bool) -> String? {
        holds(exerciseId) ? exerciseId : (holds(shownId) ? shownId : nil)
    }

    public static func read(_ store: WhoopStore, from: Int, to: Int) async -> [LoggedReps] {
        let native = (try? await store.nativeWorkouts(from: from, to: to)) ?? []
        let imported = ((try? await store.strengthWorkouts(from: from, to: to)) ?? []).filter { h in
            !native.contains { $0.startedAt < h.endTs && h.startTs < $0.endedAt }
        }
        guard !native.isEmpty || !imported.isEmpty else { return [] }
        return flatten(native: native, imported: imported, exercises: (try? await store.trainingExercises()) ?? [])
    }

    static func flatten(native: [NativeWorkout], imported: [HevyWorkout], exercises: [TrainingExercise]) -> [LoggedReps] {
        let shown = NativeTrainingProjection.representatives(exercises)
        var out: [LoggedReps] = []
        for w in native {
            for e in w.exercises {
                for s in e.sets where s.isCompleted && s.phase == .work {
                    let sides = [s.leftReps, s.rightReps].compactMap { $0 }.min()
                    guard let reps = s.reps ?? sides, reps > 0 else { continue }
                    let left = s.effort.map { $0.scale == .rir ? $0.value : 10 - $0.value }
                    out.append(LoggedReps(exerciseId: e.exerciseId, shownId: shown[e.exerciseId] ?? e.exerciseId, startTs: w.startedAt, endTs: w.endedAt,
                                          weightKg: s.weightKg, reps: reps, left: left))
                }
            }
        }
        guard !imported.isEmpty else { return out }
        var byAnatomy: [String: String] = [:]
        for e in exercises {
            if let key = ExerciseIdentity.historyKey(e), let id = shown[e.id] { byAnatomy[key] = id }
        }
        for w in imported {
            for e in w.exercises {
                // Another app's name leads to our exercise through the reviewed anatomy, or to nothing.
                let own = ExerciseAnatomyCatalog.resolve(title: e.title).flatMap { byAnatomy["anatomy:" + $0.id] }
                guard let id = own ?? e.templateId else { continue }
                for s in e.workingSets {
                    guard let reps = s.reps, reps > 0 else { continue }
                    out.append(LoggedReps(exerciseId: id, shownId: id, startTs: w.startTs, endTs: w.endTs, weightKg: s.weightKg, reps: reps,
                                          left: s.rpe.map { 10 - $0 }))
                }
            }
        }
        return out
    }
}
