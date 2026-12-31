import Foundation

// MARK: - All the ways the wearer has taken
//
// The list behind "Your routes": every way once, however often it was taken and in whatever direction, by the same rule as the
// suggestions for a session (`OwnRoutes.grouped`).
//
// Analysis migration required: no. Computed when shown.

extension OwnRoutes {
    /// The first of `lines` that is the same way, in either direction and from whichever door, or nil.
    public static func index(of line: [RouteFix], in lines: [[RouteFix]]) -> Int? {
        guard line.count >= 2 else { return nil }
        let own = Shape(line)
        return lines.firstIndex { $0.count >= 2 && Shape($0).isSame(own) }
    }

    public struct Own: Codable, Equatable, Sendable, Identifiable {
        /// The last session on it ("device|start|sport"): its line is the one drawn, and it names the way when it is followed.
        public var sessionId: String
        public var family: PlannedDay.Family
        public var distanceM: Double
        /// The middle of what was measured on it; nil when it never was.
        public var climbM: Double?
        public var lastDay: String
        public var times: Int
        /// It ends where it began, within `loopGapM`.
        public var isLoop: Bool
        /// Simplified for drawing.
        public var line: [RouteFix]
        public var id: String { sessionId }
    }

    /// What one point of a small drawing covers, metres. Assumption.
    static let drawnDetailM = 8.0

    /// The often used first, among equals the newest.
    public static func own(_ past: [Past], family: PlannedDay.Family) -> [Own] {
        let newest = past.filter { $0.track.meters >= RouteMatch.minMeters && $0.track.fixes.count >= 2 }.sorted { $0.startTs > $1.startTs }
        return grouped(newest).sorted { ($0.all.count, $0.last.startTs) > ($1.all.count, $1.last.startTs) }.map { g in
            let line = g.last.track.fixes
            return Own(sessionId: g.last.id, family: family, distanceM: g.meters, climbM: g.climbM, lastDay: g.last.day, times: g.all.count,
                       isLoop: RouteMatch.distance(line[0], line[line.count - 1]) <= loopGapM, line: RouteMatch.simplified(line, toleranceM: drawnDetailM))
        }
    }
}
