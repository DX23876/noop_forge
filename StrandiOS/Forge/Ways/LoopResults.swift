#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// Up to three loops, or why there are none, and what else can be tried.
struct LoopResults: View {
    let search: LoopSearch
    let session: StudioSession?
    let hasMap: Bool
    @EnvironmentObject private var repo: Repository

    var body: some View {
        switch search.phase {
        case .idle:
            if let place = search.place { WhereIAmNote(answer: place, instead: hasMap ? String(localized: "New loops start where you are, so they need it.") : String(localized: "Routes near you can only be found with it.")).forgeCard(radius: ForgeRadius.card, padding: 16) }
        case .searching: ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
        case .failed: ForgeStateLine(.failed(retry: { find() })).forgeCard(radius: ForgeRadius.card, padding: 16)
        case .answered: if let result = search.result { answer(result) }
        }
    }

    @ViewBuilder private func answer(_ r: LoopRoutes.Result) -> some View {
        let sport = r.wish?.sport ?? search.sport
        if !r.loops.isEmpty {
            ForgeGroup {
                let ways = r.loops.map { ShownWay($0) }
                ForEach(ways) { way in
                    if way.id != ways.first?.id { ForgeRowDivider(inset: 76) }
                    WayRow(way: way)
                }
            }
            if let url = URL(string: RouteCredits.copyright) {
                Link(destination: url) { Text(verbatim: RouteCredits.line.words).underline() }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).frame(minHeight: 44)
            }
        }
        if let own = r.own, !own.isEmpty {
            ForgeGroup {
                let ways: [ShownWay] = own.routes.map { ShownWay($0, way: nil) } + own.turned.map { ShownWay($0) }
                ForEach(ways) { way in
                    if way.id != ways.first?.id { ForgeRowDivider(inset: 76) }
                    WayRow(way: way)
                }
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            // Without any map data the page has said that already.
            if let missing = r.missing, hasMap || missing != .noRegion { quiet(LoopText.missing(missing, sport, longer: search.wasLonger).words, strong: true) }
            if let own = r.own {
                if let none = own.missing { quiet(LoopText.missingOwn(none, forToday: session != nil).words, strong: !hasMap) } else { quiet(LoopText.ownInstead.words) }
            }
            if r.isUnfinished, !r.loops.isEmpty { quiet(LoopText.unfinished.words) }
            ForEach(r.brokenRegions, id: \.self) { quiet(LoopText.broken(name($0)).words) }
            if RouteRegionHost.isOld(r.date, today: WaysClock.today) { quiet(RouteRegionHostText.old.words) }
            if !r.loops.isEmpty {
                quiet(LoopText.climbMethod.words)
                quiet(LoopText.care.words)
            }
            ForEach(r.offers, id: \.self) { offer in
                ForgeCardButtons(first: LoopText.offer(offer).words, tint: ForgeColor.trainingAccent) { find(longer: search.wasLonger || offer == .longer, looser: offer == .looser) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func quiet(_ text: String, strong: Bool = false) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(strong ? ForgeColor.text : ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func name(_ id: String) -> String { RegionShelf.shared.rows.first { $0.entry.id == id }?.entry.name(RegionsSection.language) ?? id }
    private func find(longer: Bool = false, looser: Bool = false) { Task { await search.find(for: session, longer: longer, looser: looser, repo: repo) } }
}
#endif
