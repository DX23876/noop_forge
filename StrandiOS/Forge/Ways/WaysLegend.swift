#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// What thin and thick lines mean, and how many workouts are drawn.
struct WaysLegend: View {
    let map: WayMap

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(map.sessions) workouts").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            if map.maxUses > 1 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { marks }
                    VStack(alignment: .leading, spacing: 4) { marks }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var marks: some View {
        mark(uses: 1, level: 0)
        mark(uses: map.maxUses, level: map.lines.map(\.level).max() ?? 0)
    }

    private func mark(uses: Int, level: Int) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(ForgeColor.trainingAccent.opacity(WaysLevel.opacity(level))).frame(width: 24, height: WaysLevel.width(level)).accessibilityHidden(true)
            Text(verbatim: WayText.uses(uses).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
    }
}
#endif
