import Foundation

/// The day page: a line through the day that is the wearer's own pulse, and the rows that stand along it.
///
/// The line has one value per five minutes. Its level is `HeartRateColorScale`'s, so a pulse reads the same here as on
/// every curve; how a level looks (ember, a thread of light, strokes, a plain line) is the theme's `trail`. The rows cover
/// the day once, in order: what happened, the empty stretches in between, where something can be logged, and now. Both
/// phones draw them as they come, so the same day has the same rows, heights and tap times on both.
///
/// Analysis migration required: no. Nothing is stored; every figure is a stored reading or an average of some.
public enum DayTrail {
    public static let step = 300

    // MARK: The line

    public enum State: String, Sendable, Codable {
        case awake, asleep
        /// Nothing was measured: a gap, never a calm pulse.
        case silent
        /// Still to come.
        case ahead
    }

    public struct Point: Equatable, Sendable {
        public let ts: Int
        /// 0 (resting pulse) to 5; nil where nothing was measured or the time has not come.
        public let level: Double?
        public let state: State
    }

    /// `samples` are banked averages in time order; `asleep` the nights and naps.
    public static func points(samples: [(ts: Int, bpm: Double)], asleep: [ClosedRange<Int>], from: Int, to: Int, now: Int,
                              anchors: [Double]) -> [Point] {
        guard to > from else { return [] }
        var sums: [Int: (Double, Double)] = [:]
        for s in samples where s.ts >= from && s.ts < to && s.bpm > 0 {
            let slot = (s.ts - from) / step
            let have = sums[slot] ?? (0, 0)
            sums[slot] = (have.0 + s.bpm, have.1 + 1)
        }
        return stride(from: 0, to: (to - from + step - 1) / step, by: 1).map { slot in
            let ts = from + slot * step
            guard ts < now else { return Point(ts: ts, level: nil, state: .ahead) }
            // The neighbours count a little, so the line swells instead of jumping.
            var sum = 0.0, weight = 0.0
            for (offset, w) in [(-1, 0.5), (0, 1.0), (1, 0.5)] {
                if let have = sums[slot + offset], offset == 0 || sums[slot] != nil { sum += have.0 / have.1 * w; weight += w }
            }
            guard weight > 0 else { return Point(ts: ts, level: nil, state: .silent) }
            return Point(ts: ts, level: HeartRateColorScale.level(bpm: sum / weight, anchors: anchors),
                         state: asleep.contains { $0.contains(ts) } ? .asleep : .awake)
        }
    }

    // MARK: The rows

    public struct Item: Equatable, Sendable {
        public let id: String
        public let start: Int
        /// Nil for a moment.
        public let end: Int?
        public init(id: String, start: Int, end: Int?) { self.id = id; self.start = start; self.end = end }
    }

    public enum Kind: Equatable, Sendable {
        case item(String)
        /// Nothing stands here: a tap logs or plans at that time.
        case free
        case now
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let kind: Kind
        /// The stretch of the line that runs through this row.
        public let from: Int, to: Int
        /// The time has not come yet.
        public let ahead: Bool
        /// At least this tall, in points; a row with more to say grows.
        public let minHeight: Double

        public var itemId: String? { if case .item(let id) = kind { return id }; return nil }
        public var id: String {
            switch kind {
            case .item(let id): return "item-" + id
            case .free: return "free-\(from)"
            case .now: return "now"
            }
        }
    }

    /// An empty stretch shorter than this belongs to the row before it.
    static let shortestFree = 45 * 60
    /// How long a moment is given on the line.
    static let momentSpan = 15 * 60
    /// The height of an hour something lasts, and of an empty one.
    static let hourHeight = 64.0, freeHourHeight = 26.0
    static let shortest = 52.0, shortestFreeHeight = 40.0
    static let tallest = 240.0, tallestFree = 180.0

    public static func rows(items: [Item], from: Int, to: Int, now: Int) -> [Row] {
        guard to > from else { return [] }
        // Every anchor on the line, in order. Something that began before the day begins with it.
        enum Mark { case item(Item), now }
        var marks: [(at: Int, order: Int, id: String, mark: Mark)] = items
            .filter { ($0.end ?? $0.start) >= from && $0.start < to }
            .map { (max(from, $0.start), 0, $0.id, .item($0)) }
        if now >= from, now < to { marks.append((now, 1, "", .now)) }
        marks.sort { ($0.at, $0.order, $0.id) < ($1.at, $1.order, $1.id) }

        var rows: [Row] = []
        func free(_ a: Int, _ b: Int) {
            let hours = Double(b - a) / 3600
            rows.append(Row(kind: .free, from: a, to: b, ahead: a >= now, minHeight: min(tallestFree, max(shortestFreeHeight, hours * freeHourHeight))))
        }
        if let first = marks.first?.at {
            if first > from { free(from, first) }
        } else {
            free(from, to)
        }
        var reached = from
        for (index, entry) in marks.enumerated() {
            let next = index + 1 < marks.count ? marks[index + 1].at : to
            let kind: Kind, spoken: Int, height: Double
            switch entry.mark {
            case .now:
                kind = .now; spoken = entry.at; height = 0
            case .item(let item):
                kind = .item(item.id)
                spoken = item.end ?? item.start + momentSpan
                height = min(tallest, max(shortest, Double((item.end ?? item.start) - item.start) / 3600 * hourHeight))
            }
            reached = max(reached, spoken)
            // Now has no length of its own, so whatever follows it stands on its own row.
            let isNow = kind == .now
            let end = min(next, isNow ? entry.at : max(entry.at, reached))
            let gap = next - end
            let absorbs = gap > 0 && gap < shortestFree && !isNow
            rows.append(Row(kind: kind, from: entry.at, to: absorbs ? next : end, ahead: !isNow && entry.at > now, minHeight: height))
            if gap > 0, !absorbs { free(end, next) }
        }
        return rows
    }

    /// The quarter hour a tap at `share` (0 top, 1 bottom) of an empty row means.
    public static func moment(in row: Row, at share: Double) -> Int {
        let quarter = 900.0
        let raw = Double(row.from) + min(1, max(0, share)) * Double(row.to - row.from)
        return min(row.to, max(row.from, Int((raw / quarter).rounded() * quarter)))
    }

    // MARK: The window

    /// A day runs from falling asleep to falling asleep, else from midnight to midnight. `nights` are main sleeps.
    public static func window(midnight: Int, nextMidnight: Int, nights: [ClosedRange<Int>]) -> ClosedRange<Int> {
        let night = nights.filter { $0.upperBound > midnight && $0.upperBound <= midnight + 18 * 3600 && $0.lowerBound < midnight + 12 * 3600 }
            .max { $0.count < $1.count }
        let start = night?.lowerBound ?? midnight
        // The next night starts this evening or before the next morning is out.
        let next = nights.filter { $0.lowerBound >= max(midnight + 18 * 3600, night?.upperBound ?? 0) && $0.lowerBound < nextMidnight + 8 * 3600 }
            .map(\.lowerBound).min()
        return start...max(start + 1, next ?? nextMidnight)
    }

    // MARK: Around an entry

    public struct Around: Equatable, Sendable {
        public let before: Int?, during: Int?, after: Int?
        public var isEmpty: Bool { before == nil && during == nil && after == nil }
    }

    /// The average pulse in the half hour before, during and in the half hour after, each only where at least half of
    /// it was measured. A statement of what was, never of why.
    public static func around(start: Int, end: Int?, samples: [(ts: Int, bpm: Double)], now: Int) -> Around {
        func mean(_ a: Int, _ b: Int) -> Int? {
            guard b > a, b <= now else { return nil }
            let found = samples.filter { $0.ts >= a && $0.ts < b && $0.bpm > 0 }.map(\.bpm)
            guard !found.isEmpty, Double(found.count * step) >= Double(b - a) / 2 else { return nil }
            return Int((found.reduce(0, +) / Double(found.count)).rounded())
        }
        let half = 1800, last = end ?? start
        return Around(before: mean(start - half, start), during: end.flatMap { mean(start, $0) }, after: mean(last, last + half))
    }
}
