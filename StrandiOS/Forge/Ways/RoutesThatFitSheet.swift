#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// Up to three own ways for a planned session with why each fits, the nearest first once the wearer says where they are, and the
/// way to a new one.
struct RoutesThatFitSheet: View {
    @FollowsSettings private var followed
    let session: StudioSession
    let model: RoutesThatFitModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let result = model.result {
                        if let missing = result.missing { quiet(RouteSuggestionText.missing(missing).words, color: ForgeColor.text) }
                        if let nearest = result.nearestM, result.suggestions.isEmpty { quiet("\(RouteSuggestionText.nearest.words): \(RaceUnits.distance(nearest))") }
                        if let way = result.way, !result.suggestions.isEmpty {
                            ForgeGroup {
                                ForEach(result.suggestions, id: \.sessionId) { s in
                                    if s.sessionId != result.suggestions.first?.sessionId { ForgeRowDivider(inset: 76) }
                                    FittingWayRow(suggestion: s, way: way)
                                }
                            }
                            near
                            quiet(RouteSuggestionText.method.words)
                        }
                        if offersNew(result) {
                            ForgeGroup {
                                NavigationLink(destination: ForgeNewRoutesPage(session: session)) {
                                    ForgeRow(systemImage: "point.topleft.down.to.point.bottomright.curvepath", tint: ForgeColor.trainingAccent, title: String(localized: "Find a new one"), plainMark: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if model.failed { ForgeStateLine(.failed(retry: retry)) }
                }
                .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: RouteSuggestionText.title.words))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .task { await RegionShelf.shared.read() }
    }

    @ViewBuilder private var near: some View {
        switch model.place {
        case nil:
            VStack(alignment: .leading, spacing: 0) {
                Button("Near me first", systemImage: "location", action: askWhere)
                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                    .frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain).disabled(model.isAsking)
                quiet(String(localized: "Your phone then asks if Forge may see where you are. It is used for this list and kept nowhere."))
            }
        case .here: EmptyView()
        case .some(let answer): WhereIAmNote(answer: answer, instead: String(localized: "The routes stay in the order of how well they fit."))
        }
    }

    /// Never for climbs, which map data knows too roughly, and only when there is map data to work with.
    private func offersNew(_ result: OwnRoutes.Result) -> Bool {
        guard PageReady.newRoutes, let way = result.way, way.kind != .hills else { return false }
        return RouteRegionHost.list != nil || RegionShelf.shared.installed?.isEmpty == false
    }

    private func quiet(_ text: String, color: Color = ForgeColor.secondary) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }

    private func retry() { Task { await model.read(session, repo: repo) } }
    private func askWhere() { Task { await model.askWhere(session, repo: repo) } }
}
#endif
