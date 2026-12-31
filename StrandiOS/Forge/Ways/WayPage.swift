#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// One way: the map, its figures, what to look out for, and what can be done with it.
struct WayPage: View {
    let way: ShownWay
    @State private var shares = false
    @State private var read: WayPace.Read?
    @State private var best: WayAfter.Best?
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed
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
            if let read { WayPaceCard(pacing: read.pacing, family: way.family, title: way.title) }
            // Without a pace nobody can say when it ends.
            if let read, let seconds = read.pacing.seconds {
                // A way that was changed keeps its name, so its time is part of who the card is.
                WayBeforeCard(way: read).id("\(way.id)|\(seconds)")
            }
            ForgeGroup {
                WayFavouriteRow(way: way)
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
        .task(id: way) { await readWay() }
        .sheet(isPresented: $shares) { WayShareFlow(subject: .line(way.keptLine ?? way.line, credit: way.credit, note: way.exportNote)) }
    }

    /// The time of the sections and the time among the figures are one.
    private var facts: [ShownWay.Fact] {
        var out = way.facts(seconds: read?.pacing.seconds)
        if let best {
            out.append(ShownWay.Fact(label: WayAfterText.best.words, value: "\(RaceUnits.clock(best.seconds)), \(StudioDateText.dayOfMonth(best.day))"))
        }
        return out
    }

    private func readWay() async {
        guard let ref = WayRef(way.id), let store = await repo.storeHandle() else { return }
        let found = try? await WayPace.read(ref, family: way.family, store: store, now: WaysClock.now, timeZone: .current)
        if Task.isCancelled { return }
        read = found
        let family: PlannedDay.Family = way.family ?? way.workout.map { SessionMeasures.family(sport: $0.sport) } ?? .running
        let fastest = await WayAfter.best(way.line, family: family, store: store, timeZone: .current)
        if !Task.isCancelled { best = fastest }
    }

    private var spoken: String { String(localized: "Map of the route: \(way.title)") }
}
#endif
