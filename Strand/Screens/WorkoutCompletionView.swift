import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The finished recording remains visible until its durable save has succeeded.
struct WorkoutCompletionView: View {
    let completion: WorkoutCompletion
    let onDone: () -> Void
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var session: ActiveSessionController
    @AppStorage(UnitPrefs.systemKey) private var units = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceUnits = ""
    /// The shorter workout, once the wearer said that the stop was forgotten: the summary then shows its figures.
    @State private var cut: (row: WorkoutRow, recording: CompletedWorkoutRecording?)?
    /// The laps of the track that lie in the shorter workout.
    @State private var cutLaps: [StoredWorkoutLap] = []
    #if os(iOS)
    @EnvironmentObject private var repo: Repository
    @State private var after: AfterWorkout.Answer?
    @State private var afterRead = false
    /// Nothing is celebrated while the stop may have been forgotten, and nothing before that is known.
    private var celebrates: Bool { afterRead && after?.stop == nil }
    #endif

    private var row: WorkoutRow { cut?.row ?? completion.recording.row }
    /// nil when the shorter workout has no recording of its own.
    private var timeline: WorkoutRecordingTimeline? { cut.map { $0.recording?.timeline } ?? completion.recording.timeline }

    /// What was counted on a running track. A guided workout shows its phases instead.
    private var laps: [TrackLaps.Lap] {
        completion.recording.timeline.guidance == nil ? LiveWorkoutExtras.shared.laps(startTs: completion.recording.row.startTs) : []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                    HStack(alignment: .bottom, spacing: NoopMetrics.space4) {
                        VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                            Text(WorkoutSource.localizedDisplaySport(row.sport))
                                .font(StrandFont.title1).foregroundStyle(StrandPalette.textPrimary)
                            saveStatus
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        #if os(iOS)
                        if celebrates, completion.status == .saved { FigureCompanion(spot: .workout) }
                        #endif
                    }
                    #if os(iOS)
                    if let after { WorkoutAfterCard(row: row, answer: after, changed: { now in Task { await take(now) } }) }
                    #endif
                    takeaway
                    #if os(iOS)
                    MedalLine(row: row, saved: celebrates)
                    RunWalkCheck(row: row, saved: completion.status == .saved)
                    #endif
                    metrics
                    #if os(iOS)
                    if celebrates, after?.bests.isEmpty != false, cut == nil, let personalBest = completion.personalBest { WorkoutPersonalBestView(result: personalBest) }
                    #else
                    if let personalBest = completion.personalBest { WorkoutPersonalBestView(result: personalBest) }
                    #endif
                    if let timeline {
                        WorkoutRecordingSectionsView(timeline: timeline, seconds: row.durationS ?? 0, sport: row.sport)
                    }
                    if cut != nil {
                        WorkoutTrackLapsView(laps: cutLaps)
                    } else if !laps.isEmpty {
                        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                            Text(verbatim: RunningText.Track.title.words).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                            ForEach(laps, id: \.number) { LiveTrackLapRow(lap: $0) }
                        }
                    }
                    zones
                }
                .screenPadding()
                .padding(.vertical, NoopMetrics.space4)
            }
            .background(StrandPalette.surfaceBase)
            .navigationTitle(Text("Workout summary"))
            .toolbar {
                if completion.status == .failed {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { session.minimize() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone).disabled(completion.status != .saved)
                }
            }
        }
        .interactiveDismissDisabled()
        #if os(iOS)
        .task(id: completion.status) {
            guard completion.status == .saved, !afterRead else { return }
            after = await WorkoutAfterCard.read(row, repo: repo)
            afterRead = true
        }
        #endif
    }

    #if os(iOS)
    /// After an answer to the question: the shorter workout with its own recording, then what it brought.
    private func take(_ now: WorkoutRow) async {
        if now != row {
            let recordings = (try? await repo.workoutRecordings(for: now)) ?? []
            cutLaps = await repo.trackLaps(of: recordings, row: now)
            cut = (now, recordings.first)
        }
        after = await WorkoutAfterCard.read(now, repo: repo)
    }
    #endif

    @ViewBuilder
    private var saveStatus: some View {
        switch completion.status {
        case .saving:
            HStack { ProgressView(); Text("Saving recording…") }
                .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
        case .saved:
            Label("Recording saved", systemImage: "checkmark.circle.fill")
                .font(StrandFont.footnote).foregroundStyle(StrandPalette.statusPositive)
        case .failed:
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Label("Not saved yet", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(StrandPalette.statusWarningForeground)
                Text("Your recording is kept on this device. Try saving again.")
                    .foregroundStyle(StrandPalette.textSecondary)
                Button("Try saving again") { app.retryWorkoutCompletion() }
                    .buttonStyle(.noopProminent).noopTint(StrandPalette.trainingTint)
            }
            .font(StrandFont.footnote)
        }
    }

    /// The one sentence on what the recording brought (`SessionTakeawayText`).
    @ViewBuilder
    private var takeaway: some View {
        let seconds = row.durationS ?? 0
        if let timeline, let line = SessionTakeawayText.cardio(sport: row.sport, seconds: seconds,
                                                 zoneSeconds: timeline.zoneSeconds(at: seconds)) {
            Text(line).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var metrics: some View {
        let system = UnitPrefs.resolveDistance(system: UnitSystem(rawValue: units) ?? .metric, override: distanceUnits)
        return VStack(spacing: 0) {
            LiveWorkoutMetricRow(value: ActiveWorkoutClock.clock(Int(row.durationS ?? 0)), unit: "",
                                 caption: String(localized: "Active time"), symbol: "stopwatch")
            if let distance = row.distanceM {
                let parts = LiveWorkoutMetricRow.split(UnitFormatter.distanceFromMeters(distance, system: system))
                LiveWorkoutMetricRow(value: parts.value, unit: parts.unit, caption: String(localized: "Distance"))
                if let duration = row.durationS, duration > 0, distance > 0 {
                    let speed = distance / duration
                    let value = WorkoutCatalog.usesSpeedReadout(for: row.sport)
                        ? (UnitFormatter.speedFromKilometersPerHour(speed * 3.6, system: system) ?? "—")
                        : UnitFormatter.paceFromSecPerKm(1000 / speed, system: system)
                    let motion = LiveWorkoutMetricRow.split(value)
                    LiveWorkoutMetricRow(value: motion.value, unit: motion.unit,
                                         caption: String(localized: "Workout average"))
                }
            }
            if let bpm = row.avgHr {
                LiveWorkoutMetricRow(value: String(bpm), unit: "bpm", caption: String(localized: "Average heart rate"))
            }
        }
    }

    @ViewBuilder
    private var zones: some View {
        let seconds = timeline?.zoneSeconds(at: row.durationS ?? 0) ?? []
        if seconds.count == 5 {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Text("Heart rate zones").font(StrandFont.headline)
                HStack(alignment: .bottom, spacing: NoopMetrics.space2) {
                    ForEach(1...5, id: \.self) { zone in
                        LiveWorkoutZoneBar(number: zone, isCurrent: false, isTarget: false,
                                           seconds: Int(seconds[zone - 1]),
                                           share: seconds[zone - 1] / max(1, seconds.reduce(0, +)))
                    }
                }
            }
        }
    }
}
