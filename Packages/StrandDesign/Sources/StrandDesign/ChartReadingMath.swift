import Foundation

/// A silence of a chart as it is drawn and read: `StrandCore.ChartGapRule` decides it, the app words it, a chart only
/// draws it. Positions are in the chart's own x units (Unix seconds for a chart over time).
public struct ChartGapMark: Equatable, Sendable {
    public let from: Double
    public let to: Double
    /// Short: drawn in dashes from reading to reading and read as an estimate. A longer one stays empty.
    public let isEstimated: Bool
    /// What touching it says: "estimated", "Strap not worn", "No data".
    public let note: String
    /// The distance of two readings, so every missing one inside a short gap can be read. Nil reads the gap as one.
    public let step: Double?

    public init(from: Double, to: Double, isEstimated: Bool, note: String, step: Double? = nil) {
        self.from = from
        self.to = to
        self.isEstimated = isEstimated
        self.note = note
        self.step = step
    }
}

/// One place of a chart a finger can stop at: a reading, an estimated place inside a short gap, or an empty stretch.
public struct ChartSpot: Equatable, Sendable {
    /// Where the line through it stands.
    public let at: Double
    /// The stretch it answers for; a reading answers for its own place alone.
    public let from: Double
    public let to: Double
    public let value: Double?
    /// The reading's index in the series the chart was given; nil inside a gap.
    public let point: Int?
    public let note: String?

    /// The same place without a value, where a chart marks the values itself.
    public var unvalued: ChartSpot { ChartSpot(at: at, from: at, to: at, value: nil, point: point, note: nil) }

    /// The same place in the middle of its day, for a bar that stands on a whole day.
    public var atNoon: ChartSpot {
        ChartSpot(at: at + 43_200, from: from + 43_200, to: to + 43_200, value: value, point: point, note: note)
    }
}

/// The arithmetic of reading a chart, the same for every chart and pinned by the same cases on Android
/// (`ForgeChartReadingMath`).
public enum ChartReadingMath {
    /// The places of a series, oldest first. `points` are ascending.
    public static func spots(_ points: [(at: Double, value: Double)], gaps: [ChartGapMark] = []) -> [ChartSpot] {
        var out = points.enumerated().map { i, p in
            ChartSpot(at: p.at, from: p.at, to: p.at, value: p.value, point: i, note: nil)
        }
        guard !gaps.isEmpty else { return out }
        for gap in gaps where gap.to > gap.from {
            let a = points.last { $0.at <= gap.from }, b = points.first { $0.at >= gap.to }
            guard gap.isEstimated, let a, let b, b.at > a.at else {
                out.append(ChartSpot(at: (gap.from + gap.to) / 2, from: gap.from, to: gap.to, value: nil, point: nil, note: gap.note))
                continue
            }
            let missing = gap.step.map { max(1, min(24, Int(((gap.to - gap.from) / $0).rounded()) - 1)) } ?? 1
            let width = (gap.to - gap.from) / Double(missing + 1)
            for i in 1...missing {
                let at = gap.from + width * Double(i)
                let share = (at - a.at) / (b.at - a.at)
                out.append(ChartSpot(at: at, from: at - width / 2, to: at + width / 2, value: a.value + (b.value - a.value) * share,
                                     point: nil, note: gap.note))
            }
        }
        return out.sorted { $0.at < $1.at }
    }

    /// The place at `x`. An empty stretch answers for its middle nine tenths, so the readings at its ends stay easy to
    /// hit; everywhere else the nearest one does, the earlier of two as near.
    public static func spot(at x: Double, in spots: [ChartSpot]) -> Int? {
        guard !spots.isEmpty, x.isFinite else { return nil }
        var low = 0, high = spots.count
        while low < high {
            let middle = (low + high) / 2
            if spots[middle].at < x { low = middle + 1 } else { high = middle }
        }
        let around = [low - 1, low].filter(spots.indices.contains)
        if let empty = around.first(where: { i in
            let s = spots[i], edge = (s.to - s.from) / 20
            return s.value == nil && s.to > s.from && x > s.from + edge && x < s.to - edge
        }) { return empty }
        func distance(_ i: Int) -> Double {
            let s = spots[i]
            return s.value == nil ? max(0, s.from - x, x - s.to) + (s.to - s.from) / 20 : abs(s.at - x)
        }
        return around.min { distance($0) < distance($1) }
    }

    /// The slot of `count` equal ones under `x`, for bars and for charts whose days are places in a row. `inset` is what
    /// the axis takes before the first one, on the leading side.
    public static func slot(at x: Double, width: Double, inset: Double = 0, count: Int, rightToLeft: Bool = false) -> Int? {
        guard count > 0, width > inset, x.isFinite else { return nil }
        let leading = rightToLeft ? width - x : x
        return min(max(Int(((leading - inset) / (width - inset) * Double(count)).rounded(.down)), 0), count - 1)
    }

    /// The point of `count` evenly spread from edge to edge nearest `x`, for a line that starts and ends at the borders.
    public static func edgePoint(at x: Double, width: Double, inset: Double = 0, count: Int, rightToLeft: Bool = false) -> Int? {
        guard count > 0, width > inset, x.isFinite else { return nil }
        guard count > 1 else { return 0 }
        let leading = rightToLeft ? width - x : x
        return min(max(Int(((leading - inset) / (width - inset) * Double(count - 1)).rounded()), 0), count - 1)
    }

    /// What a move is felt as: the hold took, one step, or an end of the chart. Nil when nothing changed.
    public static func felt(from old: Int?, to new: Int, count: Int) -> StrandHaptic? {
        guard old != new else { return nil }
        guard old != nil else { return .engage }
        return new == 0 || new == count - 1 ? .edge : .tick
    }

    /// The place one swipe up or down of VoiceOver asks for, starting from the newest.
    public static func stepped(from index: Int?, by step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(max((index ?? count - 1) + step, 0), count - 1)
    }
}
