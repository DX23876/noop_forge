import SwiftUI
import StrandDesign

struct LiveWorkoutSectionsPage: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var extras = LiveWorkoutExtras.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                if let workout = model.activeWorkout {
                    if let track = extras.track {
                        LiveWorkoutTrackSection(track: track, isPaused: workout.isPaused, hasPositions: model.activeWorkoutUsesGPS)
                    }
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        WorkoutRecordingSectionsView(timeline: model.workoutRecording,
                            seconds: workout.elapsed(at: context.date), sport: workout.sport, isLive: true)
                    }
                    if extras.track == nil, model.workoutRecording.laps.isEmpty && model.workoutRecording.distanceM == 0 {
                        Text("Mark a lap to compare sections. GPS adds automatic distance splits.")
                            .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                    }
                    // On a track the lap button above counts; two buttons for one thing would leave the laps apart.
                    if extras.track == nil { Button("Mark lap", systemImage: "flag.fill", action: model.markWorkoutLapNow)
                        .font(StrandFont.headline).frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.noopBordered).noopTint(StrandPalette.trainingTint).disabled(workout.isPaused) }
                }
            }
            .screenPadding().padding(.vertical, NoopMetrics.space4)
        }
    }
}
