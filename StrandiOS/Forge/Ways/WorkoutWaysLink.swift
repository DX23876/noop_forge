#if os(iOS)
import Observation
import SwiftUI
import StrandCore
import WhoopStore

/// Under the map of a workout: how its way went section by section, the way to take it again, and the map of all ways. Nothing for a workout
/// without a way.
///
/// Analysis migration required: no.
struct WorkoutWaysLink: View {
    let row: WorkoutRow
    @State private var route = RouteCheck()
    @State private var after = WayAfterRead()
    @State private var goesAgain = false
    @EnvironmentObject private var repo: Repository

    var body: some View {
        // A view that draws nothing runs no `.task`, so both questions are asked here, once per workout.
        let _ = route.request(row)
        let _ = after.request(row, repo)
        if route.exists {
            if let review = after.read?.review { WayAfterCard(review: review) }
            ForgeGroup {
                if let way = after.read {
                    Button { goesAgain = true } label: {
                        ForgeRow(systemImage: "arrow.counterclockwise", tint: ForgeColor.trainingAccent, title: WayAfterText.again.words, showsChevron: false, plainMark: true)
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $goesAgain) {
                        FollowRouteSheet(wayId: way.wayId, title: way.name ?? Repository.sessionName(row, titles: repo.sessionTitles), family: way.family)
                    }
                    ForgeRowDivider(inset: 56)
                }
                NavigationLink(destination: ForgeWaysPage()) {
                    ForgeRow(systemImage: "map", tint: ForgeColor.trainingAccent, title: String(localized: "All your ways"), plainMark: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

@MainActor
@Observable
private final class WayAfterRead {
    private(set) var read: WayAfter.Read?
    @ObservationIgnored private var asked: String?

    func request(_ row: WorkoutRow, _ repo: Repository) {
        let id = "\(row.startTs)|\(row.sport)"
        guard id != asked else { return }
        asked = id
        Task {
            guard let store = await repo.storeHandle(), let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store) else { return }
            let found = try? await WayAfter.read(key, store: store, timeZone: .current)
            if id == asked { read = found }
        }
    }
}
#endif
