import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// Laps on a running track, on the page Laps: the lane, the last lap and the last three, the laps with the newest first, and
/// the button that counts one by hand.
///
/// Analysis migration required: no.
struct LiveWorkoutTrackSection: View {
    @FollowsSettings private var followed
    let track: LiveWorkoutExtras.TrackShown
    let isPaused: Bool
    let hasPositions: Bool
    private var extras: LiveWorkoutExtras { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: RunningText.Track.title.words).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                Spacer(minLength: NoopMetrics.space2)
                TrackLaneMenu(lane: track.lane.lane) { extras.changeLane($0) }
            }
            Text(verbatim: RunningText.Track.lane(track.lane).words)
                .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: standing)
                .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
            if let last = track.lastPace {
                HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space4) {
                    figure(String(localized: "Last lap"), RaceUnits.pace(last))
                    if let three = track.threePace { figure(String(localized: "Last three laps"), RaceUnits.pace(three)) }
                    Spacer(minLength: 0)
                }
            }
            Button { extras.tapLap() } label: {
                Label("Lap", systemImage: "flag.fill").font(StrandFont.headline).frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(NoopButtonStyle(.primary, fullWidth: true)).disabled(isPaused)
            ForEach(track.laps.reversed(), id: \.number) { LiveTrackLapRow(lap: $0) }
            HStack {
                if !track.laps.isEmpty { Button("Take back the last lap", systemImage: "arrow.uturn.backward") { extras.undoLap() } }
                Spacer(minLength: 0)
                Button("End track laps") { extras.stopTrack() }
            }
            .font(StrandFont.footnote).frame(minHeight: 44).tint(StrandPalette.trainingTint)
        }
    }

    private var standing: String {
        if !hasPositions { return String(localized: "Without GPS nothing counts by itself. Tap once for each lap.") }
        switch track.state {
        case .waiting: return String(localized: "Waiting for your position at the start line.")
        case .tapOnly: return RunningText.Track.tapOnly.words
        case .counting: return track.laps.isEmpty ? RunningText.Track.how.words : String(localized: "Laps are counted. Tap if one is missing.")
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value).font(StrandFont.number(28)).monospacedDigit().foregroundStyle(StrandPalette.textPrimary)
            Text(verbatim: label).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One lap: "Lap 4: 1:38", its pace, and that it was halved.
struct LiveTrackLapRow: View {
    @FollowsSettings private var followed
    let lap: TrackLaps.Lap

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: RunningText.Track.lap(lap).words).foregroundStyle(StrandPalette.textPrimary)
                Spacer(minLength: NoopMetrics.space2)
                Text(verbatim: RaceUnits.pace(lap.secondsPerKm)).foregroundStyle(StrandPalette.textSecondary)
            }
            .font(StrandFont.subhead).monospacedDigit()
            if lap.how == .halved {
                Text(verbatim: RunningText.Track.halved.words).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, NoopMetrics.space2)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .combine)
    }
}

/// "Lane 3" with the eight lanes behind it.
struct TrackLaneMenu: View {
    let lane: Int
    let choose: (Int) -> Void

    var body: some View {
        Menu {
            ForEach(1...8, id: \.self) { n in
                Button { choose(n) } label: { if n == lane { Label("Lane \(n)", systemImage: "checkmark") } else { Text("Lane \(n)") } }
            }
        } label: {
            Label("Lane \(lane)", systemImage: "chevron.up.chevron.down").font(StrandFont.subhead).frame(minHeight: 44)
        }
        .tint(StrandPalette.trainingTint)
    }
}

/// The laps of a finished workout, as they were stored beside it.
struct WorkoutTrackLapsView: View {
    @FollowsSettings private var followed
    let laps: [StoredWorkoutLap]

    var body: some View {
        if !laps.isEmpty {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Text(verbatim: RunningText.Track.title.words).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                ForEach(laps, id: \.index) { lap in
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: "\(lap.index + 1)").foregroundStyle(StrandPalette.textPrimary)
                        Text(verbatim: IntervalText.lapLine(lap, imperial: RaceUnits.imperial)).foregroundStyle(StrandPalette.textSecondary)
                        Spacer(minLength: NoopMetrics.space2)
                        if lap.meters > 0, lap.seconds > 0 {
                            Text(verbatim: RaceUnits.pace(lap.seconds / lap.meters * 1_000)).foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                    .font(StrandFont.subhead).monospacedDigit()
                    .padding(.vertical, NoopMetrics.space2)
                    .overlay(alignment: .bottom) { Divider() }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
