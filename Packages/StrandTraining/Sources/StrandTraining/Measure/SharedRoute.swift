import Foundation

// MARK: - The line of a workout picture somebody else will see
//
// Two things keep the door out of a shared picture. The places the wearer marked are hidden as everywhere (`RoutePrivacy`). And where a
// session began and ended is hidden even when nothing is marked: around both ends lies a small circle of the same kind, with the same
// middle every time the same door is left, so ten pictures say no more than one.
//
// Beside a cut line the length and the time of what is drawn are shown, both or neither: the whole distance tells how much is hidden, and
// so do the whole time and a pace.
//
// Analysis migration required: no.

public struct SharedRoute: Equatable, Sendable {
    /// What may be drawn, in order. Never join two pieces.
    public var lines: [[RouteFix]]
    /// Metres of the way before anything was hidden, and of what is left.
    public var wholeM: Double
    public var drawnM: Double
    /// Seconds spent on the drawn part, without pauses; nil when the way has no times.
    public var drawnS: Double?
    public var isCut: Bool

    /// Around a start or an end nobody marked. The smallest circle there is: a run that begins at a car park keeps its shape.
    public static let endRadiusM = PrivacyPlace.radii.lowerBound
    /// A shorter piece says nothing and looks like a mistake.
    public static let leastPieceM = 100.0

    /// The circles around the first and the last position. `earlier` are the middles in use, so the same door gets the same one.
    public static func ends(of track: RouteTrack, earlier: [HiddenMiddle], using random: inout some RandomNumberGenerator) -> [PrivacyPlace] {
        var known = earlier, out: [PrivacyPlace] = []
        for (id, fix) in [("start", track.fixes.first), ("end", track.fixes.last)] {
            guard let fix, let p = PrivacyPlace(id: id, name: "", lat: fix.lat, lon: fix.lon, radiusM: endRadiusM, earlier: known, using: &random) else { continue }
            known.append(p.middle); out.append(p)
        }
        return out
    }

    public init(_ track: RouteTrack, hiding places: [PrivacyPlace], toleranceM: Double = 5) {
        lines = []; drawnM = 0; wholeM = track.meters
        var seconds = 0.0, from = 0
        let breaks = track.breaks + [track.fixes.count]
        for to in breaks {
            let stretch = Array(track.fixes[from..<max(from, to)])
            for piece in RoutePrivacy.visible(stretch, places: places) where RouteMatch.length(piece) >= Self.leastPieceM {
                drawnM += RouteMatch.length(piece)
                lines += RoutePrivacy.forSharing(piece, places: places, toleranceM: toleranceM)
            }
            if track.isTimed {
                // The share of each step that is drawn, in time as in metres.
                for i in (from + 1)..<max(from + 1, to) {
                    let step = [track.fixes[i - 1], track.fixes[i]], length = RouteMatch.length(step)
                    guard length > 0 else { continue }
                    let seen = RoutePrivacy.visible(step, places: places).reduce(0) { $0 + RouteMatch.length($1) }
                    seconds += min(1, seen / length) * (track.times[i] - track.times[i - 1])
                }
            }
            from = to
        }
        drawnS = track.isTimed && !lines.isEmpty ? seconds : nil
        isCut = drawnM < wholeM - 1
    }
}

/// A spot where many sessions begin or end: likely the wearer's door, and worth marking as a private place.
public enum UsualSpot {
    public struct Session: Equatable, Sendable {
        public var id: String
        public var day: String
        public var start: RouteFix, end: RouteFix
        public init(id: String, day: String, start: RouteFix, end: RouteFix) { self.id = id; self.day = day; self.start = start; self.end = end }
    }

    public struct Spot: Codable, Equatable, Sendable {
        public var lat: Double, lon: Double
        /// Sessions that begin or end there, and on how many days.
        public var sessions: Int, days: Int
    }

    /// Assumptions, every one. A phone finds the door to some fifty metres, and people start their watch at the corner.
    static let reachM = 150.0
    static let leastDays = 5, leastShare = 1.0 / 3
    /// Looked at, days.
    public static let window = 180

    /// The spot the session `about` begins or ends at, when many others do too. nil when it is marked already or the wearer
    /// said it is no private place (`declined`).
    public static func suggest(about: Session, among all: [Session], marked: [PrivacyPlace], declined: [RouteFix]) -> Spot? {
        func far(_ a: RouteFix, _ b: RouteFix) -> Double { RouteMatch.length([a, b]) }
        let others = all.filter { $0.id != about.id } + [about]
        var best: Spot?
        for end in [about.start, about.end] {
            var near: [RouteFix] = [], days = Set<String>(), count = 0
            for s in others {
                let hits = [s.start, s.end].filter { far($0, end) <= reachM }
                if hits.isEmpty { continue }
                near += hits; days.insert(s.day); count += 1
            }
            guard days.count >= leastDays, Double(count) >= leastShare * Double(others.count) else { continue }
            let middle = RouteFix(lat: median(near.map(\.lat)), lon: median(near.map(\.lon)))
            let covered = marked.contains { far(RouteFix(lat: $0.lat, lon: $0.lon), middle) <= max(reachM, $0.radiusM / 2) }
            guard !covered, !declined.contains(where: { far($0, middle) <= 2 * reachM }) else { continue }
            if count > best?.sessions ?? 0 { best = Spot(lat: middle.lat, lon: middle.lon, sessions: count, days: days.count) }
        }
        return best
    }

    private static func median(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
}
