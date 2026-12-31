#if os(iOS)
import MapKit
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The route that is followed, on the page Metrics: the map with the wearer on it, one line that says where they stand, and
/// what to do about it. Nothing on it changes the recording.
///
/// Analysis migration required: no.
struct LiveWorkoutFollowCard: View {
    @FollowsSettings private var followed
    @ObservedObject private var extras = LiveWorkoutExtras.shared
    @ObservedObject var recorder: GpsWorkoutRecorder
    @Environment(\.openURL) private var openURL
    @State private var showsAll = false
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        if let f = extras.follow {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                status(f)
                if let next = f.next { turn(next) }
                if let race = f.race { self.race(race) }
                LiveFollowMap(follow: f, showsAll: showsAll)
                HStack {
                    Button { showsAll.toggle() } label: { Text(showsAll ? "Show me close up" : "Show the whole route") }
                    Spacer(minLength: NoopMetrics.space2)
                    Button("Stop following") { extras.stopFollowing() }
                }
                .font(StrandFont.footnote).frame(minHeight: 44).tint(StrandPalette.trainingTint)
                if f.state != .finished, f.state != .toStart { LiveWaysBack() }
                Text(verbatim: RunningText.Follow.safety.words)
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
                isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }

    private func turn(_ next: RouteTurnCaller.Call) -> some View {
        HStack(spacing: NoopMetrics.space3) {
            Image(systemName: LiveFollowText.symbol(next.turn.kind)).font(StrandFont.headline).foregroundStyle(StrandPalette.trainingTint)
                .frame(width: 28).accessibilityHidden(true)
            Text(verbatim: RunningText.Follow.turn(next.turn.kind).words).foregroundStyle(StrandPalette.textPrimary)
            Spacer(minLength: NoopMetrics.space2)
            Text(verbatim: LiveFollowText.far(next)).monospacedDigit().foregroundStyle(StrandPalette.textPrimary)
        }
        .font(StrandFont.headline)
        .accessibilityElement(children: .combine)
    }

    private func race(_ text: String) -> some View {
        HStack(spacing: NoopMetrics.space3) {
            Image(systemName: "stopwatch").foregroundStyle(StrandPalette.trainingTint).frame(width: 28).accessibilityHidden(true)
            Text(verbatim: text).monospacedDigit().foregroundStyle(StrandPalette.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .font(StrandFont.subhead)
        .accessibilityElement(children: .combine)
    }

    private func status(_ f: LiveWorkoutExtras.FollowShown) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Text(verbatim: f.title).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space2) {
                if let turn = f.turn {
                    Image(systemName: "arrow.up").rotationEffect(.degrees(turn)).accessibilityHidden(true)
                }
                Text(verbatim: f.text)
                Spacer(minLength: NoopMetrics.space2)
                Text(verbatim: LiveFollowText.where_(f) ?? (f.state == .finished ? "" : String(localized: "\(RaceUnits.distance(f.leftM)) to go")))
                    .monospacedDigit().foregroundStyle(StrandPalette.textSecondary)
            }
            .font(StrandFont.headline)
            .foregroundStyle(f.state == .off || f.state == .wrongWay ? StrandPalette.statusWarningForeground : StrandPalette.textPrimary)
            .accessibilityElement(children: .combine)
            if recorder.state == .denied {
                note(Text("Following needs your location."))
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    .font(StrandFont.footnote.weight(.semibold)).frame(minHeight: 44).tint(StrandPalette.trainingTint)
            } else {
                if f.state == .noSignal { note(Text("The workout goes on. Look at the map or the signs until the position is back.")) }
                if f.isRough { note(Text("The position is only rough right now. The arrow can be wrong.")) }
                if isLowPower { note(Text("Low Power Mode is on. Your position can come late, so a wrong turn may be noticed late.")) }
            }
            if f.state == .wrongWay, var turned = extras.followed {
                Button("Follow it in this direction") {
                    turned.isReversed.toggle()
                    extras.startFollowing(turned)
                }
                .font(StrandFont.footnote.weight(.semibold)).frame(minHeight: 44).tint(StrandPalette.trainingTint)
            }
        }
    }

    private func note(_ text: Text) -> some View {
        text.font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// The way back to the start before the end, asked for with one tap: each choice with its length, or that going on is shorter.
private struct LiveWaysBack: View {
    @State private var isAsking = false
    @State private var shows = false
    /// nil while no position is known.
    @State private var answer: RouteReturn.Answer?

    var body: some View {
        Button {
            guard !isAsking else { return }
            isAsking = true
            Task {
                answer = await LiveWorkoutExtras.shared.waysBack()
                isAsking = false
                shows = true
            }
        } label: {
            HStack(spacing: NoopMetrics.space2) {
                Label("Back to the start", systemImage: "arrow.uturn.backward")
                if isAsking { ProgressView().controlSize(.small) }
            }
        }
        .font(StrandFont.footnote).frame(minHeight: 44).tint(StrandPalette.trainingTint)
        .confirmationDialog("Back to the start", isPresented: $shows, titleVisibility: .visible) {
            ForEach(answer?.ways ?? [], id: \.kind) { way in
                Button { LiveWorkoutExtras.shared.goBack(way) } label: {
                    Text(verbatim: "\(RunningText.Follow.back(way.kind).words) · \(RaceUnits.distance(way.meters))")
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let answer {
                if let nothing = answer.nothing { Text(verbatim: RunningText.Follow.noWayBack(nothing).words) }
            } else {
                Text("No position right now")
            }
        }
    }
}

/// The route and the wearer on it. Close up it moves along with them.
private struct LiveFollowMap: View {
    let follow: LiveWorkoutExtras.FollowShown
    let showsAll: Bool
    @State private var camera = MapCameraPosition.automatic
    @State private var center: RouteFix?

    var body: some View {
        Map(position: $camera) {
            MapPolyline(coordinates: follow.line.map(\.coordinate)).stroke(StrandPalette.trainingTint, lineWidth: 5)
            if let start = follow.line.first { Marker("Start", systemImage: "flag.fill", coordinate: start.coordinate) }
            if let here = follow.here {
                Annotation(coordinate: here.coordinate) {
                    Circle().fill(StrandPalette.statusPositive).frame(width: 16, height: 16)
                        .overlay(Circle().stroke(StrandPalette.surfaceBase, lineWidth: 3))
                } label: { Text("You") }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Map of the route: \(follow.title)"))
        .onAppear { move() }
        .onChange(of: follow.here) { _, _ in move() }
        .onChange(of: showsAll) { _, _ in center = nil; move() }
    }

    private func move() {
        guard !showsAll, let here = follow.here else {
            if center != nil || showsAll { camera = .automatic; center = nil }
            return
        }
        // Not for every step: only once the wearer has left the middle of the picture.
        if let center, abs(center.lat - here.lat) < 0.0006, abs(center.lon - here.lon) < 0.0008 { return }
        center = here
        camera = .region(MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 600, longitudinalMeters: 600))
    }
}
#endif
