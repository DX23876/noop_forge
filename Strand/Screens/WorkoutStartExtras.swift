import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// What the start panel offers beside the recording: a route to follow, and laps on a running track under "More". Nothing of
/// it shows for a sport it does not fit. A run, a walk and a ride always have the route: without one it leads to planning one.
///
/// Analysis migration required: no.
struct WorkoutStartExtras: View {
    let sport: WorkoutCatalog.Sport
    let gpsEnabled: Bool
    @ObservedObject private var extras = LiveWorkoutExtras.shared
    @State private var showsMore = false
    #if os(iOS)
    @ObservedObject private var ways = FollowableWays.shared
    @State private var picks = false
    #endif

    private var family: PlannedDay.Family { SessionMeasures.family(sport: sport.name) }
    private var runsOutside: Bool { sport.supportsRoute && family == .running }

    var body: some View {
        #if os(iOS)
        if sport.supportsRoute, gpsEnabled, !ways.all.isEmpty || RoutePlan.families.contains(family) { route }
        #endif
        if runsOutside { track }
    }

    #if os(iOS)
    private var route: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Divider()
            Button { picks = true } label: {
                HStack {
                    Label("Route", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill").foregroundStyle(StrandPalette.textPrimary)
                    Spacer(minLength: NoopMetrics.space2)
                    Text(verbatim: extras.pending.follow?.title ?? String(localized: "None")).foregroundStyle(StrandPalette.textSecondary)
                    Image(systemName: "chevron.right").foregroundStyle(StrandPalette.textTertiary).accessibilityHidden(true)
                }
                .font(StrandFont.subhead).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if extras.pending.follow != nil {
                Toggle("The other way round", isOn: Binding(get: { extras.pending.follow?.isReversed ?? false },
                                                            set: { extras.pending.follow?.isReversed = $0 }))
                    .font(StrandFont.subhead).tint(StrandPalette.accent)
                Text(verbatim: RunningText.Follow.safety.words)
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .sheet(isPresented: $picks) { FollowRoutePicker(ways: ways.all, family: family, chosen: extras.pending.follow?.id) { extras.pending.follow = $0 } }
    }
    #endif

    private var track: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Divider()
            DisclosureGroup(isExpanded: $showsMore) {
                VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                    Toggle("On a running track", isOn: Binding(get: { extras.pending.lane != nil }, set: { extras.pending.lane = $0 ? 1 : nil }))
                        .font(StrandFont.subhead).tint(StrandPalette.accent)
                    if let lane = extras.pending.lane {
                        TrackLaneMenu(lane: lane) { extras.pending.lane = $0 }
                        Text(verbatim: "\(RunningText.Track.lane(TrackLane(lane: lane)).words) \(RunningText.Track.how.words)")
                            .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, NoopMetrics.space2)
            } label: {
                Text("More").font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary).frame(minHeight: 44)
            }
            .tint(StrandPalette.accent)
        }
    }
}

#if os(iOS)
/// The ways that can be followed: the routes the wearer planned, those they took and the courses of their races. Read when a start panel opens.
@MainActor
final class FollowableWays: ObservableObject {
    static let shared = FollowableWays()
    struct Way: Identifiable, Equatable {
        var id: String
        var title: String
        var detail: String
        var line: [RouteFix]
        var follow: LiveWorkoutExtras.Follow { .init(id: id, title: title, line: RouteMatch.encode(line)) }
    }
    @Published private(set) var all: [Way] = []

    /// The routes of this sport first.
    func read(_ repo: Repository, sport: String) async {
        guard let store = await repo.storeHandle(),
              let page = try? await OwnRouteBook.page(store: store, now: WaysClock.now, timeZone: .current) else { return }
        let family = SessionMeasures.family(sport: sport)
        let routes = page.routes.filter { $0.family == family } + page.routes.filter { $0.family != family }
        let found = page.courses.map(ShownWay.init).map { Way(id: $0.id, title: $0.title, detail: $0.facts.first?.value ?? "", line: $0.line) }
        let ready = page.planned.filter(\.canBeFollowed)
        let planned = (ready.filter { $0.family == family } + ready.filter { $0.family != family }).map { ShownWay($0) }
            .map { Way(id: $0.id, title: $0.title, detail: $0.summary, line: $0.line) }
        let next = planned + routes.map(ShownWay.init).map { Way(id: $0.id, title: $0.title, detail: $0.taken ?? $0.summary, line: $0.line) } + found
        if next != all { all = next }
    }
}

/// Which route: none, a new one, or one of the wearer's own with its shape.
struct FollowRoutePicker: View {
    let ways: [FollowableWays.Way]
    let family: PlannedDay.Family
    let chosen: String?
    let choose: (LiveWorkoutExtras.Follow?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                row(title: String(localized: "None"), detail: nil, line: nil, isChosen: chosen == nil) { choose(nil) }
                if RoutePlan.families.contains(family) {
                    NavigationLink { planner } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(AppPages.title(.planRoute), systemImage: "plus").font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                            if ways.isEmpty {
                                Text("Set points on the map and follow the line in this workout.").font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                }
                ForEach(ways) { way in
                    row(title: way.title, detail: way.detail, line: way.line, isChosen: chosen == way.id) { choose(way.follow) }
                }
            }
            .forgeListBackground()
            .navigationTitle("Route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    /// A start panel stands in sheets that do not hand the repository on.
    @ViewBuilder private var planner: some View {
        if let repo = AppModel.shared?.repo { PlanRoutePage(family: family, onSaved: take).environmentObject(repo) }
    }

    /// A route planned from here is the one to follow.
    private func take(_ route: PlannedRoute) {
        if let repo = AppModel.shared?.repo { Task { await FollowableWays.shared.read(repo, sport: family.rawValue) } }
        let entry = PlannedRouteBook.Entry(route)
        guard entry.canBeFollowed else { return }
        let way = ShownWay(entry)
        choose(LiveWorkoutExtras.Follow(id: way.id, title: way.title, line: RouteMatch.encode(way.line)))
        // The planner closes itself; the list behind it has done its part.
        dismiss()
    }

    private func row(title: String, detail: String?, line: [RouteFix]?, isChosen: Bool, run: @escaping () -> Void) -> some View {
        Button { run(); dismiss() } label: {
            HStack(spacing: NoopMetrics.space3) {
                if let line { WayShape(line: line).frame(width: 44, height: 44).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                    if let detail, !detail.isEmpty { Text(verbatim: detail).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary) }
                }
                Spacer(minLength: 0)
                if isChosen { Image(systemName: "checkmark").foregroundStyle(StrandPalette.accent).accessibilityHidden(true) }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
#endif
