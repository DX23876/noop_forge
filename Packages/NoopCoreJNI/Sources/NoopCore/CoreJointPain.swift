import Foundation
import StrandTraining
import WhoopStore

/// `training.jointPain`: "this joint hurts" for Android, the iPhone's `reportJointPain` in the core (Q24, Q73). It
/// records the report, keeps the reported exercise out of the swaps for two weeks and says when the same exercise
/// hurt twice in two weeks; Android stores the returned `reports` under `ExerciseSwap.settingsKey`.
enum CoreJointPain {
    struct Output: Encodable {
        var reports: String
        var title: String
        var suggestions: [[String]]
        var library: String, keep: String
    }

    static func report(store: WhoopStore, exerciseId: String, reports: String?, equipment: [String], today: String) async -> Output {
        let updated = ExerciseSwap.report(exerciseId, on: today, to: ExerciseSwap.decode(reports))
        let library = (try? await store.trainingExercises()) ?? []
        let suggestions = library.first { $0.id == exerciseId }.map {
            ExerciseSwap.suggestions(for: $0, library: library, equipment: Set(equipment.map { $0.lowercased() }),
                                     held: ExerciseSwap.held(updated, today: today))
        } ?? []
        return Output(reports: ExerciseSwap.encode(updated),
                      title: ExerciseSwap.recurring(exerciseId, in: updated, today: today) ? JointPainText.recurring
                                                                                            : JointPainText.offer,
                      suggestions: suggestions.map { [$0.id, $0.title] },
                      library: JointPainText.library, keep: JointPainText.keep)
    }
}
