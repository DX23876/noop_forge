import Foundation

// WayRegionFile.swift: the file a region is loaded as.
//
// A region is large, so that nobody can be placed by the one they load, and a phone has little memory. So the file is cut into blocks of a tenth of a degree
// (about 11 km), and only those around the start are read. Everything carries a checksum; a file of a newer kind says so before anything else of it is read.
//
// Version 2. Numbers are LEB128 varints, signed ones zigzag; four byte numbers are little endian.
//
//   "NFWAYS"  version (one byte)  "\n"
//   header length (4)  header  its checksum (4)
//   header       id  date of the map data  south west north east (1e-5 degrees)
//                blocks, and for each: dRow dColumn  junctions ways shapeBytes  bytes  its checksum (4)
//   blocks, one after the other:
//     junctions  dLat dLon (1e-5 degrees, from the block's corner on)  dHeight (metres)
//     ways       dA  2 * zigzag(B - A) for a neighbour in this block, else 2 * (blocks ahead) + 1 and B's number there
//                [kind | surface << 4]  [access | hasTurns << 3 | hasShape << 4 | closedAtTimes << 5]  length (decimetres)
//                turns?   count, dHeight …     shape?   bytes of its shape
//     shapes     count, dLat dLon …            the points between the two ends
//
// Version 1 was the trial's and was never given out.
//
// Analysis migration required: no.

public struct WayRegionFile: Sendable {
    public static let version = 2
    static let magic = Array("NFWAYS".utf8)

    public enum Problem: String, Error, Codable, CaseIterable, Sendable {
        case notARegion
        /// Cut short, or a checksum does not fit.
        case damaged
        /// Made for a newer app.
        case tooNew
        /// Made for an older app; there is a newer file.
        case tooOld
    }

    struct Cell: Hashable, Comparable, Sendable {
        static let height: Int32 = 10_000, width: Int32 = 15_000
        var row: Int32, column: Int32
        init(row: Int32, column: Int32) { self.row = row; self.column = column }
        init(_ p: WayPoint) {
            func floor(_ v: Int32, _ by: Int32) -> Int32 { v >= 0 ? v / by : (v + 1) / by - 1 }
            row = floor(p.lat, Self.height); column = floor(p.lon, Self.width)
        }
        var corner: WayPoint { WayPoint(lat: row &* Self.height, lon: column &* Self.width) }
        static func < (a: Cell, b: Cell) -> Bool { (a.row, a.column) < (b.row, b.column) }
    }

    /// The outer edges of everything in the file.
    public struct Box: Codable, Equatable, Sendable {
        public var south: Double, west: Double, north: Double, east: Double
        public init(south: Double, west: Double, north: Double, east: Double) { self.south = south; self.west = west; self.north = north; self.east = east }
        public func contains(_ f: RouteFix) -> Bool { f.lat >= south && f.lat <= north && f.lon >= west && f.lon <= east }
        /// Metres to the nearest edge, negative outside.
        public func room(_ f: RouteFix) -> Double {
            let m = RouteMatch.metersPerDegree, c = cos(f.lat * .pi / 180)
            return min((f.lat - south) * m, (north - f.lat) * m, (f.lon - west) * m * c, (east - f.lon) * m * c)
        }
    }

    struct Block: Sendable { var cell: Cell, nodes: Int, edges: Int, shapeBytes: Int, bytes: Int, checksum: UInt32, at: Int }

    public let id: String
    /// The day of the map data, `yyyy-MM-dd`.
    public let date: String
    public let box: Box
    let blocks: [Block]
    let data: Data

    public var blockCount: Int { blocks.count }

    // MARK: Reading

    /// Reads the header only. Hand it mapped data (`.mappedIfSafe`) and only the blocks that are used come into memory.
    public init(_ data: Data) throws {
        func bytes(_ from: Int, _ n: Int) throws -> [UInt8] {
            guard n >= 0, from >= 0, from <= data.count - n else { throw Problem.damaged }
            let at = data.startIndex + from
            return [UInt8](data[at..<(at + n)])
        }
        guard data.count >= 8, Array(data.prefix(6)) == Self.magic else { throw Problem.notARegion }
        let found = Int(try bytes(6, 1)[0])
        // The trial's files had the digit here.
        guard found <= Self.version else { throw found == 0x31 ? Problem.tooOld : Problem.tooNew }
        guard found == Self.version else { throw Problem.tooOld }
        let length = Int(Self.four(try bytes(8, 4))), header = try bytes(12, length)
        guard Checksum.of(header) == Self.four(try bytes(12 + length, 4)) else { throw Problem.damaged }
        var r = ByteReader(header, at: 0, end: header.count)
        id = r.text(); date = r.text()
        let edges = (0..<4).map { _ in Double(r.signed()) / 1e5 }
        box = Box(south: edges[0], west: edges[1], north: edges[2], east: edges[3])
        let count = r.count()
        guard !r.failed, count <= header.count else { throw Problem.damaged }
        var blocks: [Block] = [], row = 0, column = 0, at = 12 + length + 4
        for _ in 0..<count {
            row += r.signed(); column += r.signed()
            let nodes = r.count(), ways = r.count(), shape = r.count(), size = r.count()
            let sum = Self.four((0..<4).map { _ in r.byte() })
            // Every junction takes three bytes at least and every way five: a wrong count cannot ask for more memory than the file is long.
            guard !r.failed, abs(row) <= 1_000, abs(column) <= 2_000, nodes <= size / 3, ways <= size / 5, shape <= size else { throw Problem.damaged }
            blocks.append(Block(cell: Cell(row: Int32(row), column: Int32(column)), nodes: nodes, edges: ways, shapeBytes: shape, bytes: size, checksum: sum, at: at))
            at += size
        }
        guard at == data.count else { throw Problem.damaged }
        self.blocks = blocks
        self.data = data
    }

    private static func four(_ b: [UInt8]) -> UInt32 { UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24 }

    private func body(_ b: Block) throws -> [UInt8] {
        let at = data.startIndex + b.at, bytes = [UInt8](data[at..<(at + b.bytes)])
        guard Checksum.of(bytes) == b.checksum else { throw Problem.damaged }
        return bytes
    }

    /// Checks every block. Once after loading a file; later each block is checked when it is read.
    public func check() throws { for b in blocks { _ = try body(b) } }

    /// The ways within `reach` metres of a point, whole blocks at a time. A way into a block that is not read is left out.
    public func region(around p: WayPoint, reach: Double) throws -> WayRegion {
        let dLat = reach / WayPoint.metersPerUnit, dLon = dLat / max(0.05, cos(Double(p.lat) * 1e-5 * .pi / 180))
        return try region { c in
            let lat = Double(c.corner.lat), lon = Double(c.corner.lon)
            return lat <= Double(p.lat) + dLat && lat + Double(Cell.height) >= Double(p.lat) - dLat && lon <= Double(p.lon) + dLon && lon + Double(Cell.width) >= Double(p.lon) - dLon
        }
    }

    public func region() throws -> WayRegion { try region { _ in true } }

    private func region(_ wanted: (Cell) -> Bool) throws -> WayRegion {
        let r = WayRegion(), chosen = blocks.indices.filter { wanted(blocks[$0].cell) }
        // Where the junctions of each block that is read begin.
        var base: [Int: Int] = [:], nodes = 0, edges = 0
        for i in chosen { base[i] = nodes; nodes += blocks[i].nodes; edges += blocks[i].edges }
        r.points.reserveCapacity(nodes); r.heights.reserveCapacity(nodes)
        for keep in [\WayRegion.from, \.to] { r[keyPath: keep].reserveCapacity(edges) }
        r.meters.reserveCapacity(edges); r.kinds.reserveCapacity(edges); r.surfaces.reserveCapacity(edges); r.access.reserveCapacity(edges)
        r.turnStart.reserveCapacity(edges + 1); r.shapeStart.reserveCapacity(edges + 1)
        for i in chosen { try read(i, into: r, base: base) }
        r.link()
        return r
    }

    private func read(_ i: Int, into r: WayRegion, base: [Int: Int]) throws {
        let b = blocks[i], bytes = try body(b), shapesAt = bytes.count - b.shapeBytes, mine = base[i]!
        var s = ByteReader(bytes, at: 0, end: shapesAt)
        var last = b.cell.corner, height = 0
        for _ in 0..<b.nodes {
            last = WayPoint(lat: last.lat &+ Int32(truncatingIfNeeded: s.signed()), lon: last.lon &+ Int32(truncatingIfNeeded: s.signed()))
            height += s.signed()
            // Outside its block a junction would also make the search lay out a grid across half the world.
            guard Cell(last) == b.cell else { throw Problem.damaged }
            r.points.append(last); r.heights.append(Int16(truncatingIfNeeded: height))
        }
        var a = 0, shape = 0
        for _ in 0..<b.edges {
            a += s.count()
            let tag = s.count()
            let other: Int, number: Int
            if tag & 1 == 0 { let z = tag >> 1; other = i; number = a + (z & 1 == 0 ? z >> 1 : -((z + 1) >> 1)) } else { other = i + tag >> 1; number = s.count() }
            let kind = s.byte(), flags = s.byte(), length = s.count()
            guard !s.failed, a < b.nodes, blocks.indices.contains(other), number >= 0, number < blocks[other].nodes,
                  Int(kind & 15) < WayKind.allCases.count, Int(kind >> 4) < WaySurface.allCases.count else { throw Problem.damaged }
            var inner: [Int16] = []
            if flags & 8 != 0 {
                var h = Int(r.heights[mine + a])
                let n = s.count()
                guard n <= bytes.count else { throw Problem.damaged }
                for _ in 0..<n where !s.failed { h += s.signed(); inner.append(Int16(truncatingIfNeeded: h)) }
            }
            let own = flags & 16 != 0 ? s.count() : 0
            guard !s.failed, own <= b.shapeBytes - shape else { throw Problem.damaged }
            defer { shape += own }
            guard let there = base[other] else { continue }
            r.from.append(Int32(mine + a)); r.to.append(Int32(there + number)); r.kinds.append(kind & 15); r.surfaces.append(kind >> 4); r.access.append(flags & 7 | (flags & 32) >> 2)
            r.meters.append(Float(length) / 10)
            r.turns += inner; r.turnStart.append(Int32(r.turns.count))
            r.shapes += bytes[(shapesAt + shape)..<(shapesAt + shape + own)]; r.shapeStart.append(Int32(r.shapes.count))
        }
        guard !s.failed, s.at == shapesAt, shape == b.shapeBytes else { throw Problem.damaged }
    }

    // MARK: Writing

    public static func encode(_ r: WayRegion, id: String, date: String) -> Data {
        var starts: [(cell: Cell, first: Int)] = [], blockOf = [Int](repeating: 0, count: r.nodeCount)
        for (n, p) in r.points.enumerated() {
            let c = Cell(p)
            if starts.last?.cell != c { starts.append((c, n)) }
            blockOf[n] = starts.count - 1
        }
        var body = ByteWriter(), table = ByteWriter(), e = 0, row = 0, column = 0
        for (i, s) in starts.enumerated() {
            let nodes = s.first..<(i + 1 < starts.count ? starts[i + 1].first : r.nodeCount)
            var w = ByteWriter(), shapes: [UInt8] = [], last = s.cell.corner, height = 0
            for n in nodes {
                w.signed(Int(r.points[n].lat - last.lat)); w.signed(Int(r.points[n].lon - last.lon)); w.signed(Int(r.heights[n]) - height)
                last = r.points[n]; height = Int(r.heights[n])
            }
            var a = s.first
            let firstEdge = e
            while e < r.edgeCount, Int(r.from[e]) < nodes.upperBound {
                let mine = Int(r.from[e]), there = Int(r.to[e]), inner = Int(r.turnStart[e])..<Int(r.turnStart[e + 1]), shape = Int(r.shapeStart[e])..<Int(r.shapeStart[e + 1])
                w.count(mine - a)
                if blockOf[there] == i {
                    let d = there - mine
                    w.count((d >= 0 ? d << 1 : (-d << 1) - 1) << 1)
                } else {
                    w.count((blockOf[there] - i) << 1 | 1); w.count(there - starts[blockOf[there]].first)
                }
                w.bytes.append(r.kinds[e] | r.surfaces[e] << 4)
                w.bytes.append(r.access[e] & 7 | (r.access[e] & 8) << 2 | (inner.isEmpty ? 0 : 8) | (shape.isEmpty ? 0 : 16))
                w.count(Int((r.meters[e] * 10).rounded()))
                if !inner.isEmpty {
                    w.count(inner.count)
                    var h = Int(r.heights[mine])
                    for t in inner { w.signed(Int(r.turns[t]) - h); h = Int(r.turns[t]) }
                }
                if !shape.isEmpty { w.count(shape.count); shapes += r.shapes[shape] }
                a = mine; e += 1
            }
            w.bytes += shapes
            table.signed(Int(s.cell.row) - row); table.signed(Int(s.cell.column) - column)
            row = Int(s.cell.row); column = Int(s.cell.column)
            table.count(nodes.count); table.count(e - firstEdge); table.count(shapes.count); table.count(w.bytes.count); table.four(Checksum.of(w.bytes))
            body.bytes += w.bytes
        }
        var header = ByteWriter()
        header.text(id); header.text(date)
        for v in [r.points.map(\.lat).min(), r.points.map(\.lon).min(), r.points.map(\.lat).max(), r.points.map(\.lon).max()] { header.signed(Int(v ?? 0)) }
        header.count(starts.count)
        header.bytes += table.bytes
        var out = ByteWriter()
        out.bytes = magic + [UInt8(version), 10]
        out.four(UInt32(header.bytes.count)); out.bytes += header.bytes; out.four(Checksum.of(header.bytes))
        return Data(out.bytes + body.bytes)
    }
}

/// The common 32 bit checksum (IEEE 802.3), for damage and not against forgery. Against that stands the SHA-256 in the list of regions.
enum Checksum {
    private static let table: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ c >> 1 : c >> 1 } }
    static func of(_ bytes: [UInt8]) -> UInt32 {
        table.withUnsafeBufferPointer { t in ~bytes.reduce(~UInt32(0)) { t[Int(($0 ^ UInt32($1)) & 255)] ^ $0 >> 8 } }
    }
}

struct ByteWriter {
    var bytes: [UInt8] = []
    mutating func count(_ value: Int) {
        var v = UInt64(value)
        while v >= 128 { bytes.append(UInt8(v & 127) | 128); v >>= 7 }
        bytes.append(UInt8(v))
    }
    mutating func signed(_ value: Int) { count(value >= 0 ? value << 1 : (-value << 1) - 1) }
    mutating func four(_ v: UInt32) { for i in 0..<4 { bytes.append(UInt8(truncatingIfNeeded: v >> UInt32(8 * i))) } }
    mutating func text(_ s: String) { count(s.utf8.count); bytes += Array(s.utf8) }
}

/// Reads varints; past the end it returns zero and says so in `failed`.
struct ByteReader {
    let bytes: [UInt8]
    let end: Int
    var at: Int
    var failed = false
    init(_ bytes: [UInt8], at: Int, end: Int) { self.bytes = bytes; self.at = at; self.end = end }
    @inline(__always) mutating func byte() -> UInt8 {
        guard at < end else { failed = true; return 0 }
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
    mutating func text() -> String {
        let n = count()
        guard n <= end - at else { failed = true; return "" }
        at += n
        return String(decoding: bytes[(at - n)..<at], as: UTF8.self)
    }
}
