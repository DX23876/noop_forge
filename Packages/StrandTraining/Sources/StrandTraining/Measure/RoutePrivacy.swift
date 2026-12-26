import Foundation

// MARK: - What a line may show outside the app
//
// One rule for everything that leaves the app: the share picture, a shared map, a file made for others. Around each
// place the wearer marks nothing is shown.
//
// The hidden circle does not sit on the place itself. It is moved by a distance and a direction drawn once and kept, so
// the ends of many shared lines describe a circle whose middle is not the wearer's door. The place always lies inside,
// at least half the radius from the edge.
//
// Analysis migration required: no.

public struct PrivacyPlace: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    /// The wearer's word for it, never shown outside the app.
    public var name: String
    public var lat: Double
    public var lon: Double
    public private(set) var radiusM: Double
    /// How far the circle is moved, as a share of the radius, and where to in degrees from north. Never shown and never
    /// written anywhere but the store: whoever knows it knows the place.
    private var shift: Double
    private var bearing: Double

    /// Assumptions: below 200 m a village street gives the house away, above 2 km little of a run is left.
    public static let radii = 200.0...2_000.0
    public static let usualRadiusM = 500.0

    /// nil for a position that is none.
    public init?(id: String, name: String, lat: Double, lon: Double, radiusM: Double = usualRadiusM, using random: inout some RandomNumberGenerator) {
        guard RouteTrack.isValid(RouteFix(lat: lat, lon: lon)), radiusM.isFinite else { return nil }
        self.id = id; self.name = name; self.lat = lat; self.lon = lon
        self.radiusM = Self.clamp(radiusM)
        shift = Double.random(in: 0.2...0.5, using: &random)
        bearing = Double.random(in: 0..<360, using: &random)
    }

    /// Another size keeps the direction and the share of the shift, so old and new pictures give nothing more away.
    public mutating func resize(_ meters: Double) { if meters.isFinite { radiusM = Self.clamp(meters) } }

    private static func clamp(_ m: Double) -> Double { min(radii.upperBound, max(radii.lowerBound, m)) }

    /// The middle of what is hidden.
    var center: RouteFix {
        let d = min(0.5, max(0, shift)) * radiusM, a = bearing * .pi / 180
        return RouteFix(lat: lat + d * cos(a) / RouteMatch.metersPerDegree,
                        lon: lon + d * sin(a) / (RouteMatch.metersPerDegree * max(0.01, cos(lat * .pi / 180))))
    }
}

public enum RoutePrivacy {

    /// The parts of a line that may be shown, cut exactly where it meets a hidden circle, also where it only passes
    /// through one between two points. Empty when all of it lies near a marked place.
    public static func visible(_ line: [RouteFix], places: [PrivacyPlace]) -> [[RouteFix]] {
        let line = line.filter(RouteTrack.isValid)
        guard line.count >= 2 else { return [] }
        let circles = places.map { (center: $0.center, radius: $0.radiusM) }
        guard !circles.isEmpty else { return [line] }
        var out: [[RouteFix]] = [], open: [RouteFix] = []
        func close() { if open.count >= 2, RouteMatch.length(open) >= 1 { out.append(open) }; open = [] }
        for (a, b) in zip(line, line.dropFirst()) {
            // The hidden shares of this segment, 0 at `a` and 1 at `b`.
            var hidden = circles.compactMap { hiddenSpan(a, b, $0.center, $0.radius) }.sorted { $0.0 < $1.0 }
            hidden.append((1, 1))
            var at = 0.0
            for (from, to) in hidden {
                if from > at {
                    if open.isEmpty { open = [point(a, b, at)] }
                    open.append(point(a, b, from))
                }
                // The next segment goes on from here unless a circle lies between.
                if to > from { close() }
                at = max(at, to)
            }
        }
        close()
        return out
    }

    /// What a picture draws: hidden first, simplified afterwards, so that no point is left that a coarser line would cut
    /// across a circle.
    public static func forSharing(_ line: [RouteFix], places: [PrivacyPlace], toleranceM: Double = 5) -> [[RouteFix]] {
        visible(line, places: places).map { RouteMatch.simplified($0, toleranceM: toleranceM) }
            .flatMap { visible($0, places: places) }
    }

    private static func point(_ a: RouteFix, _ b: RouteFix, _ f: Double) -> RouteFix {
        f <= 0 ? a : (f >= 1 ? b : RouteFix(lat: a.lat + f * (b.lat - a.lat), lon: a.lon + f * (b.lon - a.lon)))
    }

    private static func hiddenSpan(_ a: RouteFix, _ b: RouteFix, _ c: RouteFix, _ r: Double) -> (Double, Double)? {
        let (ax, ay) = RouteMatch.flat(a, around: c), (bx, by) = RouteMatch.flat(b, around: c)
        let (dx, dy) = (bx - ax, by - ay), qa = dx * dx + dy * dy, qc = ax * ax + ay * ay - r * r
        guard qa > 0 else { return qc < 0 ? (0, 1) : nil }
        let qb = 2 * (ax * dx + ay * dy), root = qb * qb - 4 * qa * qc
        guard root > 0 else { return nil }
        let from = max(0, (-qb - root.squareRoot()) / (2 * qa)), to = min(1, (-qb + root.squareRoot()) / (2 * qa))
        return to > from ? (from, to) : nil
    }
}

extension RouteMatch {
    /// The line with the points left out that lie closer than `toleranceM` to the simpler one (Douglas and Peucker
    /// 1973, The Canadian Cartographer 10:112-122). First and last stay.
    public static func simplified(_ line: [RouteFix], toleranceM: Double) -> [RouteFix] {
        guard line.count > 2, toleranceM > 0 else { return line }
        var keep = [Bool](repeating: false, count: line.count)
        keep[0] = true; keep[line.count - 1] = true
        var open = [(0, line.count - 1)]
        while let (a, b) = open.popLast() {
            guard b - a > 1 else { continue }
            var far = (at: a, off: 0.0)
            for i in (a + 1)..<b {
                let off = distance(line[i], toSegment: line[a], line[b])
                if off > far.off { far = (i, off) }
            }
            if far.off > toleranceM { keep[far.at] = true; open.append((a, far.at)); open.append((far.at, b)) }
        }
        return zip(line, keep).filter(\.1).map(\.0)
    }
}
