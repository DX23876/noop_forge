import Foundation

// MARK: - Which ground a line that leaves the app must not show
//
// One rule for the picture of a workout, the map of all ways and any other line: around the places the wearer marked, and also without any
// mark around every spot where a session begins, ends or stays for a while, a circle is hidden (`RoutePrivacy` cuts it).
//
// People do not start at one point. A phone finds the door to some fifty metres, and one day the watch starts at the corner. If every start
// got a circle of its own, the average of their middles would be the door. So a spot near a circle already in use takes that circle, and
// the circle grows around its middle until the spot lies well inside; a new middle is drawn only where no known one is near. And every
// circle in use is hidden wherever a line touches it, also halfway.
//
// What no circle can hide: straight roads that leave the door in several directions point back at it. A larger private place helps.
//
// Analysis migration required: no.

public enum HiddenGround {
    /// Every spot lies at least this far inside: half of the smallest circle.
    static let clearM = 100.0
    /// A spot takes a circle whose middle is at most this far away. Assumption: scattered by 60 m to every side, fifty starts of one door
    /// stay within it.
    static let reachM = 500.0

    /// The smallest circle that hides a spot `away` metres from its middle, in steps of 100 m: the exact size would tell the distance.
    static func radius(away: Double) -> Double { max(PrivacyPlace.radii.lowerBound, ((away + clearM) / 100).rounded(.up) * 100) }

    public struct Plan: Equatable, Sendable {
        /// Everything to hide: the marked places and every circle in use.
        public var circles: [PrivacyPlace]
        /// Middles drawn just now. The caller keeps them before anything is shown.
        public var drawn: [HiddenMiddle]
    }

    /// - Parameters:
    ///   - spots: the starts, ends and stays to hide.
    ///   - known: the middles in use, also those of deleted places.
    ///   - showing: spots the wearer wants to be seen this once (a race). A circle nobody marked does not hide them; a marked place does.
    public static func plan(around spots: [RouteFix], marked: [PrivacyPlace], known: [HiddenMiddle], showing: [RouteFix] = [],
                            using random: inout some RandomNumberGenerator) -> Plan {
        func away(_ a: RouteFix, _ m: HiddenMiddle) -> Double { RouteMatch.distance(a, RouteFix(lat: m.lat, lon: m.lon)) }
        let smallest = PrivacyPlace.radii.lowerBound
        var drawn: [HiddenMiddle] = [], order: [HiddenMiddle] = [], radius: [HiddenMiddle: Double] = [:]
        for m in known where radius[m] == nil && !showing.contains(where: { away($0, m) < smallest }) { order.append(m); radius[m] = smallest }
        let places = Set(marked.map(\.middle))
        for spot in spots.filter(RouteTrack.isValid) {
            if marked.contains(where: { let d = away(spot, $0.middle); return d <= $0.radiusM / 2 || (d <= reachM && Self.radius(away: d) <= $0.radiusM) }) { continue }
            let near = (order + marked.map(\.middle)).map { (middle: $0, away: away(spot, $0)) }.filter { $0.away <= reachM }
            if let best = near.min(by: { ($0.away, $0.middle.lat, $0.middle.lon) < ($1.away, $1.middle.lat, $1.middle.lon) }) {
                // The size of a marked place is the wearer's: a larger circle around the same middle stands beside it.
                if radius[best.middle] == nil, places.contains(best.middle) { order.append(best.middle) }
                radius[best.middle] = max(radius[best.middle] ?? smallest, Self.radius(away: best.away))
            } else if let new = PrivacyPlace(id: "", name: "", lat: spot.lat, lon: spot.lon, radiusM: smallest, using: &random) {
                order.append(new.middle); drawn.append(new.middle); radius[new.middle] = smallest
            }
        }
        return Plan(circles: marked + order.map { PrivacyPlace(hidden: $0, radiusM: radius[$0]!) }, drawn: drawn)
    }
}

extension RouteTrack {
    /// Staying this long within `stayM` is a stay. Assumptions: a traffic light and a drink are shorter, and a door is no wider for a phone.
    static let stayS = 300.0, stayM = 75.0

    /// The same place, for a phone.
    public static func near(_ a: RouteFix, _ b: RouteFix) -> Bool { RouteMatch.distance(a, b) <= 2 * stayM }

    /// Where the way began and ended.
    public var ends: [RouteFix] { fixes.isEmpty ? [] : [fixes[0], fixes[fixes.count - 1]] }

    /// Where the wearer stayed for some minutes in between, also while the recording was paused. Of a break whose length is not known both
    /// sides count.
    public var stays: [RouteFix] {
        guard isTimed else { return breaks.flatMap { [fixes[$0 - 1], fixes[$0]] } }
        var out: [RouteFix] = [], from = 0
        for i in 1..<max(1, fixes.count) {
            // The way in between is not known: both sides, however far apart.
            if times[i] - times[i - 1] >= Self.stayS { out += [fixes[i - 1], fixes[i]] }
            while from < i, RouteMatch.distance(fixes[from], fixes[i]) > Self.stayM { from += 1 }
            // Moving about in front of a house: the positions wander and never leave the reach.
            if times[i] - times[from] >= Self.stayS { out.append(fixes[(from + i) / 2]); from = i }
        }
        return out
    }
}
