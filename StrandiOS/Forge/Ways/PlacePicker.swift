#if os(iOS)
import MapKit
import StrandTraining
import SwiftUI

/// A map that moves under a circle: the place is what lies in the middle.
struct PlacePicker: View {
    /// Where the map goes when this changes.
    let target: RouteFix?
    let radiusM: Double
    let onMove: (RouteFix) -> Void
    @State private var camera = MapCameraPosition.automatic
    @State private var middle: CLLocationCoordinate2D?

    var body: some View {
        Map(position: $camera) {
            if let middle {
                MapCircle(center: middle, radius: radiusM)
                    .foregroundStyle(ForgeColor.accent.opacity(ForgeOpacity.band))
                    .stroke(ForgeColor.accent, lineWidth: 2)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .overlay {
            Image(systemName: "mappin.circle.fill").font(.title2).foregroundStyle(ForgeColor.accent)
                .background(ForgeColor.card, in: Circle()).allowsHitTesting(false).accessibilityHidden(true)
        }
        .onMapCameraChange(frequency: .continuous) { change in
            // Before it was sent somewhere the map shows wherever it likes, which is nobody's choice.
            middle = change.region.center
            if target != nil || change.region.span.latitudeDelta < 1 { onMove(RouteFix(lat: change.region.center.latitude, lon: change.region.center.longitude)) }
        }
        .onChange(of: target, initial: true) { _, to in
            guard let to else { return }
            camera = .region(MKCoordinateRegion(center: to.coordinate, latitudinalMeters: 3_000, longitudinalMeters: 3_000))
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .accessibilityLabel(Text("Map to choose the place"))
    }
}
#endif
