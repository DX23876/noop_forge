import Foundation

// MARK: - The fastest kilometre, five kilometres, marathon ... inside any session
//
// Read from the cleaned way (`RouteTrack`). The clock runs through every stop and pause, so standing still never makes a
// time faster. One session holds at most one place per distance.
//
// Analysis migration required: no. The cached form (`routeDigest`) is rebuilt from the routes.

public enum BestTimes {

    /// The fastest time over one distance inside one session.
    public struct Mark: Codable, Equatable, Hashable, Sendable {
        public var distanceM: Double
        public var seconds: Double
        /// When it began, unix seconds.
        public var startTs: Double
        public init(distanceM: Double, seconds: Double, startTs: Double) {
            self.distanceM = distanceM; self.seconds = seconds; self.startTs = startTs
        }
    }

    public static let runningM = [1_000, 1_609.344, 5_000, 10_000, RunTime.halfM, RunTime.marathonM]
    public static let cyclingM: [Double] = [5_000, 10_000, 20_000, 40_000, 100_000]

    /// The distances of a sport; none for a sport without best times.
    public static func distances(_ family: PlannedDay.Family) -> [Double] {
        switch family { case .running: return runningM; case .cycling: return cyclingM; default: return [] }
    }

    /// The highest mean speed believed, metres per second. Running: a little above the best anybody ran in 2026 over each
    /// distance (2:11 for 1 km, 3:42 for the mile, 56:51 for the half, 1:59:30 for the marathon). Cycling: assumption,
    /// room for a long descent. Anything faster is a wrong position or a car, not a record.
    static func limit(_ distanceM: Double, _ family: PlannedDay.Family) -> Double {
        if family == .cycling { return distanceM <= 5_000 ? 21 : (distanceM <= 20_000 ? 18.5 : 16.5) }
        switch distanceM { case ...1_000: return 7.8; case ...2_000: return 7.4; case ...5_000: return 6.8; case ...10_000: return 6.5; default: return 6.3 }
    }

    /// A whole session this much shorter than a distance still counts for it, its time scaled up to the full distance:
    /// a measured ten kilometre race reads a little short from satellites. Assumption.
    static let maxShort = 0.015

    public static func marks(_ track: RouteTrack, family: PlannedDay.Family) -> [Mark] {
        distances(family).compactMap { mark(track, distanceM: $0, family: family) }
    }

    static func mark(_ t: RouteTrack, distanceM d: Double, family: PlannedDay.Family) -> Mark? {
        guard t.isTimed, let start = t.times.first, let end = t.times.last, end > start else { return nil }
        var best: Mark?
        func offer(_ from: Double, _ to: Double) {
            let s = to - from
            guard s > 0, best.map({ s < $0.seconds }) ?? true else { return }
            best = Mark(distanceM: d, seconds: s, startTs: from)
        }
        if t.meters >= d {
            // Time grows evenly between two points, so the fastest stretch begins or ends at one of them.
            for i in t.along.indices {
                if t.along[i] + d <= t.meters { offer(t.times[i], arrival(t, t.along[i] + d)) }
                if t.along[i] >= d { offer(departure(t, t.along[i] - d), t.times[i]) }
            }
        } else if t.meters >= d * (1 - maxShort) {
            offer(start, start + (end - start) * d / t.meters)
        }
        return best.flatMap { d / $0.seconds <= limit(d, family) ? $0 : nil }
    }

    /// When a distance was first reached.
    static func arrival(_ t: RouteTrack, _ meters: Double) -> Double {
        guard let j = RouteTrack.firstIndex(in: t.along, atLeast: meters), j > 0 else { return t.times[meters <= 0 ? 0 : t.times.count - 1] }
        return time(t, j, meters)
    }

    /// When a distance was last left: after a break at the same metre, the later time.
    static func departure(_ t: RouteTrack, _ meters: Double) -> Double {
        guard var j = RouteTrack.firstIndex(in: t.along, atLeast: meters) else { return t.times[t.times.count - 1] }
        if t.along[j] > meters { return j == 0 ? t.times[0] : time(t, j, meters) }
        while j + 1 < t.along.count, t.along[j + 1] <= meters { j += 1 }
        return t.times[j]
    }

    private static func time(_ t: RouteTrack, _ j: Int, _ meters: Double) -> Double {
        let span = t.along[j] - t.along[j - 1]
        return span > 0 ? t.times[j - 1] + (t.times[j] - t.times[j - 1]) * (meters - t.along[j - 1]) / span : t.times[j]
    }

    // MARK: Places

    /// One session with its marks.
    public struct Entry: Equatable, Sendable {
        public var id: String
        public var day: String
        public var startTs: Int
        public var family: PlannedDay.Family
        public var marks: [Mark]
        public init(id: String, day: String, startTs: Int, family: PlannedDay.Family, marks: [Mark]) {
            self.id = id; self.day = day; self.startTs = startTs; self.family = family; self.marks = marks
        }
    }

    public struct Place: Codable, Equatable, Sendable {
        /// 1, 2 or 3. Equal times share a place.
        public var place: Int
        public var sessionId: String
        public var day: String
        public var seconds: Double
        /// When the stretch began, unix seconds.
        public var startTs: Double
    }

    public struct Board: Codable, Equatable, Sendable {
        public var distanceM: Double
        public var places: [Place]
        /// Sessions long enough for the distance.
        public var sessions: Int
    }

    /// First, second and third place for every distance of a sport; distances never covered are left out. Times are
    /// compared in whole seconds, as they are shown; of two equal ones the earlier stands first.
    public static func boards(_ entries: [Entry], family: PlannedDay.Family) -> [Board] {
        let mine = entries.filter { $0.family == family }
        return distances(family).compactMap { d in
            let all = mine.compactMap { e in e.marks.first { $0.distanceM == d }.map { (e, $0, $0.seconds.rounded()) } }
                .sorted { ($0.2, $0.0.startTs) < ($1.2, $1.0.startTs) }
            guard !all.isEmpty else { return nil }
            let places = all.map { x in
                Place(place: 1 + all.filter { $0.2 < x.2 }.count, sessionId: x.0.id, day: x.0.day, seconds: x.2, startTs: x.1.startTs)
            }
            return Board(distanceM: d, places: Array(places.filter { $0.place <= 3 }.prefix(3)), sessions: all.count)
        }
    }
}
