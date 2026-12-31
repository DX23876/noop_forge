#if os(iOS)
import SwiftUI

/// One way: the map, its figures, what to look out for, and what can be done with it.
struct WayPage: View {
    let way: ShownWay
    @State private var shares = false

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
                ForEach(way.facts) { fact in
                    if fact.id != way.facts.first?.id { ForgeRowDivider(inset: 16) }
                    WayFactRow(fact: fact)
                }
            }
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
        .sheet(isPresented: $shares) { WayShareFlow(subject: .line(way.keptLine ?? way.line, credit: way.credit, note: way.exportNote)) }
    }

    private var spoken: String { String(localized: "Map of the route: \(way.title)") }
}
#endif
