#if os(iOS)
import Observation
import SwiftUI
import StrandCore
import WhoopStore

/// The one best time a workout holds, and the way to make a stretch of a part of it. Nothing for a workout without a timed way, and
/// no best time while there is nothing to compare it with.
///
/// Analysis migration required: no.
struct WorkoutBestTimesLine: View {
    let row: WorkoutRow
    @State private var read = SessionBestsRead()
    @EnvironmentObject private var repo: Repository

    var body: some View {
        // A view that draws nothing runs no `.task`, so the question is asked here, once per workout.
        let _ = read.request(row, repo)
        if read.isTimed {
            ForgeGroup {
                if let headline = read.headline {
                    NavigationLink(destination: ForgeSpeedPage()) {
                        ForgeRow(systemImage: "stopwatch", tint: ForgeColor.trainingAccent, title: headline, plainMark: true)
                    }
                    .buttonStyle(.plain)
                    ForgeRowDivider(inset: 56)
                }
                NavigationLink(destination: MarkStretchPage(row: row)) {
                    ForgeRow(systemImage: "point.topleft.down.to.point.bottomright.curvepath", tint: ForgeColor.trainingAccent, title: String(localized: "Make a stretch"),
                             plainMark: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

@MainActor
@Observable
private final class SessionBestsRead {
    private(set) var headline: String?
    /// The way has times over at least the shortest distance.
    private(set) var isTimed = false
    @ObservationIgnored private var asked: String?

    func request(_ row: WorkoutRow, _ repo: Repository) {
        let id = "\(row.startTs)|\(row.sport)"
        guard id != asked else { return }
        asked = id
        Task {
            guard let store = await repo.storeHandle(), let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store),
                  let bests = try? await RouteBook.bests(in: key, store: store, timeZone: .current), id == asked else { return }
            isTimed = !bests.isEmpty
            headline = RouteBook.headline(bests).flatMap { RouteText.headline($0, distance: RouteText.distance($0.mark.distanceM).words)?.words }
        }
    }
}
#endif
