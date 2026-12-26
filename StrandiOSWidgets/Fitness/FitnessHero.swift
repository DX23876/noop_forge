import SwiftUI
import WidgetKit

/// The widget's figure in the theme's own weight: large where it fits, a size down where it does not, never squeezed.
struct FitnessHero: View {
    let value: String
    var unit: String?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ViewThatFits(in: .horizontal) {
            figure(family == .systemSmall ? WidgetTheme.smallFigure : WidgetTheme.mediumFigure)
            figure(26)
            figure(22)
            figure(17)
        }
    }

    private func figure(_ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            WidgetTheme.figureText(value, size)
            if let unit {
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
    }
}
