#if os(iOS)
import SwiftUI
import StrandTraining

/// The exercise library as a page of the Training tab. The names stand as soon as they are read; the wearer's own
/// records follow, because resolving every session takes longer.
struct ForgeExercisesPage: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
    @StateObject private var hub = TrainingHubModel()

    var body: some View {
        TrainingExerciseLibraryView(
            exercises: hub.exercises,
            performance: hub.performanceHistory,
            isPage: true,
            onAddToWorkout: session.strength.map { strength in { strength.addExercise($0) } },
            onSave: { exercise in Task { await hub.saveExercise(exercise, repo: repo) } })
            .overlay { if hub.exercises.isEmpty, !hub.loaded { ProgressView() } }
            .task { if !hub.loaded { await hub.load(repo: repo) } }
    }
}
#endif
