#if os(iOS)
import SwiftUI
import StrandCore

/// One region: its name, how large it is, whether it is here, and what can be done with it.
struct RegionRow: View {
    let row: RouteRegions.Row
    let isLoading: Bool
    let progress: Double?
    let isBusy: Bool
    let onLoad: () -> Void
    let onStop: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(verbatim: "\(RouteRegionText.state(row.state).words) · \(size)").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                if row.isHere { Text("You are in this region").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .accessibilityElement(children: .combine)
            if isLoading {
                ProgressView(value: progress ?? 0).tint(ForgeColor.trainingAccent).accessibilityLabel(Text("Loading \(name)"))
                ForgeCardButtons(first: String(localized: "Stop"), tint: ForgeColor.trainingAccent, onFirst: onStop)
            } else {
                switch row.state {
                case .notLoaded: ForgeCardButtons(first: load, tint: ForgeColor.trainingAccent, busy: isBusy, onFirst: onLoad)
                case .update, .broken: ForgeCardButtons(first: load, second: String(localized: "Delete"), tint: ForgeColor.trainingAccent, busy: isBusy, onFirst: onLoad, onSecond: onDelete)
                case .loaded: ForgeCardButtons(first: String(localized: "Delete"), tint: ForgeColor.destructive, busy: isBusy, onFirst: onDelete)
                case .needsNewerApp: EmptyView()
                }
            }
        }
    }

    private var name: String { row.entry.name(RegionsSection.language) }
    private var size: String { String(localized: "\(RouteRegionText.megabytes(row.entry.bytes)) MB") }
    private var load: String { String(localized: "Load \(name)") }
}
#endif
