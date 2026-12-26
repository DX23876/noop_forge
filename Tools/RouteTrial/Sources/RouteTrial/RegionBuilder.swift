import Foundation

/// A piece of way between two junctions, as map data gives it.
public struct RawWay: Sendable {
    public var a: UInt64, b: UInt64
    public var kind: WayKind, surface: WaySurface, access: WayAccess
    /// On a bridge or in a tunnel the ground's height is not the way's.
    public var offGround: Bool
    public var line: [WayPoint]
    public init(a: UInt64, b: UInt64, kind: WayKind, surface: WaySurface = .unknown, access: WayAccess = [.foot, .ride, .rideBack], offGround: Bool = false, line: [WayPoint]) {
        self.a = a; self.b = b; self.kind = kind; self.surface = surface; self.access = access; self.offGround = offGround; self.line = line
    }
    var reversed: RawWay {
        RawWay(a: b, b: a, kind: kind, surface: surface, access: access.reversed, offGround: offGround, line: line.reversed())
    }
}

/// Makes the small graph out of raw pieces. Runs where region files are made, never on a phone.
public enum RegionBuilder {
    /// Points a line may lose when they lie this close to it.
    static let shapeTolerance = 4.0
    /// Networks shorter than this lead nowhere: an island in the data.
    static let smallestNetwork = 10_000.0

    public struct Report: Sendable { public var rawPieces = 0, rawJunctions = 0, joined = 0, islands = 0, deadEnds = 0 }

    public static func raw(_ data: Data) throws -> [RawWay] {
        let bytes = [UInt8](data)
        var at = 0, out: [RawWay] = []
        func read<T: FixedWidthInteger>(_: T.Type) -> T {
            var v: T = 0
            for i in 0..<(T.bitWidth / 8) { v |= T(truncatingIfNeeded: UInt64(bytes[at + i]) << UInt64(8 * i)) }
            at += T.bitWidth / 8
            return v
        }
        while at < bytes.count {
            guard at + 22 <= bytes.count else { throw Region.Problem.damaged }
            let a = read(UInt64.self), b = read(UInt64.self), kind = read(UInt8.self), surface = read(UInt8.self), access = read(UInt8.self), off = read(UInt8.self)
            let n = Int(read(UInt16.self))
            guard at + n * 8 <= bytes.count, n >= 2, let k = WayKind(rawValue: kind), let s = WaySurface(rawValue: surface) else { throw Region.Problem.damaged }
            out.append(RawWay(a: a, b: b, kind: k, surface: s, access: .init(rawValue: access), offGround: off != 0,
                              line: (0..<n).map { _ in WayPoint(lat: read(Int32.self), lon: read(Int32.self)) }))
        }
        return out
    }

    /// `height` is the ground at a point. `withoutDeadEnds` leaves out every way that ends nowhere.
    public static func build(_ raw: [RawWay], withoutDeadEnds: Bool = false, height: (WayPoint) -> Double) -> (region: Region, report: Report) {
        var report = Report()
        report.rawPieces = raw.count
        var ways = raw.filter { $0.a != $0.b || $0.line.count > 3 }.map(Optional.some)
        dropIslands(&ways, &report)
        if withoutDeadEnds { dropDeadEnds(&ways, &report) }
        report.rawJunctions = Set(ways.compactMap { $0 }.flatMap { [$0.a, $0.b] }).count
        join(&ways, &report)
        return (pack(ways.compactMap { $0 }, height), report)
    }

    private static func dropIslands(_ ways: inout [RawWay?], _ report: inout Report) {
        var ids: [UInt64: Int] = [:]
        func id(_ n: UInt64) -> Int { ids[n] ?? { ids[n] = ids.count; return ids.count - 1 }() }
        var root: [Int] = []
        func find(_ n: Int) -> Int {
            var n = n
            while root[n] != n { root[n] = root[root[n]]; n = root[n] }
            return n
        }
        let ends = ways.map { (id($0!.a), id($0!.b)) }
        root = Array(0..<ids.count)
        for (a, b) in ends { root[find(a)] = find(b) }
        var size: [Int: Double] = [:]
        for (w, e) in zip(ways, ends) { size[find(e.0), default: 0] += length(w!.line) }
        for i in ways.indices where size[find(ends[i].0)]! < smallestNetwork { ways[i] = nil; report.islands += 1 }
    }

    private static func incidence(_ ways: [RawWay?]) -> [UInt64: [Int]] {
        var at: [UInt64: [Int]] = [:]
        for (i, w) in ways.enumerated() { if let w { at[w.a, default: []].append(i); at[w.b, default: []].append(i) } }
        return at
    }

    private static func dropDeadEnds(_ ways: inout [RawWay?], _ report: inout Report) {
        var at = incidence(ways)
        var open = at.filter { $0.value.count == 1 }.map(\.key)
        while let n = open.popLast() {
            guard let i = at[n]?.first, at[n]?.count == 1, let w = ways[i] else { continue }
            ways[i] = nil; report.deadEnds += 1
            at[n] = []
            let other = w.a == n ? w.b : w.a
            at[other]?.removeAll { $0 == i }
            if at[other]?.count == 1 { open.append(other) }
        }
    }

    /// Two alike ways that meet where nothing else does are one.
    private static func join(_ ways: inout [RawWay?], _ report: inout Report) {
        var at = incidence(ways)
        for node in at.keys.sorted() {
            guard let both = at[node], both.count == 2, both[0] != both[1], var one = ways[both[0]], var two = ways[both[1]] else { continue }
            if one.b != node { one = one.reversed }
            if two.a != node { two = two.reversed }
            guard one.kind == two.kind, one.surface == two.surface, one.access == two.access, one.offGround == two.offGround, one.a != two.b else { continue }
            one.line += two.line.dropFirst(); one.b = two.b
            ways[both[0]] = one; ways[both[1]] = nil
            at[node] = []
            if let i = at[two.b]?.firstIndex(of: both[1]) { at[two.b]![i] = both[0] }
            report.joined += 1
        }
    }

    private static func pack(_ ways: [RawWay], _ height: (WayPoint) -> Double) -> Region {
        var place: [UInt64: WayPoint] = [:]
        for w in ways { place[w.a] = w.line[0]; place[w.b] = w.line[w.line.count - 1] }
        let order = place.map { (key: $0.key, at: $0.value, z: zCurve($0.value)) }.sorted { ($0.z, $0.key) < ($1.z, $1.key) }
        var number: [UInt64: Int32] = [:]
        let r = Region()
        for (i, n) in order.enumerated() {
            number[n.key] = Int32(i)
            r.points.append(n.at); r.heights.append(Int16(clamping: Int(height(n.at).rounded())))
        }
        struct Edge { var a: Int32, b: Int32, way: RawWay }
        let edges = ways.map { w -> Edge in
            let a = number[w.a]!, b = number[w.b]!
            return a <= b ? Edge(a: a, b: b, way: w) : Edge(a: b, b: a, way: w.reversed)
        }.sorted { ($0.a, $0.b, $0.way.line.count) < ($1.a, $1.b, $1.way.line.count) }
        for e in edges {
            r.from.append(e.a); r.to.append(e.b)
            r.meters.append(Float((length(e.way.line) * 10).rounded() / 10))
            r.kinds.append(e.way.kind.rawValue); r.surfaces.append(e.way.surface.rawValue); r.access.append(e.way.access.rawValue)
            if !e.way.offGround {
                r.turns += turning([Double(r.heights[Int(e.a)])] + sampled(e.way.line, every: 20).map(height) + [Double(r.heights[Int(e.b)])]).map { Int16(clamping: Int($0.rounded())) }
            }
            r.turnStart.append(Int32(r.turns.count))
            let inner = simplified(e.way.line).dropFirst().dropLast()
            if !inner.isEmpty {
                var w = Writer(), last = e.way.line[0]
                w.count(inner.count)
                for p in inner { w.signed(Int(p.lat - last.lat)); w.signed(Int(p.lon - last.lon)); last = p }
                r.shapes += w.bytes
            }
            r.shapeStart.append(Int32(r.shapes.count))
        }
        r.link()
        return r
    }

    /// Where the ground turns by at least `Climb.step`, without the two ends.
    static func turning(_ heights: [Double]) -> [Double] {
        var out: [Double] = [], low = heights[0], high = heights[0], way = 0
        for h in heights.dropFirst() {
            low = min(low, h); high = max(high, h)
            if way >= 0, h <= high - Climb.step {
                if high > heights[0] { out.append(high) }
                way = -1; low = h; high = h
            } else if way <= 0, h >= low + Climb.step {
                if low < heights[0] || way < 0 { out.append(low) }
                way = 1; low = h; high = h
            }
        }
        let end = heights[heights.count - 1]
        // The last stretch may end past a turn that was too small to count.
        if way > 0, high >= end + 1 { out.append(high) }
        if way < 0, low <= end - 1 { out.append(low) }
        return out
    }

    static func length(_ line: [WayPoint]) -> Double { zip(line, line.dropFirst()).reduce(0) { $0 + $1.0.meters(to: $1.1) } }

    /// Points along a line at even steps, both ends left out.
    static func sampled(_ line: [WayPoint], every step: Double) -> [WayPoint] {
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

    /// Douglas and Peucker's line simplification.
    static func simplified(_ line: [WayPoint]) -> [WayPoint] {
        guard line.count > 2 else { return line }
        var keep = [Bool](repeating: false, count: line.count)
        keep[0] = true; keep[line.count - 1] = true
        var open = [(0, line.count - 1)]
        let scale = cos(Double(line[0].lat) * 1e-5 * .pi / 180)
        func xy(_ p: WayPoint) -> (Double, Double) { (Double(p.lon - line[0].lon) * scale * WayPoint.metersPerUnit, Double(p.lat - line[0].lat) * WayPoint.metersPerUnit) }
        while let (i, j) = open.popLast() {
            guard j > i + 1 else { continue }
            let a = xy(line[i]), b = xy(line[j]), dx = b.0 - a.0, dy = b.1 - a.1, d2 = dx * dx + dy * dy
            var worst = 0.0, at = i
            for k in (i + 1)..<j {
                let p = xy(line[k]), t = d2 > 0 ? max(0, min(1, ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / d2)) : 0
                let ex = p.0 - a.0 - t * dx, ey = p.1 - a.1 - t * dy, e = (ex * ex + ey * ey).squareRoot()
                if e > worst { worst = e; at = k }
            }
            if worst > shapeTolerance { keep[at] = true; open.append((i, at)); open.append((at, j)) }
        }
        return zip(line, keep).compactMap { $1 ? $0 : nil }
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

/// How metres of climb are counted, everywhere in the trial: only once the height has changed by `step`, as a barometer counts.
public enum Climb {
    public static let step = 3.0
    public static func total(_ heights: [Double]) -> Double {
        guard var anchor = heights.first else { return 0 }
        var up = 0.0
        for h in heights where abs(h - anchor) >= step { up += max(0, h - anchor); anchor = h }
        return up
    }
}

/// Height tiles of one degree with 3601 rows of 3601 heights, big endian, north first.
public struct HeightTiles {
    static let side = 3_601
    private var tiles: [Int: [UInt8]] = [:]
    public init(folder: URL) throws {
        for url in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where url.pathExtension == "hgt" {
            let name = url.deletingPathExtension().lastPathComponent
            guard name.count == 7, let lat = Int(name.dropFirst().prefix(2)), let lon = Int(name.suffix(3)) else { continue }
            let data = [UInt8](try Data(contentsOf: url))
            guard data.count == Self.side * Self.side * 2 else { continue }
            tiles[Self.key(name.first == "S" ? -lat : lat, name.dropFirst(3).first == "W" ? -lon : lon)] = data
        }
    }
    private static func key(_ lat: Int, _ lon: Int) -> Int { (lat + 90) * 1_000 + lon + 180 }

    func height(_ lat: Double, _ lon: Double) -> Double {
        let y = Int(lat.rounded(.down)), x = Int(lon.rounded(.down))
        guard let t = tiles[Self.key(y, x)] else { return 0 }
        let fy = (1 - (lat - Double(y))) * Double(Self.side - 1), fx = (lon - Double(x)) * Double(Self.side - 1)
        let r = min(Int(fy), Self.side - 2), c = min(Int(fx), Self.side - 2)
        func at(_ r: Int, _ c: Int) -> Double {
            let i = 2 * (r * Self.side + c), v = Int16(bitPattern: UInt16(t[i]) << 8 | UInt16(t[i + 1]))
            return v == Int16.min ? 0 : Double(v)
        }
        let dy = fy - Double(r), dx = fx - Double(c)
        return (at(r, c) * (1 - dx) + at(r, c + 1) * dx) * (1 - dy) + (at(r + 1, c) * (1 - dx) + at(r + 1, c + 1) * dx) * dy
    }

    /// The middle of nine heights within 25 metres: one tree or roof in the grid is not a hill.
    public func smooth(_ p: WayPoint) -> Double {
        let lat = Double(p.lat) * 1e-5, lon = Double(p.lon) * 1e-5, dy = 0.000225, dx = dy / cos(lat * .pi / 180)
        var sum = 0.0
        for i in -1...1 { for j in -1...1 { sum += height(lat + Double(i) * dy, lon + Double(j) * dx) } }
        return sum / 9
    }
}
