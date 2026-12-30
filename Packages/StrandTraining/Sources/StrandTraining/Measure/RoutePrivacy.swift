import Foundation

// MARK: - What a line may show outside the app
//
// One rule for everything that leaves the app: the share picture, a shared map, a file made for others. Around each
// place the wearer marks nothing is shown.
//
// The hidden circle does not sit on the place itself. Its middle is drawn once, some way from the door, and kept: the ends
// of many shared lines describe a circle whose middle is not the wearer's door. What must never happen is that two
// pictures together say more than one, so the middle never moves while the place stays:
//  - another size keeps it. It lies near enough for the smallest circle, so no size needs another one. (While the way from
//    the door to the middle grew with the size, two sizes put both middles on one line through the door.)
//  - a place deleted and marked again gets the middle it had (`HiddenMiddle`, kept by the caller). Otherwise every new
//    draw would be one more point around the door, and their average the door.
// What one picture still says: the door lies within `drawnM` of the middle, whatever the size.
//
// Analysis migration required: no.

/// The middle of a hidden circle that was in use once, without the place it belonged to.
public struct HiddenMiddle: Codable, Equatable, Hashable, Sendable {
    public let lat: Double
    public let lon: Double
}

public struct PrivacyPlace: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    /// The wearer's word for it, never shown outside the app.
    public var name: String
    public var lat: Double
    public var lon: Double
    public private(set) var radiusM: Double
    /// Never shown and never written anywhere but the store.
    public let middle: HiddenMiddle

    /// Assumptions: below 200 m a village street gives the house away, above 2 km little of a run is left.
    public static let radii = 200.0...2_000.0
    public static let usualRadiusM = 500.0
    /// How far from the door a new middle is drawn, evenly over that ring. Assumption: nearer it would point at the
    /// house, and at the smallest size the door has to lie at least half the radius inside.
    static let drawnM = 35.0...75.0
    /// A middle in use before is taken again up to this distance: marking the same door twice misses by some metres, and the circle around an
    /// unmarked start (`HiddenGround`) was drawn where the watch began. Farther away is another house.
    static let reuseM = 200.0

    /// `earlier`: the middles of the wearer's other places and of the ones deleted or moved away. nil for a position that
    /// is none.
    public init?(id: String, name: String, lat: Double, lon: Double, radiusM: Double = usualRadiusM, earlier: [HiddenMiddle] = [],
                 using random: inout some RandomNumberGenerator) {
        let door = RouteFix(lat: lat, lon: lon)
        guard RouteTrack.isValid(door), radiusM.isFinite else { return nil }
        self.id = id; self.name = name; self.lat = lat; self.lon = lon
        func away(_ m: HiddenMiddle) -> Double { RouteMatch.length([door, RouteFix(lat: m.lat, lon: m.lon)]) }
        if let known = earlier.filter({ away($0) <= Self.reuseM }).min(by: { (away($0), $0.lat, $0.lon) < (away($1), $1.lat, $1.lon) }) {
            middle = known
        } else {
            let low = Self.drawnM.lowerBound, high = Self.drawnM.upperBound
            let d = Double.random(in: low * low...high * high, using: &random).squareRoot(), a = Double.random(in: 0..<(2 * .pi), using: &random)
            middle = HiddenMiddle(lat: lat + d * cos(a) / RouteMatch.metersPerDegree,
                                  lon: lon + d * sin(a) / (RouteMatch.metersPerDegree * max(0.01, cos(lat * .pi / 180))))
        }
        self.radiusM = 0
        resize(radiusM)
    }

    /// A hidden circle nobody marked (`HiddenGround`): what stands where the door would be is its middle.
    init(hidden: HiddenMiddle, radiusM: Double) { id = ""; name = ""; lat = hidden.lat; lon = hidden.lon; self.radiusM = radiusM; middle = hidden }

    /// Another size leaves the middle where it is. Around a middle that was in use before, a small circle is made large enough for the door to lie
    /// well inside, so the size can be more than asked for.
    public mutating func resize(_ meters: Double) {
        guard meters.isFinite else { return }
        radiusM = min(Self.radii.upperBound, max(HiddenGround.radius(away: RouteMatch.length([RouteFix(lat: lat, lon: lon), center])), meters))
    }

    /// The middle of what is hidden.
    var center: RouteFix { RouteFix(lat: middle.lat, lon: middle.lon) }
}

public enum RoutePrivacy {

    /// The parts of a line that may be shown, cut exactly where it meets a hidden circle, also where it only passes
    /// through one between two points. Empty when all of it lies near a marked place.
    public static func visible(_ line: [RouteFix], places: [PrivacyPlace]) -> [[RouteFix]] {
        let line = line.filter(RouteTrack.isValid)
        guard line.count >= 2 else { return [] }
        // Of hundreds of circles a line touches a few: the others are left out by a box, a little too large.
        let lats = line.map(\.lat), lons = line.map(\.lon), south = lats.min()!, north = lats.max()!, west = lons.min()!, east = lons.max()!
        let circles = places.filter { p in
            let reach = 1.01 * p.radiusM / RouteMatch.metersPerDegree, wide = reach / max(0.01, cos(min(89, max(abs(south), abs(north)) + reach) * .pi / 180))
            return p.middle.lat >= south - reach && p.middle.lat <= north + reach && p.middle.lon >= west - wide && p.middle.lon <= east + wide
        }.map { (center: $0.center, radius: $0.radiusM) }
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

    /// The recorded points a file may hold: the ones outside every hidden circle, and where among them a new part begins. A part ends wherever
    /// the way meets a circle, also between two points. Nothing is made up: a file states what was measured, so no point is put on the edge.
    /// `starts` are the parts the recording has already.
    public static func kept(_ points: [RouteFix], starts: [Int] = [], places: [PrivacyPlace]) -> (points: [Int], starts: [Int]) {
        let known = Set(starts)
        let circles = places.map { (center: $0.center, radius: $0.radiusM) }
        var out: [Int] = [], begins: [Int] = [], last: Int?
        for i in points.indices {
            let p = points[i]
            guard RouteTrack.isValid(p), !circles.contains(where: { RouteMatch.distance($0.center, p) <= $0.radius }) else { last = nil; continue }
            var goesOn = false
            if let last, last == i - 1, !known.contains(i) {
                goesOn = !circles.contains { hiddenSpan(points[last], p, $0.center, $0.radius) != nil }
            }
            if !goesOn, !out.isEmpty { begins.append(out.count) }
            out.append(i)
            last = i
        }
        return (out, begins)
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
