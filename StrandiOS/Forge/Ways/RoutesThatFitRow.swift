#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// Own ways that fit the length of a planned session, the best one named; a tap shows up to three. Shown in the session sheet (W2).
///
/// Takes no room for a session without a way, for somebody without a recorded route, and until it has been read.
///
/// Analysis migration required: no.
struct RoutesThatFitRow: View {
    let session: StudioSession
    @State private var model = RoutesThatFitModel()
    @State private var isOpen = false
    @EnvironmentObject private var repo: Repository

    var body: some View {
        let _ = model.request(session, repo: repo)
        if model.isShown {
            ForgeGroup {
                Button(action: open) {
                    ForgeRow(systemImage: "map", tint: ForgeColor.trainingAccent, title: String(localized: "Routes that fit"), subtitle: line, showsChevron: model.result != nil, plainMark: true)
                }
                .buttonStyle(.plain)
            }
            .sheet(isPresented: $isOpen) { RoutesThatFitSheet(session: session, model: model) }
        }
    }

    private var line: String {
        guard let result = model.result else { return String(localized: "This could not be read. Tap to try again.") }
        guard let best = result.suggestions.first, let way = result.way else { return result.missing.map { RouteSuggestionText.missing($0).words } ?? "" }
        let shown = ShownWay(best, way: way)
        return "\(shown.title) · \(shown.summary)"
    }

    private func open() {
        if model.result == nil { Task { await model.read(session, repo: repo) } } else { isOpen = true }
    }
}
#endif
