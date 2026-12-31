#if os(iOS)
import CoreLocation
import MapKit
import StrandCore
import StrandTraining
import SwiftUI

/// The map a route is planned on: a tap sets a point, a tap on a point chooses it. Straight pieces are dashed, so that nobody takes them for a path.
///
/// Analysis migration required: no.
struct PlanRouteMap: View {
    let model: PlanRouteModel
    /// Where the map goes when this changes.
    let target: Target?
    let onLocate: () -> Void
    /// Asked for twice at one place, the map goes there twice.
    struct Target: Equatable { let place: RouteFix; let id = UUID() }
    @State private var camera = MapCameraPosition.userLocation(fallback: .automatic)
    @State private var middle: CLLocationCoordinate2D?
    @EnvironmentObject private var repo: Repository
    @Environment(\.accessibilityVoiceOverEnabled) private var speaks
    @Environment(\.accessibilitySwitchControlEnabled) private var switches

    var body: some View {
        MapReader { proxy in
            Map(position: $camera) {
                UserAnnotation()
                ForEach(Array(model.plan.legs.enumerated()), id: \.offset) { _, leg in
                    MapPolyline(coordinates: leg.line.map(\.coordinate))
                        .stroke(ForgeColor.trainingAccent, style: Self.stroke(isStraight: leg.isStraight))
                }
                ForEach(Array(model.plan.points.enumerated()), id: \.offset) { i, point in
                    Annotation(coordinate: point.coordinate, anchor: .center) { mark(i) } label: { EmptyView() }
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControls { MapScaleView() }
            .onMapCameraChange(frequency: .onEnd) { middle = $0.region.center }
            .onTapGesture { at in tapped(at, proxy) }
        }
        .overlay { if aims { Image(systemName: "plus").font(.title2).foregroundStyle(ForgeColor.text).allowsHitTesting(false).accessibilityHidden(true) } }
        .overlay(alignment: .topTrailing) { tools }
        .overlay(alignment: .bottom) { if aims { aim } }
        .onChange(of: target) { _, to in if let to { look(at: to.place) } }
        .task { await start() }
        // A stored route has been read.
        .onChange(of: model.plan.points.isEmpty) { _, isEmpty in if !isEmpty, model.id != nil, !model.canUndo { frame() } }
    }

    /// Without a finger on the map the point goes into its middle.
    private var aims: Bool { speaks || switches }

    // MARK: On the map

    private static func stroke(isStraight: Bool) -> StrokeStyle {
        StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: isStraight ? [2, 9] : [])
    }

    private func mark(_ i: Int) -> some View {
        let isChosen = model.chosen == i
        return Text(verbatim: String(i + 1)).font(ForgeFont.caption).fontWeight(.bold).monospacedDigit()
            .foregroundStyle(ForgeColor.text)
            .frame(width: isChosen ? 36 : 26, height: isChosen ? 36 : 26)
            .background(ForgeColor.card, in: Circle())
            .overlay { Circle().strokeBorder(ForgeColor.trainingAccent, lineWidth: isChosen ? 5 : 3) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Point \(i + 1)"))
            .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.choose(isChosen ? nil : i) }
            // The tap on the map finds the nearest point itself, so the two never compete.
            .allowsHitTesting(false)
    }

    private func tapped(_ at: CGPoint, _ proxy: MapProxy) {
        // While a point waits for its new place, a tap beside another one is that place.
        if model.tap == .add {
            var nearest: (index: Int, far: CGFloat)?
            for (i, point) in model.plan.points.enumerated() {
                guard let on = proxy.convert(point.coordinate, to: .local) else { continue }
                let far = hypot(on.x - at.x, on.y - at.y)
                if far <= 24, far < (nearest?.far ?? .infinity) { nearest = (i, far) }
            }
            if let nearest {
                model.choose(model.chosen == nearest.index ? nil : nearest.index)
                return
            }
        }
        if let place = proxy.convert(at, from: .local) { model.tapped(RouteFix(lat: place.latitude, lon: place.longitude)) }
    }

    // MARK: Over the map

    private var tools: some View {
        VStack(spacing: 8) {
            tool("arrow.uturn.backward", "Undo", action: model.undo).disabled(!model.canUndo)
            tool("arrow.uturn.forward", "Redo", action: model.redo).disabled(!model.canRedo)
            tool("location", "Show where I am", action: onLocate)
            tool("trash", "Start over", action: model.startOver).disabled(model.plan.points.isEmpty)
        }
        .padding(12)
    }

    private func tool(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                .frame(width: 44, height: 44).background(ForgeColor.card, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(PlanRouteToolStyle())
        .accessibilityLabel(Text(label))
    }

    private var aim: some View {
        Button { if let middle { model.tapped(RouteFix(lat: middle.latitude, lon: middle.longitude)) } } label: {
            Text("Set a point in the middle of the map").font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                .padding(.horizontal, 16).frame(minHeight: 44).background(ForgeColor.card, in: Capsule())
        }
        .buttonStyle(.plain).padding(12)
    }

    // MARK: What is in sight

    private func start() async {
        if !model.plan.points.isEmpty { frame(); return }
        guard model.id == nil else { return }
        let status = CLLocationManager().authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways { return }
        // Not asked for the location just to open a page: the place the wearer usually trains at serves as well.
        guard let store = await repo.storeHandle(),
              let page = try? await WayBook.page(store: store, families: nil, year: nil, detailM: 80, now: WaysClock.now, timeZone: .current),
              let b = page.map.usualBounds, b.count == 4, model.plan.points.isEmpty, target == nil else { return }
        show([CLLocationCoordinate2D(latitude: b[0], longitude: b[1]), CLLocationCoordinate2D(latitude: b[2], longitude: b[3])])
    }

    /// The whole route.
    private func frame() { show(model.plan.line.map(\.coordinate)) }

    private func show(_ places: [CLLocationCoordinate2D]) {
        guard let first = places.first else { return }
        var south = first.latitude, north = first.latitude, west = first.longitude, east = first.longitude
        for p in places {
            south = min(south, p.latitude); north = max(north, p.latitude)
            west = min(west, p.longitude); east = max(east, p.longitude)
        }
        let center = CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2)
        let high = max(0.006, (north - south) * 1.4), wide = max(0.006, (east - west) * 1.4)
        camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: min(high, 170), longitudeDelta: min(wide, 350))))
    }

    private func look(at place: RouteFix) {
        camera = .region(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 1_500, longitudinalMeters: 1_500))
    }
}

/// A round button over the map; faint while there is nothing to do for it.
private struct PlanRouteToolStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
    }
}
#endif
