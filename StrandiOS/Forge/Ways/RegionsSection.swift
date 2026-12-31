#if os(iOS)
import SwiftUI
import StrandCore

/// The map data on this phone, what else there is to load, and how each gets here.
struct RegionsSection: View {
    let shelf: RegionShelf
    @State private var asked: RouteRegions.Row?
    @State private var removed: String?

    var body: some View {
        ForgeSectionTitle(title: "Map data on this phone")
        VStack(alignment: .leading, spacing: 12) {
            text(RouteRegionText.intro.words)
            ForEach(shelf.rows, id: \.entry.id) { row in
                RegionRow(row: row, isLoading: shelf.loading == row.entry.id, progress: shelf.progress, isBusy: shelf.loading != nil,
                          onLoad: { asked = row }, onStop: shelf.cancel, onDelete: { removed = row.entry.id })
            }
            // On the phone, but not in the list any more or the list was never loaded.
            ForEach(strays, id: \.id) { region in
                ForgeCardButtons(first: String(localized: "Delete \(region.id)"), tint: ForgeColor.destructive) { removed = region.id }
            }
            if let problem = shelf.problem { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true) }
            if let host = RouteRegionHost.list?.host {
                text(RouteRegionHostText.look.words + " " + RouteRegionHostText.servedBy(host).words)
                ForgeCardButtons(first: shelf.rows.isEmpty ? String(localized: "Show the regions") : String(localized: "Look for new map data"), tint: ForgeColor.trainingAccent,
                                 busy: shelf.loading != nil, onFirst: shelf.loadList)
            } else {
                text(RouteRegionHostText.notYet.words)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .alert(asked.map { RouteRegionText.ask($0.entry, language: Self.language).words } ?? "", isPresented: asks, presenting: asked) { row in
            Button("Load it") { shelf.load(row.entry) }
            Button("No, thanks", role: .cancel) {}
        } message: { _ in
            Text(verbatim: RouteRegionHost.list?.host.map { RouteRegionHostText.servedBy($0).words } ?? "")
        }
        .alert("Delete this map data?", isPresented: deletes, presenting: removed) { id in
            Button("Delete", role: .destructive) { shelf.remove(id) }
            Button("Cancel", role: .cancel) {}
        }
    }

    static var language: String { AppLanguage.activeLocale.language.languageCode?.identifier ?? "en" }

    private var strays: [RouteRegions.Installed] { (shelf.installed ?? []).filter { i in !shelf.rows.contains { $0.entry.id == i.id } } }
    private var asks: Binding<Bool> { Binding(get: { asked != nil }, set: { if !$0 { asked = nil } }) }
    private var deletes: Binding<Bool> { Binding(get: { removed != nil }, set: { if !$0 { removed = nil } }) }

    private func text(_ words: String) -> some View {
        Text(verbatim: words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
#endif
