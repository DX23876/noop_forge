import Foundation
import StrandTraining

/// An exercise's name in the app's language (round-2 plan A.8): the `ExerciseNames` table holds the names the planner
/// reaches, keyed `exercise.<id>.title`; every other exercise keeps its catalogue title. The stored title never changes.
enum ExerciseNameText {
    static func title(id: String, fallback: String) -> String {
        #if os(Android) || os(Linux)
        // Android ships the `ExerciseNames` catalogue in the core's language table (`buildCoreLocalization`).
        CoreLocalization.lookup("exercise.\(id).title") ?? fallback
        #else
        Bundle.main.localizedString(forKey: "exercise.\(id).title", value: fallback, table: "ExerciseNames")
        #endif
    }

    static func title(_ exercise: TrainingExercise) -> String { title(id: exercise.id, fallback: exercise.title) }
}
