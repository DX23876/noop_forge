#if os(iOS)
import SwiftUI
import MapKit

/// Ways on a map: one line, many lines, a line to follow, a circle around a place. Only draws what it is given; what may be
/// shown to others is decided before (`ways.shareLine`), never here.
///
/// Analysis migration required: no.
struct ForgeWayMap: View {
    struct Way: Identifiable {
        let id: String
        /// Parts that belong together but were not walked through (a pause) are lines of their own.
        let lines: [[CLLocationCoordinate2D]]
        /// The one the page is about; the others are drawn thin.
        var strong = true
        var tint: Color = ForgeColor.trainingAccent
    }

    /// A place with its radius.
    struct Around {
        let center: CLLocationCoordinate2D
        let meters: Double
    }

    let ways: [Way]
    var circle: Around?
    var height: CGFloat = 260
    /// "© OpenStreetMap contributors" under every way that comes from a loaded region.
    var credit: String?
    /// What VoiceOver says in place of the picture ("12 runs in 2025").
    let spoken: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Map {
                ForEach(ways) { way in
                    ForEach(Array(way.lines.enumerated()), id: \.offset) { _, line in
                        MapPolyline(coordinates: line)
                            .stroke(way.tint.opacity(way.strong ? 1 : 0.5), lineWidth: way.strong ? 4 : 2)
                    }
                }
                if let circle {
                    MapCircle(center: circle.center, radius: circle.meters)
                        .foregroundStyle(ForgeColor.accent.opacity(ForgeOpacity.band))
                        .stroke(ForgeColor.accent, lineWidth: 2)
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            if let credit { Text(verbatim: credit).font(ForgeFont.micro).foregroundStyle(ForgeColor.secondary) }
        }
    }
}
#endif
