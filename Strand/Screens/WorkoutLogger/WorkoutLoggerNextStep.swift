import StrandDesign
import StrandTraining
import SwiftUI

/// The bottom edge of the logger beside the rest dock: the way back after an exercise was removed or cut short,
/// and the way out once the last set is ticked.
struct WorkoutUndoBar: View {
    let removed: WorkoutRemoval
    let undo: () -> Void

    var body: some View {
        HStack(spacing: NoopMetrics.space3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(removed.title).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary).lineLimit(1)
                Text(removed.wasSkipped ? "Skipped" : "Removed").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
            Spacer(minLength: 0)
            Button("Undo", action: undo).buttonStyle(.noopBordered).noopTint(StrandPalette.trainingTint)
        }
        .workoutBottomBar()
        .accessibilityElement(children: .contain)
    }
}

/// "That was the last set." with Finish under the thumb, instead of a button at the end of a long list.
struct WorkoutFinishBar: View {
    let finish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            Text(WorkoutDetailText.allDone).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
            NoopButton(LocalizedStringKey(WorkoutDetailText.finish), systemImage: "checkmark", kind: .primary, fullWidth: true, action: finish)
        }
        .workoutBottomBar()
    }
}

/// An exercise that was just taken out of the session, with what brings it back.
struct WorkoutRemoval: Equatable {
    let title: String
    let wasSkipped: Bool
    let point: WorkoutUndo
}

private extension View {
    func workoutBottomBar() -> some View {
        padding(NoopMetrics.space3)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous).noopRestingRim())
            .padding(.horizontal, NoopMetrics.screenPadding)
            .padding(.bottom, NoopMetrics.space2)
    }
}
