import Foundation

// Region.swift: the ways of one region as a graph, small on disk and in memory, and the file it comes from.
//
// The file, version 1. Numbers are LEB128 varints, signed ones zigzag. Nodes are sorted along a Z curve, so neighbours in the
// file are neighbours on the ground and most differences take one or two bytes.
//
//   "NFWAYS1\n"  nodes  edges  shapeBytes
//   nodes        dLat dLon (1e-5 degrees, about a metre)  dHeight (metres)
//   edges        dA  B-A  [kind | surface << 4]  [access | hasTurns << 3 | hasShape << 4]  length (decimetres)
//                turns?   count, dHeight …   the heights in between where the way turns from up to down
//                shape?   bytes of its shape
//   shapes       count, dLat dLon …          the points between the two ends

public enum WayKind: UInt8, CaseIterable, Sendable {
    case path, footway, track, cycleway, pedestrian, livingStreet, residential, service, unclassified, tertiary, secondary, primary, steps, bridleway, unknown
    /// A road one would rather not run or ride along.
    public var isBigRoad: Bool { self == .secondary || self == .primary }
}

public enum WaySurface: UInt8, CaseIterable, Sendable {
    case unknown, paved, stones, gravel, dirt
}

public struct WayAccess: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let foot = WayAccess(rawValue: 1)
    /// Riding from the first end to the second, and back.
    public static let ride = WayAccess(rawValue: 2)
    public static let rideBack = WayAccess(rawValue: 4)
    var reversed: WayAccess {
        var out = intersection(.foot)
        if contains(.ride) { out.insert(.rideBack) }
        if contains(.rideBack) { out.insert(.ride) }
        return out
    }
}

/// A point in 1e-5 degrees.
public struct WayPoint: Hashable, Sendable {
    public var lat: Int32, lon: Int32
    public init(lat: Int32, lon: Int32) { self.lat = lat; self.lon = lon }
    public init(_ lat: Double, _ lon: Double) { self.lat = Int32((lat * 1e5).rounded()); self.lon = Int32((lon * 1e5).rounded()) }
    static let metersPerUnit = 1.11195
    public func meters(to o: WayPoint) -> Double {
        let dy = Double(o.lat - lat), dx = Double(o.lon - lon) * cos(Double(lat + o.lat) / 2 * 1e-5 * .pi / 180)
        return (dx * dx + dy * dy).squareRoot() * Self.metersPerUnit
    }
}

public final class Region: @unchecked Sendable {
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
            var r = Reader(shapes, at: Int(shapeStart[e]))
            for _ in 0..<r.count() {
                let last = line[line.count - 1]
                line.append(WayPoint(lat: last.lat + Int32(r.signed()), lon: last.lon + Int32(r.signed())))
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

    // MARK: The file

    static let magic = Array("NFWAYS1\n".utf8)

    public func encoded() -> Data {
        var w = Writer()
        w.bytes += Self.magic
        w.count(nodeCount); w.count(edgeCount); w.count(shapes.count)
        var last = WayPoint(lat: 0, lon: 0), height = 0
        for i in 0..<nodeCount {
            w.signed(Int(points[i].lat - last.lat)); w.signed(Int(points[i].lon - last.lon)); w.signed(Int(heights[i]) - height)
            last = points[i]; height = Int(heights[i])
        }
        var a = 0
        for e in 0..<edgeCount {
            let mine = Int(from[e]), inner = Int(turnStart[e])..<Int(turnStart[e + 1]), shape = Int(shapeStart[e + 1] - shapeStart[e])
            w.count(mine - a); w.signed(Int(to[e]) - mine)
            w.bytes.append(kinds[e] | surfaces[e] << 4)
            w.bytes.append(access[e] | (inner.isEmpty ? 0 : 8) | (shape == 0 ? 0 : 16))
            w.count(Int((meters[e] * 10).rounded()))
            if !inner.isEmpty {
                w.count(inner.count)
                var h = Int(heights[mine])
                for i in inner { w.signed(Int(turns[i]) - h); h = Int(turns[i]) }
            }
            if shape > 0 { w.count(shape) }
            a = mine
        }
        w.bytes += shapes
        return Data(w.bytes)
    }

    public enum Problem: Error { case notARegion, damaged }

    public init(_ data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.starts(with: Self.magic) else { throw Problem.notARegion }
        var r = Reader(bytes, at: Self.magic.count)
        let nodes = r.count(), edges = r.count(), shapeBytes = r.count()
        // Every node takes three bytes at least and every edge five: a damaged count cannot ask for more memory than the file is long.
        guard !r.failed, nodes >= 0, edges >= 0, shapeBytes >= 0, nodes <= bytes.count / 3, edges <= bytes.count / 5, shapeBytes <= bytes.count else { throw Problem.damaged }
        points.reserveCapacity(nodes); heights.reserveCapacity(nodes)
        var last = WayPoint(lat: 0, lon: 0), height = 0
        for _ in 0..<nodes {
            last = WayPoint(lat: last.lat &+ Int32(truncatingIfNeeded: r.signed()), lon: last.lon &+ Int32(truncatingIfNeeded: r.signed()))
            height += r.signed()
            points.append(last); heights.append(Int16(truncatingIfNeeded: height))
        }
        for keep in [\Region.from, \.to] { self[keyPath: keep].reserveCapacity(edges) }
        meters.reserveCapacity(edges); kinds.reserveCapacity(edges); surfaces.reserveCapacity(edges); access.reserveCapacity(edges)
        turnStart.reserveCapacity(edges + 1); shapeStart.reserveCapacity(edges + 1)
        var a = 0, shape = 0
        for _ in 0..<edges {
            a += r.count()
            let b = a + r.signed()
            let kind = r.byte(), flags = r.byte(), length = r.count()
            guard !r.failed, a < nodes, b >= 0, b < nodes, Int(kind & 15) < WayKind.allCases.count, Int(kind >> 4) < WaySurface.allCases.count else { throw Problem.damaged }
            from.append(Int32(a)); to.append(Int32(b)); kinds.append(kind & 15); surfaces.append(kind >> 4); access.append(flags & 7)
            meters.append(Float(length) / 10)
            if flags & 8 != 0 {
                var h = Int(heights[a])
                let n = r.count()
                guard n <= bytes.count else { throw Problem.damaged }
                for _ in 0..<n where !r.failed { h += r.signed(); turns.append(Int16(truncatingIfNeeded: h)) }
            }
            if flags & 16 != 0 { shape += r.count() }
            guard shape <= shapeBytes else { throw Problem.damaged }
            turnStart.append(Int32(turns.count)); shapeStart.append(Int32(shape))
        }
        guard !r.failed, r.at + shapeBytes == bytes.count, shape == shapeBytes else { throw Problem.damaged }
        shapes = Array(bytes[r.at...])
        link()
    }

    init() {}
}

struct Writer {
    var bytes: [UInt8] = []
    mutating func count(_ value: Int) {
        var v = UInt64(value)
        while v >= 128 { bytes.append(UInt8(v & 127) | 128); v >>= 7 }
        bytes.append(UInt8(v))
    }
    mutating func signed(_ value: Int) { count(value >= 0 ? value << 1 : (-value << 1) - 1) }
}

/// Reads varints; past the end it returns zero and says so in `failed`.
struct Reader {
    let bytes: [UInt8]
    var at: Int
    var failed = false
    init(_ bytes: [UInt8], at: Int) { self.bytes = bytes; self.at = at }
    @inline(__always) mutating func byte() -> UInt8 {
        guard at < bytes.count else { failed = true; return 0 }
        at += 1
        return bytes[at - 1]
    }
    @inline(__always) mutating func count() -> Int {
        var out = 0, shift = 0
        while shift < 35 {
            let b = byte()
            out |= Int(b & 127) << shift
            if b < 128 { return out }
            shift += 7
        }
        failed = true
        return 0
    }
    @inline(__always) mutating func signed() -> Int {
        let v = count()
        return v & 1 == 0 ? v >> 1 : -((v + 1) >> 1)
    }
}
