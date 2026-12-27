#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// The map of all ways on the page: the choice of sport and year, the map with where most ways lie, and what the lines mean. A tap
/// opens the map large, where it can be moved and zoomed.
struct WaysMapCard: View {
    @Bindable var model: WaysModel
    let retry: () -> Void
    @State private var isLarge = false
    @State private var shares = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let page = model.page {
                WaysChoiceBar(families: page.families, years: page.years, choice: $model.choice)
                if page.map.lines.isEmpty {
                    ForgeStateLine(.empty(WayText.emptyFilter.words, step: (String(localized: "Show all"), showAll)))
                } else {
                    Button(action: enlarge) {
                        WaysMapView(lines: page.map.lines, bounds: page.map.usualBounds)
                            .allowsHitTesting(false)
                            .frame(height: 280)
                            .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.tile, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right").font(ForgeFont.footnoteStrong).foregroundStyle(ForgeColor.text)
                                    .padding(8).background(ForgeColor.card, in: Circle()).padding(8)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(Text("Map of your ways: \(model.choice.words)"))
                    .accessibilityHint(Text("Opens the map large"))
                    HStack(alignment: .bottom, spacing: 12) {
                        WaysLegend(map: page.map)
                        Spacer(minLength: 8)
                        Button("Share", systemImage: "square.and.arrow.up", action: share)
                            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                            .frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
                    }
                }
            }
            if model.mapFailed {
                ForgeStateLine(.failed(retry: retry))
            } else if model.page == nil {
                ForgeStateLine(.loading(lines: 4))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .fullScreenCover(isPresented: $isLarge) { if let page = model.page { WaysLargeMap(choice: model.choice, start: page) } }
        .sheet(isPresented: $shares) { WayShareFlow(subject: .map(model.choice)) }
    }

    private func enlarge() { isLarge = true }
    private func share() { shares = true }
    private func showAll() { model.choice = WaysChoice() }
}
#endif
