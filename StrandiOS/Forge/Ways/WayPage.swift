#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// One way: the map, its figures, what to look out for, and what can be done with it.
struct WayPage: View {
    let way: ShownWay
    @State private var shares = false
    @State private var pacing: RoutePacing?
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgePlainPage(title: way.title, tab: .training) {
            ForgeWayMap(ways: [.init(id: way.id, lines: [way.line.map(\.coordinate)])], height: 320, credit: way.credit, spoken: spoken)
            if way.canBeFollowed { FollowRouteButton(wayId: way.id, title: way.title, family: way.family) }
            if !way.notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(way.notes, id: \.self) { note in
                        Text(verbatim: note).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForgeGroup {
                ForEach(facts) { fact in
                    if fact.id != facts.first?.id { ForgeRowDivider(inset: 16) }
                    WayFactRow(fact: fact)
                }
            }
            if let pacing { WayPaceCard(pacing: pacing, family: way.family, title: way.title) }
            ForgeGroup {
                if let workout = way.workout {
                    NavigationLink(destination: ForgeWorkoutDetailHost(startTs: workout.startTs, sport: workout.sport)) {
                        ForgeRow(systemImage: "clock.arrow.circlepath", tint: ForgeColor.trainingAccent, title: String(localized: "Open the last workout"), plainMark: true)
                    }
                    .buttonStyle(.plain)
                    ForgeRowDivider(inset: 56)
                }
                Button { shares = true } label: {
                    ForgeRow(systemImage: "square.and.arrow.up", tint: ForgeColor.trainingAccent, title: String(localized: "Share a picture"), showsChevron: false, plainMark: true)
                }
                .buttonStyle(.plain)
            }
            if let id = way.plannedId { PlannedWayActions(id: id, title: way.title, note: way.exportNote) }
        }
        .task(id: way) { await readPacing() }
        .sheet(isPresented: $shares) { WayShareFlow(subject: .line(way.keptLine ?? way.line, credit: way.credit, note: way.exportNote)) }
    }

    /// The time of the sections and the time among the figures are one.
    private var facts: [ShownWay.Fact] { way.facts(seconds: pacing?.seconds) }

    private func readPacing() async {
        guard let ref = WayRef(way.id), let store = await repo.storeHandle() else { return }
        let read = try? await WayPace.pacing(ref, family: way.family, store: store, now: WaysClock.now, timeZone: .current)
        if !Task.isCancelled { pacing = read }
    }

    private var spoken: String { String(localized: "Map of the route: \(way.title)") }
}
#endif
