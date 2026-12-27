import Foundation

// MARK: - The line of a workout picture somebody else will see
//
// `HiddenGround` says what is hidden: the places the wearer marked, and the start, the end and every stay even when nothing is marked.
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

    /// A shorter piece says nothing and looks like a mistake.
    public static let leastPieceM = 100.0

    public init(_ track: RouteTrack, hiding places: [PrivacyPlace], toleranceM: Double = 5) {
        lines = []; drawnM = 0; wholeM = track.meters
        var seconds = 0.0, from = 0
        for to in track.breaks + [track.fixes.count] {
            for piece in RoutePrivacy.visible(Array(track.fixes[from..<max(from, to)]), places: places) where RouteMatch.length(piece) >= Self.leastPieceM {
                drawnM += RouteMatch.length(piece)
                lines += RoutePrivacy.forSharing(piece, places: places, toleranceM: toleranceM)
            }
            if track.isTimed { seconds += Self.seconds(track, from + 1..<max(from + 1, to), hiding: places) }
            from = to
        }
        drawnS = track.isTimed && !lines.isEmpty ? seconds : nil
        isCut = drawnM < wholeM - 1
    }

    /// The time of the pieces that are drawn, step by step: the share of each step that is seen, and nothing of a piece too short to draw.
    private static func seconds(_ track: RouteTrack, _ steps: Range<Int>, hiding places: [PrivacyPlace]) -> Double {
        var sum = 0.0, meters = 0.0, time = 0.0
        func close() { if meters >= leastPieceM { sum += time }; meters = 0; time = 0 }
        for i in steps {
            let step = [track.fixes[i - 1], track.fixes[i]], length = RouteMatch.length(step)
            guard length > 0 else { time += track.times[i] - track.times[i - 1]; continue }
            let seen = RoutePrivacy.visible(step, places: places)
            if seen.isEmpty { close(); continue }
            for (n, part) in seen.enumerated() {
                if n > 0 || part[0] != step[0] { close() }
                let m = RouteMatch.length(part)
                meters += m; time += min(1, m / length) * (track.times[i] - track.times[i - 1])
            }
            if seen.last?.last != step[1] { close() }
        }
        close()
        return sum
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
        public var fix: RouteFix { RouteFix(lat: lat, lon: lon) }
    }

    /// Assumptions, every one. A phone finds the door to some fifty metres, and people start their watch at the corner.
    static let reachM = 150.0
    static let leastDays = 5, leastShare = 1.0 / 3
    /// Looked at, days.
    public static let window = 180

    /// Every spot many sessions begin or end at, the most used first, without the ones the wearer said are no private place (`declined`).
    public static func all(_ sessions: [Session], declined: [RouteFix] = []) -> [Spot] {
        var out: [Spot] = [], open = sessions.flatMap { s in [s.start, s.end] }
        // A third of all sessions at least, so there cannot be many; the bound only ends a search among odd data.
        while out.count < 8, !open.isEmpty {
            let found = open.compactMap { spot(around: $0, sessions) }.max { ($0.sessions, $1.lat, $1.lon) < ($1.sessions, $0.lat, $0.lon) }
            guard let found else { break }
            out.append(found)
            open.removeAll { far($0, found.fix) <= 2 * reachM }
        }
        return out.filter { s in !declined.contains { far($0, s.fix) <= 2 * reachM } }
    }

    /// The spot to ask about before a line is shared: one of the usual spots (`all`) that the line begins at, ends at or passes. nil when it is
    /// marked already.
    public static func suggest(on line: [RouteFix], among spots: [Spot], marked: [PrivacyPlace]) -> Spot? {
        spots.first { s in
            passes(line, s) && !marked.contains { far(RouteFix(lat: $0.lat, lon: $0.lon), s.fix) <= max(reachM, $0.radiusM / 2) }
        }
    }

    public static func passes(_ line: [RouteFix], _ s: Spot) -> Bool {
        line.contains { far($0, s.fix) <= reachM } || zip(line, line.dropFirst()).contains { RouteMatch.distance(s.fix, toSegment: $0, $1) <= reachM }
    }

    private static func far(_ a: RouteFix, _ b: RouteFix) -> Double { RouteMatch.distance(a, b) }

    private static func spot(around end: RouteFix, _ sessions: [Session]) -> Spot? {
        var near: [RouteFix] = [], days = Set<String>(), count = 0
        for s in sessions {
            let hits = [s.start, s.end].filter { far($0, end) <= reachM }
            if hits.isEmpty { continue }
            near += hits; days.insert(s.day); count += 1
        }
        guard days.count >= leastDays, Double(count) >= leastShare * Double(sessions.count) else { return nil }
        return Spot(lat: median(near.map(\.lat)), lon: median(near.map(\.lon)), sessions: count, days: days.count)
    }

    private static func median(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
}
