#if os(iOS)
import MapKit
import StrandCore
import StrandTraining

/// The way between two points of a planned route from Apple Maps. Asked only after the wearer's yes (`allowed`) and only where no map data on the
/// phone knows the way. What comes back is held in memory until the app ends and never written (`RoutePlan.kept`). Apple gets the two points and whether it is on foot or a ride, nothing else of Forge's.
///
/// Analysis migration required: no.
@MainActor
final class AppleWays {
    static let shared = AppleWays()
    private init() {}

    enum Answer { case way([RouteFix]), noWay, unreachable }
    private struct Question: Hashable { let gap: RoutePlan.Gap; let rides: Bool }

    private static let key = "routes.appleWays"
    /// nil until the wearer has answered.
    static var allowed: Bool? {
        get { UserDefaults.standard.object(forKey: key) as? Bool }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    /// Apple gives ways for bicycles to apps from iOS 26 on. Before that a ride gets the ways for walking, and the page says so.
    static var knowsRides: Bool { if #available(iOS 26, *) { return true } else { return false } }

    /// What was asked once is not asked again: undoing brings back the same two points.
    private var known: [Question: [RouteFix]] = [:]

    /// A stored route with its line, as far as map data on the phone and, after the wearer's yes, Apple know it. The rest stays as it is.
    func completing(_ plan: RoutePlan) async -> RoutePlan {
        var out = await RoutePaths.fill(plan, folder: RegionShelf.folder)
        for gap in out.gaps {
            guard !Task.isCancelled, Self.allowed == true else { break }
            let answer = await way(gap, family: out.family)
            if case .way(let line) = answer { out.fill(gap, path: line, source: .apple) }
            if case .unreachable = answer { break }
        }
        return out
    }

    func way(_ gap: RoutePlan.Gap, family: PlannedDay.Family) async -> Answer {
        let question = Question(gap: gap, rides: family == .cycling)
        if let line = known[question] { return .way(line) }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: gap.from.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: gap.to.coordinate))
        // The kind for bicycles by its number: older SDKs do not name it.
        request.transportType = question.rides && Self.knowsRides ? MKDirectionsTransportType(rawValue: 1 << 3) : .walking
        do {
            let response = try await MKDirections(request: request).calculate()
            guard let line = response.routes.first?.polyline, line.pointCount >= 2 else { return .noWay }
            var places = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: line.pointCount)
            line.getCoordinates(&places, range: NSRange(location: 0, length: line.pointCount))
            let fixes: [RouteFix] = places.map { RouteFix(lat: $0.latitude, lon: $0.longitude) }
            if known.count >= 400 { known = [:] }
            known[question] = fixes
            return .way(fixes)
        } catch let error as MKError where error.code == .directionsNotFound || error.code == .placemarkNotFound {
            return .noWay
        } catch {
            return .unreachable
        }
    }
}
#endif
