#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// The map of all ways over the whole screen. It starts where most ways lie; "Show everything" also brings the far ones into sight.
/// Zoomed in, the lines are read again with more detail, and the coarser ones stay until those are there.
struct WaysLargeMap: View {
    @State private var choice: WaysChoice
    @State private var page: WayBook.Page
    @State private var detail = Detail.middle
    @State private var showsAll = false
    @State private var failed = false
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    init(choice: WaysChoice, start: WayBook.Page) {
        _choice = State(initialValue: choice)
        _page = State(initialValue: start)
    }

    /// Metres of detail for what one point of the screen covers.
    private enum Detail: Double {
        case fine = 5, middle = 20, coarse = 80
        init(metersPerPoint: Double) { self = metersPerPoint < 8 ? .fine : metersPerPoint < 40 ? .middle : .coarse }
    }

    private struct Asked: Hashable { let choice: WaysChoice, detail: Detail }

    var body: some View {
        NavigationStack {
            WaysMapView(lines: page.map.lines, bounds: showsAll ? page.map.bounds : page.map.usualBounds) { detail = Detail(metersPerPoint: $0) }
                .ignoresSafeArea(edges: .bottom)
                .accessibilityLabel(Text("Map of your ways: \(choice.words)"))
                .overlay(alignment: .top) {
                    if page.map.lines.isEmpty || failed {
                        Text(verbatim: failed ? String(localized: "This could not be read.") : WayText.emptyFilter.words)
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            .padding(12).background(ForgeColor.card, in: RoundedRectangle(cornerRadius: ForgeRadius.tile, style: .continuous)).padding(12)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        WaysChoiceBar(families: page.families, years: page.years, choice: $choice)
                        HStack(alignment: .bottom) {
                            WaysLegend(map: page.map)
                            Spacer(minLength: 8)
                            if page.map.bounds != page.map.usualBounds {
                                Button(showsAll ? "Show where I usually am" : "Show everything") { showsAll.toggle() }
                                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                                    .frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 12)
                    .background(ForgeColor.card)
                }
                .navigationTitle(Text(verbatim: AppPages.title(.ways)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .task(id: Asked(choice: choice, detail: detail)) { await read() }
    }

    private func read() async {
        // While the fingers still move, the last one asks.
        do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        guard let store = await repo.storeHandle() else { failed = true; return }
        do {
            let read = try await WayBook.page(store: store, families: choice.families, year: choice.year, detailM: detail.rawValue, now: WaysClock.now, timeZone: .current)
            guard !Task.isCancelled else { return }
            page = read
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}
#endif
