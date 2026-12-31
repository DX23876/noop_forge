import SwiftUI
import StrandDesign
import StrandCore

/// A workout that waits for the double tap (`StrapWorkoutControl.ready`): the phone can go into the pocket, GPS already
/// runs, and the tap starts the clock. Shown in the place of the live workout, which takes over at the start.
struct WorkoutStartReadyView: View {
    @ObservedObject private var strap = StrapWorkoutControl.shared
    @EnvironmentObject private var app: AppModel

    var body: some View {
        if let ready = strap.ready {
            VStack(spacing: NoopMetrics.space4) {
                Spacer(minLength: 0)
                WorkoutTypeIcon(workoutType: ready.sport.name, size: 44, weight: .semibold, color: StrandPalette.trainingTint)
                    .frame(width: 88, height: 88)
                    .background(StrandPalette.trainingTint.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                Text("Ready: \(ready.sport.displayName)")
                    .font(StrandFont.title2)
                    .foregroundStyle(StrandPalette.textPrimary)
                Text("Double-tap your strap to start. You can lock the phone and put it away.")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textSecondary)
                if ready.settings.gpsEnabled { WorkoutReadyGPSLine(recorder: app.gpsRecorder) }
                Text("Waits until \(ready.endsAt.formatted(date: .omitted, time: .shortened)).")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                Spacer(minLength: 0)
                Button(action: strap.startReady) {
                    Label("Start now", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(NoopButtonStyle(.primary, fullWidth: true))
                Button("Cancel", role: .cancel, action: strap.endReady)
                    .buttonStyle(NoopButtonStyle(.secondary, fullWidth: true))
            }
            .multilineTextAlignment(.center)
            .padding(NoopMetrics.space5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
        }
    }
}

/// Whether the route can begin at once. A leaf of its own: positions arrive about once a second.
private struct WorkoutReadyGPSLine: View {
    @ObservedObject var recorder: GpsWorkoutRecorder

    var body: some View {
        Group {
            switch recorder.state {
            case .denied, .unavailable:
                Label("The workout will be saved without a route.", systemImage: "location.slash.fill")
                    .foregroundStyle(StrandPalette.statusWarningForeground)
            case .requestingPermission:
                Label("Grant access to record this route.", systemImage: "location.circle")
                    .foregroundStyle(StrandPalette.trainingTint)
            default:
                if recorder.standByHasFix {
                    Label("GPS is ready", systemImage: "location.fill").foregroundStyle(StrandPalette.statusPositive)
                } else {
                    Label("Finding GPS", systemImage: "location.circle.fill").foregroundStyle(StrandPalette.trainingTint)
                }
            }
        }
        .font(StrandFont.footnote)
    }
}

/// "Start with a double tap" under the start button, only for someone who gave the double tap this job and never for
/// strength, whose logger has a double tap of its own.
struct WorkoutStartReadyButton: View {
    let sport: WorkoutCatalog.Sport
    let action: () -> Void
    @AppStorage(StrapWorkoutControl.actionKey) private var doubleTap = MacActionKind.none.rawValue

    var body: some View {
        if doubleTap == MacActionKind.workout.rawValue, !WorkoutCatalog.isStrength(sport.name) {
            Button(action: action) {
                Label("Start with a double tap", systemImage: "hand.tap.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(NoopButtonStyle(.secondary, fullWidth: true))
            .accessibilityHint(Text("Opens a page that waits for the double tap, with GPS already running."))
        }
    }
}
