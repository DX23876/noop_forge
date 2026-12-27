#if os(iOS)
import SwiftUI
import StrandTraining

/// A way as a small drawing. Ways have no names, so its outline is what a person knows it by.
struct WayShape: View {
    let line: [RouteFix]
    var lineWidth = 2.0
    var margin = 4.0

    var body: some View {
        Canvas { context, size in
            guard line.count > 1, let fit = WayFit(bounds: WayFit.bounds([line]), size: size, margin: margin) else { return }
            var path = Path()
            path.addLines(line.map(fit.point))
            context.stroke(path, with: .color(ForgeColor.trainingAccent), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
#endif
