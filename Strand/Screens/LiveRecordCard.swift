#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The record attempt on the page of the running workout: warm up, start it with one tap, then ahead or behind an even
/// pace. It guides only; the best time is read from the recorded route once the workout is saved.
struct LiveRecordCard: View {
    @ObservedObject private var store = RecordAttemptStore.shared
    @ObservedObject var recorder: GpsWorkoutRecorder
    let workout: AppModel.ActiveWorkout
    @FollowsSettings("units.distance", "units.system") private var followed

    private var attempt: RecordAttempt? {
        // Never on a treadmill: the record is read from the route, and the card would look for GPS for good.
        guard let a = store.attempt, a.day == Repository.localDayKey(workout.start), workout.sport == "Running" else { return nil }
        return a
    }

    var body: some View {
        if let attempt {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                card(RecordLivePage.make(attempt, distanceM: recorder.distanceM, movingS: workout.elapsed(at: context.date),
                                         miles: RaceUnits.distanceSystem == .imperial))
            }
            .padding(NoopMetrics.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StrandPalette.surfaceRaised, in: .rect(cornerRadius: NoopMetrics.cardRadius))
        }
    }

    private func card(_ p: RecordLivePage) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack(spacing: NoopMetrics.space2) {
                Image(systemName: "flag.checkered").accessibilityHidden(true)
                Text(verbatim: p.goal)
            }
            .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
            Text(verbatim: p.head).font(p.phase == .running ? StrandFont.title2 : StrandFont.headline).monospacedDigit()
                .foregroundStyle(p.tone == "ahead" ? StrandPalette.statusPositive : StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let line = p.line {
                Text(verbatim: line).font(StrandFont.subhead).monospacedDigit().foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if p.phase == .running || p.phase == .gone { way(p) }
            if recorder.state == .denied {
                Text(verbatim: RecordDayText.Live.noRoute.words).font(StrandFont.footnote).foregroundStyle(StrandPalette.statusWarningForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttons(p)
        }
        .onChange(of: p.phase, initial: true) { old, now in
            if old == .running && now == .finished { StrandHaptic.success.play() }
        }
    }

    private func way(_ p: RecordLivePage) -> some View {
        VStack(spacing: NoopMetrics.space2) {
            ProgressView(value: p.share).tint(StrandPalette.trainingTint).accessibilityHidden(true)
            HStack {
                Text(verbatim: p.spent ?? "")
                Spacer(minLength: NoopMetrics.space2)
                if let left = p.left { Text("\(left) to go") }
            }
            .font(StrandFont.footnote).monospacedDigit().foregroundStyle(StrandPalette.textSecondary)
        }
    }

    @ViewBuilder private func buttons(_ p: RecordLivePage) -> some View {
        if p.phase == .warmUp {
            Button { store.begin(distanceM: recorder.distanceM, movingS: workout.elapsed()) } label: {
                Text(verbatim: p.button).font(StrandFont.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.noopProminent).noopTint(StrandPalette.trainingTint)
            .disabled(recorder.state != .recording)
            // Why it cannot be tapped yet: the card with the signal stands further down the page.
            if recorder.state != .recording {
                Label("Finding GPS", systemImage: "location.circle.fill").font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        HStack(spacing: NoopMetrics.space4) {
            if p.phase == .running || p.phase == .gone { Button { store.again() } label: { Text(verbatim: p.button) } }
            Spacer(minLength: 0)
            if p.phase != .finished { Button { store.set(nil) } label: { Text(verbatim: p.stop) } }
        }
        .font(StrandFont.footnote).frame(minHeight: 44).tint(StrandPalette.trainingTint)
    }
}
#endif
