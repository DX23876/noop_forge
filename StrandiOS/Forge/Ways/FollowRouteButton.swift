#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// "Follow" on the page of a way: which sport, which direction, then the workout starts with the way on its map. With a
/// workout running that records its route, that one follows it.
///
/// Analysis migration required: no.
struct FollowRouteButton: View {
    /// `session:<device|start|sport>`, `course:<id>`, `plan:<id>` or `line:<polyline>`.
    let wayId: String
    let title: String
    /// The sport the way is meant for, where that is known.
    var family: PlannedDay.Family?
    @State private var isOpen = false

    var body: some View {
        ForgeCardButtons(first: String(localized: "Follow this route"), tint: ForgeColor.trainingAccent) { isOpen = true }
            .sheet(isPresented: $isOpen) { FollowRouteSheet(wayId: wayId, title: title, family: family) }
    }
}

private struct FollowRouteSheet: View {
    let wayId: String
    let title: String
    let family: PlannedDay.Family?
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
    @Environment(\.dismiss) private var dismiss
    @State private var line: [RouteFix]?
    /// What may be stored of it with the workout, where that is less.
    @State private var keptLine: [RouteFix]?
    @State private var failed = false
    @State private var isReversed = false
    @State private var sport = "Running"
    private static let sports = ["Running", "Walking", "Hiking", "Cycling"]

    private var isRunningOutside: Bool { app.activeWorkout != nil && app.activeWorkoutUsesGPS }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let line {
                        ForgeWayMap(ways: [.init(id: wayId, lines: [line.map(\.coordinate)])], height: 220, spoken: String(localized: "Map of the route: \(title)"))
                        ForgeGroup {
                            if !isRunningOutside {
                                HStack {
                                    Text("Sport").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                                    Spacer(minLength: 8)
                                    Picker("Sport", selection: $sport) {
                                        ForEach(Self.sports, id: \.self) { Text(verbatim: WorkoutCatalog.sport(named: $0)?.displayName ?? $0).tag($0) }
                                    }
                                    .labelsHidden().tint(ForgeColor.trainingAccent)
                                }
                                .padding(.horizontal, 16).frame(minHeight: 48)
                                ForgeRowDivider(inset: 16)
                            }
                            ForgeToggleRow(title: "The other way round", isOn: $isReversed).padding(.horizontal, 16)
                        }
                        Text(verbatim: RunningText.Follow.safety.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForgeCardButtons(first: isRunningOutside ? String(localized: "Follow in the running workout") : String(localized: "Start"),
                                         tint: ForgeColor.trainingAccent) { start(line) }
                    } else if failed {
                        ForgeStateLine(.failed { failed = false; Task { await read() } })
                    } else {
                        ForgeStateLine(.loading(lines: 4))
                    }
                }
                .padding(16)
            }
            .background(ForgeBackground(tab: .training))
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task { await read() }
        }
        .presentationDetents([.large])
    }

    private func read() async {
        // Only before anything was chosen here.
        if line == nil, let index = RoutePlan.families.firstIndex(where: { $0 == family }) { sport = Self.sports[index] }
        if let polyline = tail(.line) { line = RouteMatch.decode(polyline); failed = line == nil; return }
        guard let store = await repo.storeHandle() else { failed = true; return }
        if let id = tail(.plan) {
            guard let stored = try? await PlannedRouteBook.route(id, store: store) else { failed = true; return }
            take(stored)
            guard stored.plan.isBare else { return }
            var whole = stored
            whole.plan = await AppleWays.shared.completing(stored.plan)
            if !Task.isCancelled { take(whole) }
            return
        }
        var route: RouteToFollow?
        if let id = tail(.course) { route = await RunningBook.route(course: id, store: store) }
        if let id = tail(.session) {
            let p = id.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            if p.count == 3, let start = Int(p[1]) {
                route = await RunningBook.route(session: WorkoutKey(deviceId: p[0], startTs: start, sport: p[2]), store: store, timeZone: .current)
                if Self.sports.contains(p[2]) { sport = p[2] }
            }
        }
        line = route?.fixes
        failed = line == nil
    }

    private func take(_ planned: PlannedRoute) {
        let entry = PlannedRouteBook.Entry(planned)
        line = entry.line
        keptLine = entry.usesApple ? entry.keptLine : nil
    }

    /// The forms a way id can take (ids, never shown).
    private enum WayKind: String { case line, course, session, plan }
    private func tail(_ kind: WayKind) -> String? {
        let prefix = kind.rawValue + String(Character(UnicodeScalar(58)))
        return wayId.hasPrefix(prefix) ? String(wayId.dropFirst(prefix.count)) : nil
    }

    private func start(_ line: [RouteFix]) {
        let follow = LiveWorkoutExtras.Follow(id: wayId, title: title, line: RouteMatch.encode(keptLine ?? line), isReversed: isReversed,
                                              found: keptLine == nil ? nil : RouteMatch.encode(line))
        dismiss()
        if isRunningOutside {
            LiveWorkoutExtras.shared.startFollowing(follow)
            session.isPresented = true
            return
        }
        let settings = WorkoutCatalog.sport(named: sport).map { WorkoutStartSettings.remembered(for: $0) }
        LiveWorkoutExtras.shared.arm(.init(follow: follow), sport: sport)
        session.requestCardio(sport: sport, targetZone: settings?.targetZone, gpsEnabled: true, closingSheet: true)
    }
}
#endif
