#if os(iOS)
import MapKit
import StrandTraining
import SwiftUI

/// Every way at once on a map: the oftener a street was used, the stronger its line.
///
/// MapKit's own view and not SwiftUI's `Map`: years of ways are thousands of lines. Here all lines of one strength are one
/// overlay, where `Map` would hold a view for each.
///
/// Analysis migration required: no.
struct WaysMapView: UIViewRepresentable {
    let lines: [WayMap.Line]
    /// South, west, north, east of what is in sight at first. The view moves there again when it changes.
    let bounds: [Double]?
    /// Metres one point of the screen covers, told when the wearer has moved or zoomed the map.
    var onZoom: ((Double) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let view = MKMapView()
        let look = MKStandardMapConfiguration(emphasisStyle: .muted)
        look.pointOfInterestFilter = .excludingAll
        view.preferredConfiguration = look
        view.isPitchEnabled = false
        view.showsCompass = onZoom != nil
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MKMapView, context: Context) {
        context.coordinator.onZoom = onZoom
        context.coordinator.draw(lines, on: view)
        context.coordinator.look(at: bounds, on: view)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var onZoom: ((Double) -> Void)?
        private var drawn: [WayMap.Line] = []
        private var seen: [Double]?
        private let color = UIColor(ForgeColor.trainingAccent) // theme-ok: the theme's own colour, for the map

        func draw(_ lines: [WayMap.Line], on view: MKMapView) {
            guard lines != drawn else { return }
            drawn = lines
            view.removeOverlays(view.overlays)
            // The often used last, over the others.
            for (level, group) in Dictionary(grouping: lines, by: \.level).sorted(by: { $0.key < $1.key }) {
                let parts = group.compactMap { RouteMatch.decode($0.polyline) }.filter { $0.count > 1 }.map { line in
                    let points = line.map(\.coordinate)
                    return MKPolyline(coordinates: points, count: points.count)
                }
                view.addOverlay(Overlay(level: level, parts: parts))
            }
        }

        func look(at bounds: [Double]?, on view: MKMapView) {
            guard let b = bounds, b.count == 4, b != seen else { return }
            let corners = [MKMapPoint(CLLocationCoordinate2D(latitude: b[0], longitude: b[1])), MKMapPoint(CLLocationCoordinate2D(latitude: b[2], longitude: b[3]))]
            let area = MKMapRect(x: min(corners[0].x, corners[1].x), y: min(corners[0].y, corners[1].y),
                                 width: max(abs(corners[0].x - corners[1].x), 1_000), height: max(abs(corners[0].y - corners[1].y), 1_000))
            let moves = seen != nil && !UIAccessibility.isReduceMotionEnabled
            seen = b
            view.setVisibleMapRect(area, edgePadding: UIEdgeInsets(top: 28, left: 28, bottom: 28, right: 28), animated: moves)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let ways = overlay as? Overlay else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKMultiPolylineRenderer(multiPolyline: ways)
            renderer.strokeColor = color.withAlphaComponent(WaysLevel.opacity(ways.level))
            renderer.lineWidth = WaysLevel.width(ways.level)
            renderer.lineCap = .round
            renderer.lineJoin = .round
            return renderer
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            guard let onZoom, mapView.bounds.width > 0 else { return }
            let points = mapView.visibleMapRect.width / Double(mapView.bounds.width)
            onZoom(points * MKMetersPerMapPointAtLatitude(mapView.centerCoordinate.latitude))
        }
    }

    /// All ways of one strength.
    final class Overlay: MKMultiPolyline {
        private(set) var level = 0

        convenience init(level: Int, parts: [MKPolyline]) {
            self.init(parts)
            self.level = level
        }
    }
}
#endif
