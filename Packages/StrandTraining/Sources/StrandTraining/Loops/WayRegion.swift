import Foundation

// WayRegion.swift: the ways of a piece of country as a graph, small in memory. Where it comes from: `WayRegionFile`.
//
// Analysis migration required: no.

public enum WayKind: UInt8, Codable, CaseIterable, Sendable {
    case path, footway, track, cycleway, pedestrian, livingStreet, residential, service, unclassified, tertiary, secondary, primary, steps, bridleway, unknown
    /// A road one would rather not run or ride along.
    public var isBigRoad: Bool { self == .secondary || self == .primary }
}

public enum WaySurface: UInt8, Codable, CaseIterable, Sendable {
    case unknown, paved, stones, gravel, dirt
}

public struct WayAccess: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let foot = WayAccess(rawValue: 1)
    /// Riding from the first end to the second, and back.
    public static let ride = WayAccess(rawValue: 2)
    public static let rideBack = WayAccess(rawValue: 4)
    /// Open, and closed at certain hours or seasons.
    public static let closedAtTimes = WayAccess(rawValue: 8)
    public var reversed: WayAccess {
        var out = intersection([.foot, .closedAtTimes])
        if contains(.ride) { out.insert(.rideBack) }
        if contains(.rideBack) { out.insert(.ride) }
        return out
    }
}

/// A point in 1e-5 degrees, about a metre.
public struct WayPoint: Hashable, Sendable {
    public var lat: Int32, lon: Int32
    public init(lat: Int32, lon: Int32) { self.lat = lat; self.lon = lon }
    /// A position outside the globe, or none at all, lands on its edge.
    public init(_ lat: Double, _ lon: Double) {
        func units(_ v: Double, _ most: Double) -> Int32 { v.isFinite ? Int32((min(most, max(-most, v)) * 1e5).rounded()) : 0 }
        self.lat = units(lat, 90); self.lon = units(lon, 180)
    }
    public static let metersPerUnit = 1.11195
    public var fix: RouteFix { RouteFix(lat: Double(lat) / 1e5, lon: Double(lon) / 1e5) }
    public func meters(to o: WayPoint) -> Double {
        let dy = Double(o.lat) - Double(lat), dx = (Double(o.lon) - Double(lon)) * cos((Double(lat) + Double(o.lat)) / 2 * 1e-5 * .pi / 180)
        return (dx * dx + dy * dy).squareRoot() * Self.metersPerUnit
    }

    public static func length(_ line: [WayPoint]) -> Double { zip(line, line.dropFirst()).reduce(0) { $0 + $1.0.meters(to: $1.1) } }

    /// Points along a line at even steps, both ends left out.
    public static func along(_ line: [WayPoint], every step: Double) -> [WayPoint] {
        var out: [WayPoint] = [], left = step
        for (a, b) in zip(line, line.dropFirst()) {
            let d = a.meters(to: b)
            var at = left
            while at < d {
                let f = at / d
                out.append(WayPoint(lat: a.lat + Int32(Double(b.lat - a.lat) * f), lon: a.lon + Int32(Double(b.lon - a.lon) * f)))
                at += step
            }
            left = at - d
        }
        return out
    }
}

public final class WayRegion: @unchecked Sendable {
    /// One way between two junctions, as the tool that makes region files hands it over.
    public struct Edge: Sendable {
        public var a: Int, b: Int
        public var kind: WayKind, surface: WaySurface, access: WayAccess, meters: Double
        /// The heights in between where the way turns from up to down.
        public var turns: [Int]
        /// The points between the two ends.
        public var line: [WayPoint]
        public init(a: Int, b: Int, kind: WayKind, surface: WaySurface, access: WayAccess, meters: Double, turns: [Int] = [], line: [WayPoint] = []) {
            self.a = a; self.b = b; self.kind = kind; self.surface = surface; self.access = access; self.meters = meters; self.turns = turns; self.line = line
        }
        var reversed: Edge { Edge(a: b, b: a, kind: kind, surface: surface, access: access.reversed, meters: meters, turns: turns.reversed(), line: line.reversed()) }
    }

    public internal(set) var points: [WayPoint] = []
    public internal(set) var heights: [Int16] = []
    // One entry an edge.
    var from: [Int32] = [], to: [Int32] = [], meters: [Float] = [], kinds: [UInt8] = [], surfaces: [UInt8] = [], access: [UInt8] = []
    /// Where the turning heights of an edge start in `turns`; one more entry than edges.
    var turnStart: [Int32] = [0], turns: [Int16] = []
    var shapeStart: [Int32] = [0], shapes: [UInt8] = []
    // Adjacency: the edges leaving a node, as `edge << 1 | 1 when walked from its second end`.
    var first: [Int32] = [], out: [Int32] = []

    public var nodeCount: Int { points.count }
    public var edgeCount: Int { from.count }
    public var kilometers: Double { meters.reduce(0) { $0 + Double($1) } / 1_000 }

    /// Bytes held in memory.
    public var memory: Int {
        points.count * 8 + heights.count * 2 + edgeCount * (4 + 4 + 4 + 3) + (turnStart.count + shapeStart.count + first.count + out.count) * 4 + turns.count * 2 + shapes.count
    }

    init() {}

    /// Sorts the junctions into the blocks of the file, and along a Z curve within a block, so that neighbours on the ground are neighbours in the file.
    public init(points raw: [WayPoint], heights rawHeights: [Int], edges: [Edge]) {
        precondition(raw.count == rawHeights.count)
        let order = raw.indices.map { (old: $0, block: WayRegionFile.Cell(raw[$0]), z: Self.zCurve(raw[$0])) }.sorted { ($0.block, $0.z, $0.old) < ($1.block, $1.z, $1.old) }
        var number = [Int](repeating: 0, count: raw.count)
        for (i, n) in order.enumerated() { number[n.old] = i; points.append(raw[n.old]); heights.append(Int16(clamping: rawHeights[n.old])) }
        let sorted = edges.map { e -> Edge in
            var e = e
            e.a = number[e.a]; e.b = number[e.b]
            return e.a <= e.b ? e : e.reversed
        }.sorted { ($0.a, $0.b, $0.meters, $0.line.count) < ($1.a, $1.b, $1.meters, $1.line.count) }
        for e in sorted {
            from.append(Int32(e.a)); to.append(Int32(e.b)); meters.append(Float((e.meters * 10).rounded() / 10))
            kinds.append(e.kind.rawValue); surfaces.append(e.surface.rawValue); access.append(e.access.rawValue)
            turns += e.turns.map { Int16(clamping: $0) }
            turnStart.append(Int32(turns.count))
            if !e.line.isEmpty {
                var w = ByteWriter(), last = points[e.a]
                w.count(e.line.count)
                for p in e.line { w.signed(Int(p.lat - last.lat)); w.signed(Int(p.lon - last.lon)); last = p }
                shapes += w.bytes
            }
            shapeStart.append(Int32(shapes.count))
        }
        link()
    }

    func link() {
        first = [Int32](repeating: 0, count: nodeCount + 1)
        for e in 0..<edgeCount { first[Int(from[e]) + 1] += 1; first[Int(to[e]) + 1] += 1 }
        for n in 0..<nodeCount { first[n + 1] += first[n] }
        var next = first
        out = [Int32](repeating: 0, count: edgeCount * 2)
        for e in 0..<edgeCount {
            out[Int(next[Int(from[e])])] = Int32(e << 1); next[Int(from[e])] += 1
            out[Int(next[Int(to[e])])] = Int32(e << 1 | 1); next[Int(to[e])] += 1
        }
    }

    @inline(__always) func start(_ step: Int32) -> Int32 { step & 1 == 0 ? from[Int(step >> 1)] : to[Int(step >> 1)] }
    @inline(__always) func end(_ step: Int32) -> Int32 { step & 1 == 0 ? to[Int(step >> 1)] : from[Int(step >> 1)] }

    /// The points of a step in the direction it is walked, both ends included.
    public func shape(_ step: Int32) -> [WayPoint] {
        let e = Int(step >> 1)
        var line = [points[Int(from[e])]]
        if shapeStart[e + 1] > shapeStart[e] {
            var r = ByteReader(shapes, at: Int(shapeStart[e]), end: Int(shapeStart[e + 1]))
            for _ in 0..<r.count() where !r.failed {
                let last = line[line.count - 1]
                line.append(WayPoint(lat: last.lat &+ Int32(truncatingIfNeeded: r.signed()), lon: last.lon &+ Int32(truncatingIfNeeded: r.signed())))
            }
        }
        line.append(points[Int(to[e])])
        return step & 1 == 0 ? line : line.reversed()
    }

    /// The heights along a step after its start: the turning points in between and its end.
    func heightsAhead(_ step: Int32) -> [Double] {
        let e = Int(step >> 1), inner = turns[Int(turnStart[e])..<Int(turnStart[e + 1])].map(Double.init)
        return (step & 1 == 0 ? inner : inner.reversed()) + [Double(heights[Int(end(step))])]
    }

    private static func zCurve(_ p: WayPoint) -> UInt64 {
        func spread(_ v: UInt32) -> UInt64 {
            var x = UInt64(v)
            x = (x | x << 16) & 0x0000_FFFF_0000_FFFF
            x = (x | x << 8) & 0x00FF_00FF_00FF_00FF
            x = (x | x << 4) & 0x0F0F_0F0F_0F0F_0F0F
            x = (x | x << 2) & 0x3333_3333_3333_3333
            return (x | x << 1) & 0x5555_5555_5555_5555
        }
        return spread(UInt32(bitPattern: p.lat &+ 9_000_000)) << 1 | spread(UInt32(bitPattern: p.lon &+ 18_000_000))
    }
}

extension WayRegion {
    /// The ways around a place to draw under a route, big roads apart from the rest. Seen from farther away the small ones are left out:
    /// they would only fill the picture. `most` lines at the most, the ones closest to the place first.
    public func drawing(around p: WayPoint, reach: Double, most: Int = 5_000) -> (roads: [[RouteFix]], ways: [[RouteFix]]) {
        let isFar = reach > 2_500, small: Set<WayKind> = [.footway, .service, .steps, .path, .unknown]
        var near: [(edge: Int32, away: Double, isRoad: Bool)] = []
        for e in 0..<edgeCount {
            let kind = WayKind(rawValue: kinds[e]) ?? .unknown
            if isFar, small.contains(kind) { continue }
            let away = min(points[Int(from[e])].meters(to: p), points[Int(to[e])].meters(to: p))
            guard away <= reach else { continue }
            near.append((Int32(e), away, kind.isBigRoad || kind == .tertiary))
        }
        if near.count > most { near = Array(near.sorted { $0.away < $1.away }.prefix(most)) }
        var roads: [[RouteFix]] = [], ways: [[RouteFix]] = []
        for n in near {
            let line = shape(n.edge << 1).map(\.fix)
            if n.isRoad { roads.append(line) } else { ways.append(line) }
        }
        return (roads, ways)
    }
}
