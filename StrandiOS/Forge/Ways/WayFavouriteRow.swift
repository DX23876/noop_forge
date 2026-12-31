#if os(iOS)
import SwiftUI
import StrandCore

/// Marks a route as a favourite, on its page. Nothing for a way that is not in the wearer's list yet.
///
/// Analysis migration required: no.
struct WayFavouriteRow: View {
    let way: ShownWay
    @State private var isFavourite: Bool?
    @State private var failed = false
    @EnvironmentObject private var repo: Repository

    var body: some View {
        if isListed {
            let isOn = isFavourite == true
            Button { mark(!isOn) } label: {
                ForgeRow(systemImage: isOn ? "star.fill" : "star", tint: ForgeColor.trainingAccent,
                         title: isOn ? String(localized: "Remove from favorites") : String(localized: "Add to favorites"),
                         subtitle: failed ? String(localized: "That could not be saved. Nothing was changed.") : nil, showsChevron: false, plainMark: true)
            }
            .buttonStyle(.plain)
            .disabled(isFavourite == nil)
            .task(id: way.id) { await read() }
            ForgeRowDivider(inset: 56)
        }
    }

    private func read() async {
        guard let store = await repo.storeHandle() else { return }
        let found = try? await RouteShelf.isFavourite(way.id, line: way.line, store: store)
        if !Task.isCancelled { isFavourite = found }
    }

    private func mark(_ isOn: Bool) {
        failed = false
        Task {
            do {
                guard let store = await repo.storeHandle() else { throw CancellationError() }
                try await RouteShelf.mark(way.id, line: way.keptLine ?? way.line, isFavourite: isOn, store: store, now: WaysClock.now)
                isFavourite = isOn
                PlannedRouteChanges.shared.happened()
            } catch {
                failed = true
            }
        }
    }

    /// A bare line is in no list.
    private var isListed: Bool { way.id.split(separator: ":").first != "line" }
}
#endif
