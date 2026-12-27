import Foundation

// MARK: - All ways on one map
//
// Every recorded way, drawn once and counted by how many sessions used it. Two recordings of one path lie some metres
// apart; the later one is laid on the earlier, so a path is one line and not a bundle.
//
// Analysis migration required: no. Computed when shown.

public struct WayMap: Codable, Equatable, Sendable {
    public struct Line: Codable, Equatable, Sendable {
        /// Google's encoded polyline, five decimals.
        public var polyline: String
        /// Sessions that used this way.
        public var uses: Int
        /// 0 = once, 1 = up to 3 times, 2 = up to 7, 3 = up to 15 and so on: the step of the colour. A line never mixes
        /// steps; `uses` is the middle value along it.
        public var level: Int
    }
    /// The often used last, so they are drawn on top.
    public var lines: [Line]
    public var sessions: Int
    public var maxUses: Int
    /// South, west, north, east of everything drawn; nil when nothing is.
    public var bounds: [Double]?

    /// One session's way: the pieces between its gaps.
    public struct Way: Sendable {
        public var family: PlannedDay.Family
        /// "yyyy-MM-dd".
        public var day: String
        public var pieces: [[RouteFix]]
        public init(family: PlannedDay.Family, day: String, pieces: [[RouteFix]]) {
            self.family = family; self.day = day; self.pieces = pieces
        }
        public init(family: PlannedDay.Family, day: String, track: RouteTrack) {
            var pieces: [[RouteFix]] = [], from = 0
            for b in track.breaks + [track.fixes.count] { pieces.append(Array(track.fixes[from..<b])); from = b }
            self.init(family: family, day: day, pieces: pieces)
        }
        var year: Int? { Int(day.prefix(4)) }
    }

    /// Two ways closer than this are one, metres. Assumption: about the error of a phone between houses, and less than
    /// the distance of two streets.
    static let mergeM = 20.0

    /// The map of the ways that pass the filters. `detailM` is what one point of the screen covers in metres: the map of
    /// a country merges and simplifies more than that of a town. `places` are hidden when the map leaves the app; on
    /// the wearer's own phone pass none.
    public static func build(_ ways: [Way], families: Set<PlannedDay.Family>? = nil, year: Int? = nil, detailM: Double = 5,
                             hiding places: [PrivacyPlace] = []) -> WayMap {
        let ways = ways.filter { (families?.contains($0.family) ?? true) && (year == nil || $0.year == year) }
        let detail = detailM.isFinite ? min(50_000, max(1, detailM)) : 5, reach = max(mergeM, 3 * detail)
        var graph = Graph(reach: reach), used = 0
        for (n, way) in ways.enumerated() {
            let pieces = way.pieces.flatMap { places.isEmpty ? [$0.filter(RouteTrack.isValid)] : RoutePrivacy.visible($0, places: places) }
            if pieces.reduce(false, { graph.add($1, session: n) || $0 }) { used += 1 }
        }
        var lines = graph.chains().map { chain, uses in
            (RouteMatch.simplified(chain, toleranceM: detail), uses)
        }
        // A merged point may lie a few metres inside a circle again.
        if !places.isEmpty { lines = lines.flatMap { line, uses in RoutePrivacy.visible(line, places: places).map { ($0, uses) } } }
        let points = lines.flatMap(\.0)
        return WayMap(lines: lines.map { Line(polyline: RouteMatch.encode($0.0), uses: $0.1, level: level($0.1)) }
                          .sorted { ($0.uses, $0.polyline) < ($1.uses, $1.polyline) },
                      sessions: used, maxUses: lines.map(\.1).max() ?? 0,
                      bounds: points.isEmpty ? nil : [points.map(\.lat).min()!, points.map(\.lon).min()!, points.map(\.lat).max()!, points.map(\.lon).max()!])
    }

    /// The years and sports there are ways for, for the filters.
    public static func filters(_ ways: [Way]) -> (years: [Int], families: [PlannedDay.Family]) {
        let families = Set(ways.map(\.family))
        return (Set(ways.compactMap(\.year)).sorted(by: >), PlannedDay.Family.allCases.filter(families.contains))
    }

    static func level(_ uses: Int) -> Int { uses < 2 ? 0 : Int.bitWidth - 1 - uses.leadingZeroBitCount }

    // MARK: The net of ways

    private struct Graph {
        struct Edge: Hashable { var a: Int32; var b: Int32 }
        struct Use { var count: Int; var last: Int }
        let reach: Double
        var nodes: [RouteFix] = []
        var grid: GeoGrid<Int32>
        var edges: [Edge: Use] = [:]

        init(reach: Double) { self.reach = reach; grid = GeoGrid(size: reach) }

        /// The known point next to a position, or a new one.
        mutating func node(_ f: RouteFix) -> Int32 {
            var best: (Int32, Double)?
            grid.forEachNear(f) { n in
                let d = RouteMatch.distance(f, nodes[Int(n)])
                if d <= reach, best.map({ d < $0.1 }) ?? true { best = (n, d) }
            }
            if let best { return best.0 }
            nodes.append(f)
            grid.insert(Int32(nodes.count - 1), at: f)
            return Int32(nodes.count - 1)
        }

        /// Lays one piece on the net, in steps short enough to touch every point it passes. False when it adds nothing.
        mutating func add(_ line: [RouteFix], session: Int) -> Bool {
            let t = RouteTrack(fixes: line, times: [], breaks: [])
            guard t.meters > 0 else { return false }
            var last: Int32?, any = false, j = 1
            let step = reach / 4
            func visit(_ f: RouteFix, _ graph: inout Graph) {
                let n = graph.node(f)
                if let l = last, l != n {
                    let e = Edge(a: min(l, n), b: max(l, n))
                    if var u = graph.edges[e] {
                        if u.last != session { u.count += 1; u.last = session; graph.edges[e] = u }
                    } else { graph.edges[e] = Use(count: 1, last: session) }
                    any = true
                }
                last = n
            }
            for a in stride(from: 0, through: t.meters, by: step) {
                while j < t.along.count - 1, t.along[j] < a { j += 1 }
                let span = t.along[j] - t.along[j - 1], f = span > 0 ? min(1, max(0, (a - t.along[j - 1]) / span)) : 0
                let (p, q) = (t.fixes[j - 1], t.fixes[j])
                visit(RouteFix(lat: p.lat + f * (q.lat - p.lat), lon: p.lon + f * (q.lon - p.lon)), &self)
            }
            if let end = line.last { visit(end, &self) }
            return any
        }

        /// The net as lines, each from one crossing or change of colour to the next.
        func chains() -> [(line: [RouteFix], uses: Int)] {
            struct Key: Hashable { var node: Int32; var level: Int }
            var at: [Key: [Int32]] = [:]
            for (e, u) in edges {
                let l = WayMap.level(u.count)
                at[Key(node: e.a, level: l), default: []].append(e.b)
                at[Key(node: e.b, level: l), default: []].append(e.a)
            }
            var done = Set<Edge>(), out: [([RouteFix], Int)] = []
            func walk(_ from: Int32, _ next: Int32, _ level: Int) {
                var chain = [from], uses: [Int] = [], here = from, to = next
                while true {
                    let e = Edge(a: min(here, to), b: max(here, to))
                    guard done.insert(e).inserted else { break }
                    uses.append(edges[e]!.count)
                    chain.append(to)
                    let on = at[Key(node: to, level: level)]!
                    guard on.count == 2, to != from else { break }
                    (here, to) = (to, on[0] == here ? on[1] : on[0])
                }
                guard chain.count >= 2 else { return }
                out.append((chain.map { nodes[Int($0)] }, uses.sorted()[uses.count / 2]))
            }
            let keys = at.keys.sorted { ($0.level, $0.node) < ($1.level, $1.node) }
            for k in keys where at[k]!.count != 2 { for n in at[k]!.sorted() { walk(k.node, n, k.level) } }
            // What is left are closed rounds.
            for k in keys where at[k]!.count == 2 { walk(k.node, at[k]!.min()!, k.level) }
            return out
        }
    }
}
