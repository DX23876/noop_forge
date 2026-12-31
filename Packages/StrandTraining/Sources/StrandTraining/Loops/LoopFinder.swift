import Foundation

// LoopFinder.swift: loops of a wished length from a start point, out of a region of ways.
//
//   1. One search from the start gives the good way to every junction around (Dijkstra).
//   2. For each of eight headings two turning points are picked, so that start, first and second point make an even triangle.
//      Among the junctions near the ideal place the one with the best way to it wins.
//   3. The second and third side are searched with every way near the ones already taken made dear (A*).
//   4. Spurs, out and back on the same way, are cut off. The triangle then grows or shrinks until the length fits.
//   5. Everything is judged by the same measures the result is reported with; the best that differ from each other are kept.
// No chance is involved: the same wish gives the same loops. What was measured stands in docs/fork/handoff/core-training-care.md.
//
// Analysis migration required: no.

public struct LoopWish: Codable, Equatable, Sendable {
    public enum Sport: String, Codable, CaseIterable, Sendable { case running, cycling }
    public enum Ground: String, Codable, CaseIterable, Sendable {
        case any
        /// Paved or stones: even ground for fast work, and for road tyres.
        case firm
        /// Paths and tracks for easy running.
        case soft
    }
    /// Never a number of metres: the land gives the climb, not the wish.
    public enum Hills: String, Codable, CaseIterable, Sendable { case any, flat, hilly }

    public var sport: Sport
    public var meters: Double
    public var ground: Ground
    public var hills: Hills
    public init(_ sport: Sport, meters: Double, ground: Ground = .any, hills: Hills = .any) { self.sport = sport; self.meters = meters; self.ground = ground; self.hills = hills }

    /// What the search can be asked for, metres.
    public static func range(_ sport: Sport) -> ClosedRange<Double> { sport == .running ? 3_000...25_000 : 10_000...100_000 }

    /// What the session of the day asks for; nil without a length or for another sport. The shares are assumptions.
    public init?(_ way: SessionWay) {
        guard let sport = Sport(way.family), let meters = way.meters else { return nil }
        let run = sport == .running
        switch way.kind {
        case .recovery: self.init(sport, meters: meters, ground: run ? .soft : .firm, hills: .flat)
        case .easy: self.init(sport, meters: meters, ground: run ? .soft : .any)
        case .long: self.init(sport, meters: meters)
        case .steady, .intervals: self.init(sport, meters: meters, ground: .firm, hills: .flat)
        case .hills: self.init(sport, meters: meters, hills: .hilly)
        }
    }

    /// How far from the start a loop of this length can lead, with room for the ways around it. Half the length would be a way out and back; a loop turns
    /// at about a quarter of it.
    public var reach: Double { 0.36 * meters + 1_500 }
}

extension LoopWish.Sport {
    public init?(_ family: PlannedDay.Family) {
        switch family { case .running: self = .running; case .cycling: self = .cycling; default: return nil }
    }
}

public struct LoopRoute: Equatable, Sendable {
    public var steps: [Int32]
    public var meters: Double
    /// Metres up, counted as everywhere (`CourseRoute`).
    public var climb: Double
    /// Shares of the length, 0 to 1. `twice`: the same way again. `beside`: within 25 metres of another part of the loop.
    public var twice: Double
    public var beside: Double
    public var bigRoad: Double
    /// Paved or stones; gravel, dirt, or a path or track nobody described; the rest is unknown.
    public var firm: Double
    public var soft: Double
    /// Sharp turns at junctions.
    public var turns: Int
    /// Lower is better.
    public var score = 0.0

    public var climbPerKm: Double { climb / max(meters, 1) * 1_000 }

    /// Whether it is worth showing. Where no good loop exists the answer is none, not a way out and back sold as a loop.
    /// `looser` when the wearer asked for loops that fit less well.
    public func isWorthShowing(_ wish: LoopWish, looser: Bool = false) -> Bool {
        abs(meters / wish.meters - 1) <= (looser ? 0.25 : 0.1) && twice <= (looser ? 0.35 : 0.15) && beside <= (looser ? 0.4 : 0.2) && bigRoad <= (looser ? 0.4 : 0.25)
    }
}

public final class LoopFinder {
    public struct Work: Sendable { public var searches = 0, settled = 0, tries = 0 }
    public private(set) var work = Work()
    /// Whether the last search ran out of time. What it returned is then what it had, and nothing found does not mean there is nothing.
    public private(set) var wasStopped = false
    let r: WayRegion, sport: LoopWish.Sport

    /// Junctions by cells of about 500 metres.
    private var cellStart: [Int32] = [], cellNodes: [Int32] = []
    private let minLat: Int32, minLon: Int32, rows: Int, columns: Int
    private static let cellUnits: Int32 = 450
    private var main: [Bool] = []
    /// The compass direction a step sets off in, 256 to a circle.
    private var leaves: [UInt8] = []
    /// Metres of way a sharp turn at a junction is worth: a loop one can follow without looking at the phone at every corner.
    private let turnMeters: Float

    // Search state, kept between searches; `stamp` says whether an entry belongs to the running one.
    private var cost: [Float], came: [Int32], stamp: [Int32], done: [Int32], run: Int32 = 0
    private var treeCost: [Float] = [], treeCame: [Int32] = [], treeMeters: [Float] = []
    private var heap = Heap()
    /// The cells of about 40 metres a loop has been in, and which part of the loop that was.
    private var taken = Set<Int64>()
    private var takenEdge: [Bool]

    public init(_ region: WayRegion, sport: LoopWish.Sport) {
        r = region; self.sport = sport; turnMeters = sport == .running ? 60 : 120
        let n = region.nodeCount
        cost = .init(repeating: 0, count: n); came = .init(repeating: -1, count: n); stamp = .init(repeating: 0, count: n); done = .init(repeating: 0, count: n)
        takenEdge = .init(repeating: false, count: region.edgeCount)
        minLat = region.points.map(\.lat).min() ?? 0; minLon = region.points.map(\.lon).min() ?? 0
        rows = Int(((region.points.map(\.lat).max() ?? 0) - minLat) / Self.cellUnits) + 1
        columns = Int(((region.points.map(\.lon).max() ?? 0) - minLon) / Self.cellUnits) + 1
        cellStart = .init(repeating: 0, count: rows * columns + 1)
        for p in region.points { cellStart[cell(p) + 1] += 1 }
        for c in 0..<(rows * columns) { cellStart[c + 1] += cellStart[c] }
        var next = cellStart
        cellNodes = .init(repeating: 0, count: n)
        for (i, p) in region.points.enumerated() { let c = cell(p); cellNodes[Int(next[c])] = Int32(i); next[c] += 1 }
        main = largestNetwork()
        leaves = directions()
    }

    private func directions() -> [UInt8] {
        var out = [UInt8](repeating: 0, count: r.edgeCount * 2)
        for e in 0..<r.edgeCount {
            let line = r.shape(Int32(e << 1)), n = line.count
            func way(_ a: WayPoint, _ b: WayPoint) -> UInt8 {
                let dy = Double(b.lat - a.lat), dx = Double(b.lon - a.lon) * cos(Double(a.lat) * 1e-5 * .pi / 180)
                return UInt8(truncatingIfNeeded: Int((atan2(dx, dy) / (2 * .pi) * 256).rounded()))
            }
            out[e << 1] = way(line[0], line[1]); out[e << 1 | 1] = way(line[n - 1], line[n - 2])
        }
        return out
    }

    /// Whether going from one step to the next is a turn of more than 50 degrees at a junction.
    @inline(__always) private func turns(_ last: Int32, _ next: Int32) -> Bool {
        guard last >= 0 else { return false }
        let bend = Int8(bitPattern: leaves[Int(next)] &- (leaves[Int(last ^ 1)] &+ 128))
        guard bend > 35 || bend < -35 else { return false }
        let n = Int(r.start(next))
        return r.first[n + 1] - r.first[n] > 2
    }

    /// Bytes the finder holds beside the region.
    public var memory: Int {
        (cost.count * 4 + treeCost.count * 4) + (came.count + stamp.count + done.count + treeCame.count + treeMeters.count) * 4 + takenEdge.count + main.count + leaves.count + (cellStart.count + cellNodes.count) * 4
            + weights.values.reduce(0) { $0 + $1.count * 4 }
    }

    private func cell(_ p: WayPoint) -> Int { Int((p.lat - minLat) / Self.cellUnits) * columns + Int((p.lon - minLon) / Self.cellUnits) }

    private func open(_ step: Int32) -> Bool {
        let a = WayAccess(rawValue: r.access[Int(step >> 1)])
        switch sport {
        case .running: return a.contains(.foot)
        case .cycling: return a.contains(step & 1 == 0 ? .ride : .rideBack)
        }
    }

    /// The network most junctions are in, by the ways this sport may take. Starting outside it would lead nowhere.
    private func largestNetwork() -> [Bool] {
        var group = [Int32](repeating: -1, count: r.nodeCount), best = (size: 0, id: Int32(0)), id: Int32 = 0, stack: [Int32] = []
        for n in 0..<r.nodeCount where group[n] < 0 {
            var size = 0
            group[n] = id; stack.append(Int32(n))
            while let v = stack.popLast() {
                size += 1
                for i in Int(r.first[Int(v)])..<Int(r.first[Int(v) + 1]) where open(r.out[i]) || open(r.out[i] ^ 1) {
                    let w = r.end(r.out[i])
                    if group[Int(w)] < 0 { group[Int(w)] = id; stack.append(w) }
                }
            }
            if size > best.size { best = (size, id) }
            id += 1
        }
        return group.map { $0 == best.id }
    }

    // MARK: What a metre costs

    /// Metres of way a metre up is worth, or how much cheaper a steep way gets.
    private enum Style: Hashable { case avoid(Double), plain, seek(Double)
        /// The least a metre can cost, so a search never overlooks a shorter way.
        var least: Double { if case .seek(let share) = self { return share } else { return 1 } }
    }
    private struct Weight: Hashable { var style: Style, ground: LoopWish.Ground }
    private var weights: [Weight: [Float]] = [:]

    static func perMeter(_ kind: WayKind, _ surface: WaySurface, _ sport: LoopWish.Sport, _ ground: LoopWish.Ground) -> Double {
        var f: Double
        switch (sport, kind) {
        case (.running, .path), (.running, .footway), (.running, .track), (.running, .cycleway), (.running, .pedestrian), (.running, .livingStreet): f = 1
        case (.running, .bridleway): f = 1.2
        case (.running, .residential), (.running, .service): f = 1.15
        case (.running, .unclassified): f = 1.25
        case (.running, .tertiary), (.running, .unknown): f = 1.8
        case (.running, .steps): f = 1.6
        case (.running, .secondary): f = 3.5
        case (.running, .primary): f = 6
        case (.cycling, .cycleway), (.cycling, .unclassified): f = 1
        case (.cycling, .track), (.cycling, .residential), (.cycling, .livingStreet): f = 1.15
        case (.cycling, .path), (.cycling, .service), (.cycling, .tertiary): f = 1.25
        case (.cycling, .footway), (.cycling, .pedestrian), (.cycling, .bridleway), (.cycling, .unknown): f = 1.8
        case (.cycling, .secondary): f = 2.2
        case (.cycling, .primary): f = 6
        case (.cycling, .steps): f = 20
        }
        let wild = surface == .gravel || surface == .dirt || (surface == .unknown && [.path, .track, .bridleway].contains(kind))
        switch (ground, sport) {
        case (.any, .running): break
        case (.any, .cycling): if surface == .dirt { f *= 2 } else if wild { f *= 1.2 }
        case (.firm, .running): if wild { f *= surface == .dirt ? 2.2 : 1.6 }
        case (.firm, .cycling): if wild { f *= surface == .dirt ? 6 : 4 }
        case (.soft, _): if !wild { f *= 1.5 }
        }
        return f
    }

    private func weight(_ w: Weight) -> [Float] {
        if let known = weights[w] { return known }
        var out = [Float](repeating: .infinity, count: r.edgeCount * 2)
        for e in 0..<r.edgeCount {
            let m = Double(r.meters[e])
            let f = Self.perMeter(WayKind(rawValue: r.kinds[e]) ?? .unknown, WaySurface(rawValue: r.surfaces[e]) ?? .unknown, sport, w.ground)
            for d: Int32 in 0...1 {
                let step = Int32(e << 1) | d
                guard open(step) else { continue }
                var last = Double(r.heights[Int(r.start(step))]), up = 0.0, change = 0.0
                for h in r.heightsAhead(step) { up += max(0, h - last); change += abs(h - last); last = h }
                switch w.style {
                case .plain: out[Int(step)] = Float(m * f)
                case .avoid(let meters): out[Int(step)] = Float(m * f + meters * up)
                // Steep both ways counts: what goes down here goes up elsewhere in a loop.
                case .seek(let share): out[Int(step)] = Float(m * f * max(share, 1 - 6 * change / max(m, 30)))
                }
            }
        }
        weights[w] = out
        return out
    }

    // MARK: Searching

    /// The good way from `s` to every junction up to `limit`.
    private func tree(from s: Int32, _ w: [Float], limit: Float) {
        let n = r.nodeCount
        treeCost = .init(repeating: .infinity, count: n); treeCame = .init(repeating: -1, count: n); treeMeters = .init(repeating: 0, count: n)
        treeCost[Int(s)] = 0
        heap.clear(); heap.push(0, s)
        work.searches += 1
        while let (c, v) = heap.pop() {
            let i = Int(v)
            if c > treeCost[i] { continue }
            if c > limit { break }
            work.settled += 1
            for k in Int(r.first[i])..<Int(r.first[i + 1]) {
                let step = r.out[k], u = Int(r.end(step))
                let next = c + w[Int(step)] + (turns(treeCame[i], step) ? turnMeters : 0)
                if next < treeCost[u] {
                    treeCost[u] = next; treeCame[u] = step; treeMeters[u] = treeMeters[i] + r.meters[Int(step >> 1)]
                    heap.push(next, Int32(u))
                }
            }
        }
    }

    private func treePath(to t: Int32, from s: Int32) -> [Int32] {
        var out: [Int32] = [], at = t
        while at != s {
            let step = treeCame[Int(at)]
            guard step >= 0 else { return [] }
            out.append(step); at = r.start(step)
        }
        return out.reversed()
    }

    /// The good way from one junction to another that keeps off what the loop has taken already.
    private func path(_ a: Int32, _ b: Int32, _ w: [Float], least: Double, start: Int32) -> [Int32] {
        guard a != b else { return [] }
        run += 1
        work.searches += 1
        heap.clear()
        let goal = r.points[Int(b)], home = r.points[Int(start)]
        let scale = cos(Double(goal.lat) * 1e-5 * .pi / 180)
        // A little under the true distance: a flat map must never overstate it.
        let unit = WayPoint.metersPerUnit * least * 0.995
        func ahead(_ n: Int) -> Float {
            let p = r.points[n], dy = Double(p.lat - goal.lat), dx = Double(p.lon - goal.lon) * scale
            return Float((dx * dx + dy * dy).squareRoot() * unit)
        }
        cost[Int(a)] = 0; came[Int(a)] = -1; stamp[Int(a)] = run
        heap.push(ahead(Int(a)), a)
        while let (_, v) = heap.pop() {
            let i = Int(v)
            if done[i] == run { continue }
            done[i] = run
            work.settled += 1
            if v == b { break }
            let here = cost[i], inTaken = taken.contains(Self.near(r.points[i]))
            for k in Int(r.first[i])..<Int(r.first[i + 1]) {
                let step = r.out[k], u = Int(r.end(step))
                if done[u] == run { continue }
                var c = w[Int(step)]
                if c == .infinity { continue }
                if takenEdge[Int(step >> 1)] {
                    c *= 6
                } else if inTaken, taken.contains(Self.near(r.points[u])), r.points[u].meters(to: home) > 200 {
                    c *= 2.5
                }
                if turns(came[i], step) { c += turnMeters }
                let next = here + c
                if stamp[u] != run || next < cost[u] {
                    stamp[u] = run; cost[u] = next; came[u] = step
                    heap.push(next + ahead(u), Int32(u))
                }
            }
        }
        guard done[Int(b)] == run else { return [] }
        var out: [Int32] = [], at = b
        while at != a { let step = came[Int(at)]; out.append(step); at = r.start(step) }
        return out.reversed()
    }

    /// Cells of about 40 metres.
    private static func near(_ p: WayPoint, _ dy: Int32 = 0, _ dx: Int32 = 0) -> Int64 { Int64(p.lat / 36 + dy) << 32 | Int64(UInt32(bitPattern: p.lon / 54 + dx)) }

    private func take(_ steps: [Int32]) {
        for step in steps {
            takenEdge[Int(step >> 1)] = true
            let line = r.shape(step)
            for p in line + WayPoint.along(line, every: 35) {
                for dy: Int32 in -1...1 { for dx: Int32 in -1...1 { taken.insert(Self.near(p, dy, dx)) } }
            }
        }
    }

    private func forget(_ steps: [Int32]) {
        for step in steps { takenEdge[Int(step >> 1)] = false }
        taken.removeAll(keepingCapacity: true)
    }

    // MARK: Finding loops

    public func nearest(_ p: WayPoint) -> (node: Int32, meters: Double)? {
        var best: (node: Int32, meters: Double)?
        for reach in [1, 3, 10] {
            each(around: p, cells: reach) { n in
                guard main[Int(n)] else { return }
                let d = r.points[Int(n)].meters(to: p)
                if d < best?.meters ?? .infinity { best = (n, d) }
            }
            if best != nil { return best }
        }
        return nil
    }

    private func each(around p: WayPoint, cells reach: Int, _ use: (Int32) -> Void) {
        let y = Int((p.lat - minLat) / Self.cellUnits), x = Int((p.lon - minLon) / Self.cellUnits)
        guard y + reach >= 0, y - reach < rows, x + reach >= 0, x - reach < columns else { return }
        for cy in max(0, y - reach)...min(rows - 1, y + reach) {
            for cx in max(0, x - reach)...min(columns - 1, x + reach) {
                let c = cy * columns + cx
                for i in Int(cellStart[c])..<Int(cellStart[c + 1]) { use(cellNodes[i]) }
            }
        }
    }

    /// The junction near a wished place that has the best way from the start. Nil at the edge of the region or by a lake.
    private func turningPoint(_ s: Int32, heading: Double, radius: Double) -> Int32? {
        let home = r.points[Int(s)], scale = cos(Double(home.lat) * 1e-5 * .pi / 180)
        let p = WayPoint(lat: home.lat + Int32(cos(heading) * radius / WayPoint.metersPerUnit), lon: home.lon + Int32(sin(heading) * radius / WayPoint.metersPerUnit / scale))
        let reach = max(300, 0.18 * radius)
        var best: (node: Int32, value: Double)?
        each(around: p, cells: Int(reach / 330) + 1) { n in
            let i = Int(n), way = Double(treeCost[i])
            guard way < .infinity, r.first[i + 1] - r.first[i] >= 3 else { return }
            let off = r.points[i].meters(to: p)
            guard off <= reach else { return }
            let value = way / max(home.meters(to: r.points[i]), 100) + off / reach * 0.4
            if value < best?.value ?? .infinity { best = (n, value) }
        }
        return best?.node
    }

    /// At most `count` loops worth showing, the best first. `until` is the moment to stop looking; what was found by then is returned, and
    /// `wasStopped` says so.
    public func loops(from start: WayPoint, _ wish: LoopWish, count: Int = 3, headings: Int = 8, looser: Bool = false, until: Date = .distantFuture) -> [LoopRoute] {
        wasStopped = false
        guard r.nodeCount > 0, let s = nearest(start)?.node, wish.meters.isFinite, wish.meters > 500 else { return [] }
        work = Work()
        var found: [LoopRoute] = []
        func isTime() -> Bool { if Date() >= until { wasStopped = true }; return !wasStopped }
        func look(_ style: Style, offset: Double = 0) {
            guard isTime() else { return }
            let w = weight(Weight(style: style, ground: wish.ground))
            tree(from: s, w, limit: Float(wish.meters * 0.75))
            for h in 0..<headings {
                var radius = wish.meters / 3.9, best: LoopRoute?
                for _ in 0..<6 {
                    guard isTime() else { break }
                    work.tries += 1
                    let a = (Double(h) + offset) / Double(headings) * 2 * .pi
                    guard let one = turningPoint(s, heading: a - .pi / 6, radius: radius), let two = turningPoint(s, heading: a + .pi / 6, radius: radius), one != two,
                          let loop = close(s, one, two, w, least: style.least) else { radius *= 0.8; continue }
                    let judged = judge(loop, wish)
                    if judged.score < best?.score ?? .infinity { best = judged }
                    let ratio = wish.meters / max(judged.meters, 100)
                    if abs(ratio - 1) < 0.03 { break }
                    radius *= min(1.6, max(0.6, ratio))
                }
                if let best { found.append(best) }
            }
        }
        /// Enough loops of about the right length, and as flat or hilly as today's session likes it (`OwnRoutes`).
        func enough() -> Bool {
            found.filter { l in
                abs(l.meters / wish.meters - 1) < 0.05 && l.twice + l.beside < 0.1
                    && (wish.hills == .any || (wish.hills == .flat ? l.climbPerKm <= OwnRoutes.flatPerKm : l.climbPerKm >= 2 * OwnRoutes.hillsPerKm))
            }.count >= count
        }
        look(.plain)
        // Look again with hills made dear or cheap, a little first and then more.
        if !found.isEmpty {
            switch wish.hills {
            case .any: break
            case .flat: for up in [4.0, 12, 35] where !enough() { look(.avoid(up)) }
            case .hilly: for share in [0.75, 0.5] where !enough() { look(.seek(share)) }
            }
        }
        // In thin country eight headings may not do: eight more in between. A flat loop that is not there does not come from another heading.
        if found.filter({ $0.isWorthShowing(wish, looser: looser) }).count < count { look(.plain, offset: 0.5) }
        var out: [LoopRoute] = []
        for l in found.sorted(by: { $0.score < $1.score }) where out.count < count && l.isWorthShowing(wish, looser: looser) {
            let mine = Set(l.steps.map { $0 >> 1 })
            if out.allSatisfy({ shared(mine, Set($0.steps.map { $0 >> 1 })) < 0.6 }) { out.append(l) }
        }
        return out
    }

    private func shared(_ a: Set<Int32>, _ b: Set<Int32>) -> Double {
        func length(_ s: Set<Int32>) -> Double { s.reduce(0) { $0 + Double(r.meters[Int($1)]) } }
        return length(a.intersection(b)) / max(1, min(length(a), length(b)))
    }

    private func close(_ s: Int32, _ one: Int32, _ two: Int32, _ w: [Float], least: Double) -> [Int32]? {
        var steps = treePath(to: one, from: s)
        defer { forget(steps) }
        guard !steps.isEmpty else { return nil }
        take(steps)
        let middle = path(one, two, w, least: least, start: s)
        guard !middle.isEmpty else { return nil }
        take(middle); steps += middle
        let home = path(two, s, w, least: least, start: s)
        guard !home.isEmpty else { return nil }
        steps += home
        // A step straight back over the last one is a spur.
        var out: [Int32] = []
        for step in steps { if let last = out.last, last == step ^ 1 { out.removeLast() } else { out.append(step) } }
        return out.isEmpty ? nil : out
    }

    // MARK: Judging

    func judge(_ steps: [Int32], _ wish: LoopWish) -> LoopRoute {
        var meters = 0.0, twice = 0.0, big = 0.0, firm = 0.0, soft = 0.0, seen = Set<Int32>()
        var profile = [Double(r.heights[Int(r.start(steps[0]))])]
        for step in steps {
            let e = Int(step >> 1), m = Double(r.meters[e]), kind = WayKind(rawValue: r.kinds[e]) ?? .unknown, surface = WaySurface(rawValue: r.surfaces[e]) ?? .unknown
            if !seen.insert(step >> 1).inserted { twice += m }
            if kind.isBigRoad { big += m }
            if surface == .paved || surface == .stones { firm += m }
            if surface == .gravel || surface == .dirt || (surface == .unknown && [.path, .track, .bridleway].contains(kind)) { soft += m }
            profile += r.heightsAhead(step)
            meters += m
        }
        var loop = LoopRoute(steps: steps, meters: meters, climb: CourseRoute.climb(profile), twice: twice / meters, beside: beside(steps, meters), bigRoad: big / meters,
                        firm: firm / meters, soft: soft / meters, turns: zip(steps, steps.dropFirst()).filter { turns($0, $1) }.count)
        var score = 10 * max(0, abs(meters / wish.meters - 1) - 0.02) + 3 * loop.twice + 2 * loop.beside + 3 * loop.bigRoad + 0.03 * Double(loop.turns) / meters * 1_000
        switch wish.hills {
        case .any: break
        case .flat: score += min(3, loop.climbPerKm / 10)
        case .hilly: score += 1.5 * max(0, 1 - loop.climbPerKm / 30)
        }
        switch wish.ground {
        case .any: break
        case .firm: score += loop.soft * (wish.sport == .cycling ? 2.5 : 1.5)
        case .soft: score += 1 - loop.soft
        }
        loop.score = score
        return loop
    }

    /// The share of the loop with another part of it within 25 metres, further along than 200 metres.
    private func beside(_ steps: [Int32], _ meters: Double) -> Double {
        var line: [WayPoint] = []
        for step in steps { line += r.shape(step).dropFirst(line.isEmpty ? 0 : 1) }
        let dots = [line[0]] + WayPoint.along(line, every: 20)
        var cells: [Int64: [Int]] = [:]
        // Cells of at least 25 metres: 25 units north, 40 east, which is 25 metres as far north as 55 degrees.
        func key(_ p: WayPoint, _ dy: Int32 = 0, _ dx: Int32 = 0) -> Int64 { Int64(p.lat / 25 + dy) << 32 | Int64(UInt32(bitPattern: p.lon / 40 + dx)) }
        for (i, p) in dots.enumerated() { cells[key(p), default: []].append(i) }
        var hits = 0
        for (i, p) in dots.enumerated() {
            search: for dy: Int32 in -1...1 {
                for dx: Int32 in -1...1 {
                    for j in cells[key(p, dy, dx)] ?? [] {
                        let gap = abs(i - j) * 20
                        if gap > 200, meters - Double(gap) > 200, p.meters(to: dots[j]) <= 25 { hits += 1; break search }
                    }
                }
            }
        }
        return Double(hits) / Double(dots.count)
    }

    public func isClosedAtTimes(_ loop: LoopRoute) -> Bool { loop.steps.contains { WayAccess(rawValue: r.access[Int($0 >> 1)]).contains(.closedAtTimes) } }
    public func hasSteps(_ loop: LoopRoute) -> Bool { loop.steps.contains { r.kinds[Int($0 >> 1)] == WayKind.steps.rawValue } }

    /// The line of a loop, for a map.
    public func line(_ loop: LoopRoute) -> [WayPoint] {
        loop.steps.reduce(into: []) { $0 += r.shape($1).dropFirst($0.isEmpty ? 0 : 1) }
    }
}

/// A binary heap of costs and junctions.
struct Heap {
    private var keys: [Float] = [], nodes: [Int32] = []
    mutating func clear() { keys.removeAll(keepingCapacity: true); nodes.removeAll(keepingCapacity: true) }
    mutating func push(_ key: Float, _ node: Int32) {
        keys.append(key); nodes.append(node)
        var i = keys.count - 1
        while i > 0 {
            let up = (i - 1) >> 1
            guard keys[up] > key else { break }
            keys[i] = keys[up]; nodes[i] = nodes[up]; i = up
        }
        keys[i] = key; nodes[i] = node
    }
    mutating func pop() -> (Float, Int32)? {
        guard let key = keys.first else { return nil }
        let node = nodes[0], lastKey = keys.removeLast(), lastNode = nodes.removeLast(), n = keys.count
        if n > 0 {
            var i = 0
            while true {
                var c = 2 * i + 1
                guard c < n else { break }
                if c + 1 < n, keys[c + 1] < keys[c] { c += 1 }
                guard keys[c] < lastKey else { break }
                keys[i] = keys[c]; nodes[i] = nodes[c]; i = c
            }
            keys[i] = lastKey; nodes[i] = lastNode
        }
        return (key, node)
    }
}

// MARK: - The way between two places

/// A way between two places on the map data. It begins and ends on a way, at the spot closest to the place, not only at a junction.
public struct RoutedWay: Equatable, Sendable {
    public var line: [RouteFix]
    /// Heights along it in order, and the metres from its start they belong to.
    public var heights: [Double]
    public var heightsAtM: [Double]
    /// How far the two places lie from the ends of the way, metres.
    public var startAwayM: Double, endAwayM: Double

    /// The heights at even steps of about 25 m, as `RoutePlan.Leg.heights` asks for them.
    public var evenHeights: [Double] {
        guard heights.count >= 2, heightsAtM.count == heights.count, let total = heightsAtM.last, total > 0 else { return heights }
        let steps = max(1, Int((total / 25).rounded()))
        var j = 0
        return (0...steps).map { i in
            let at = total * Double(i) / Double(steps)
            while j + 2 < heights.count, heightsAtM[j + 1] < at { j += 1 }
            let span = heightsAtM[j + 1] - heightsAtM[j]
            let t = span > 0 ? min(1, max(0, (at - heightsAtM[j]) / span)) : 1
            return heights[j] + (heights[j + 1] - heights[j]) * t
        }
    }
}

/// Heights gathered piece by piece. Where a turning point lies within its piece is not in the map data, so they are spread over it.
private struct HeightMarks {
    var heights: [Double], at: [Double] = [0]
    init(_ first: Double) { heights = [first] }
    mutating func add(_ next: [Double], over meters: Double) {
        let from = at[at.count - 1]
        for (i, h) in next.enumerated() { heights.append(h); at.append(from + meters * Double(i + 1) / Double(next.count)) }
    }
}

extension LoopFinder {
    /// Assumption, the middle of what the search for a flat loop tries.
    static let steepMeters = 12.0

    /// A spot on a way: `at` metres from the first end of the edge, along its line.
    private struct Spot { var edge: Int32, at: Double, length: Double, away: Double }

    /// The good way from one place to another for this sport. nil when there is none, or when the task was cancelled.
    /// `avoidsSteep`: a metre up counts as much as `steepMeters` of flat way, so the way leads around a hill where that is not much farther.
    public func way(from a: WayPoint, to b: WayPoint, avoidsSteep: Bool = false) -> RoutedWay? {
        guard r.nodeCount > 0, let s = spot(near: a), let t = spot(near: b) else { return nil }
        let w = weight(Weight(style: avoidsSteep ? .avoid(Self.steepMeters) : .plain, ground: .any))
        func cost(_ step: Int32, share: Double) -> Double { let c = w[Int(step)]; return c == .infinity ? .infinity : Double(c) * share }
        func out(_ spot: Spot, forward: Bool) -> Double { forward ? 1 - spot.at / spot.length : spot.at / spot.length }

        if s.edge == t.edge {
            let step = s.edge << 1 | (t.at >= s.at ? 0 : 1)
            if open(step) {
                let h = heights(s, t)
                var up = HeightMarks(h[0])
                up.add(Array(h.dropFirst()), over: abs(t.at - s.at))
                return RoutedWay(line: part(step, s, t).map(\.fix), heights: up.heights, heightsAtM: up.at, startAwayM: s.away, endAwayM: t.away)
            }
        }

        var state: [Int32: (cost: Double, came: Int32)] = [:], settled = Set<Int32>(), queue = Heap()
        let goal = r.points[Int(r.start(t.edge << 1))], other = r.points[Int(r.end(t.edge << 1))]
        // Never more than what is left, so that the first good way found is the best one.
        func ahead(_ n: Int32) -> Double {
            let p = r.points[Int(n)]
            return max(0, min(p.meters(to: goal), p.meters(to: other)) * 0.98)
        }
        func reach(_ n: Int32, _ c: Double, by step: Int32) {
            guard c < (state[n]?.cost ?? .infinity) else { return }
            state[n] = (c, step)
            queue.push(Float(c + ahead(n)), n)
        }
        reach(r.end(s.edge << 1), cost(s.edge << 1, share: out(s, forward: true)), by: -1)
        reach(r.start(s.edge << 1), cost(s.edge << 1 | 1, share: out(s, forward: false)), by: -1)

        var best: (cost: Double, node: Int32, last: Int32)?
        while let (f, v) = queue.pop() {
            if let best, Double(f) >= best.cost { break }
            guard settled.insert(v).inserted, let here = state[v] else { continue }
            if settled.count % 2_048 == 0, Task.isCancelled { return nil }
            for d: Int32 in 0...1 {
                let step = t.edge << 1 | d
                guard r.start(step) == v else { continue }
                let c = here.cost + cost(step, share: d == 0 ? t.at / t.length : 1 - t.at / t.length)
                if c < best?.cost ?? .infinity { best = (c, v, step) }
            }
            for k in Int(r.first[Int(v)])..<Int(r.first[Int(v) + 1]) {
                let step = r.out[k], c = w[Int(step)]
                if c < .infinity { reach(r.end(step), here.cost + Double(c), by: step) }
            }
        }
        guard let best else { return nil }
        var steps: [Int32] = [], at = best.node
        while let step = state[at]?.came, step >= 0 { steps.append(step); at = r.start(step) }
        steps.reverse()

        // From the spot to the first junction, over the junctions, and to the second spot.
        let leaving = s.edge << 1 | (r.end(s.edge << 1) == at && cost(s.edge << 1, share: out(s, forward: true)) <= state[at]!.cost + 0.01 ? 0 : 1)
        func length(_ l: [WayPoint]) -> Double { zip(l, l.dropFirst()).reduce(0) { $0 + $1.0.meters(to: $1.1) } }
        var line = cut(r.shape(leaving), from: leaving & 1 == 0 ? s.at : s.length - s.at, to: s.length)
        var up = HeightMarks(height(s))
        up.add(out(s, forward: leaving & 1 == 0) >= 0.5 ? r.heightsAhead(leaving) : [Double(r.heights[Int(at)])], over: length(line))
        for step in steps {
            let shape = r.shape(step)
            line += shape.dropFirst()
            up.add(r.heightsAhead(step), over: length(shape))
        }
        let last = best.last, share = last & 1 == 0 ? t.at : t.length - t.at
        line += cut(r.shape(last), from: 0, to: share).dropFirst()
        up.add((share / t.length >= 0.5 ? Array(r.heightsAhead(last).dropLast()) : []) + [height(t)], over: share)
        return RoutedWay(line: line.map(\.fix), heights: up.heights, heightsAtM: up.at, startAwayM: s.away, endAwayM: t.away)
    }

    /// The spot on a way of this sport closest to a place, in the network most ways belong to.
    private func spot(near p: WayPoint) -> Spot? {
        var best: Spot?
        for cells in [1, 3, 8] {
            var seen = Set<Int32>()
            each(around: p, cells: cells) { n in
                guard main[Int(n)] else { return }
                for k in Int(r.first[Int(n)])..<Int(r.first[Int(n) + 1]) {
                    let e = r.out[k] >> 1
                    guard open(e << 1) || open(e << 1 | 1), seen.insert(e).inserted else { continue }
                    let line = r.shape(e << 1)
                    var along = 0.0, found: (at: Double, away: Double) = (0, .infinity)
                    for (a, b) in zip(line, line.dropFirst()) {
                        let length = a.meters(to: b), o = RouteMatch.offset(p.fix, fromSegment: a.fix, b.fix)
                        if o.off < found.away { found = (along + o.at * length, o.off) }
                        along += length
                    }
                    if along > 0, found.away < best?.away ?? .infinity { best = Spot(edge: e, at: min(along, found.at), length: along, away: found.away) }
                }
            }
            // A long way without junctions close by can lie nearer than the first one found.
            if let best, best.away <= 100 { return best }
        }
        return best
    }

    private func height(_ s: Spot) -> Double {
        let a = Double(r.heights[Int(r.start(s.edge << 1))]), b = Double(r.heights[Int(r.end(s.edge << 1))])
        return a + (b - a) * s.at / s.length
    }

    private func heights(_ s: Spot, _ t: Spot) -> [Double] {
        guard abs(t.at - s.at) >= s.length / 2 else { return [height(s), height(t)] }
        return [height(s)] + r.heightsAhead(s.edge << 1 | (t.at >= s.at ? 0 : 1)).dropLast() + [height(t)]
    }

    /// The part of one edge between two spots on it, in the direction of `step`.
    private func part(_ step: Int32, _ s: Spot, _ t: Spot) -> [WayPoint] {
        step & 1 == 0 ? cut(r.shape(step), from: s.at, to: t.at) : cut(r.shape(step), from: s.length - s.at, to: s.length - t.at)
    }

    /// The line between two distances along it, both ends included.
    private func cut(_ line: [WayPoint], from: Double, to: Double) -> [WayPoint] {
        var out: [WayPoint] = [], along = 0.0
        func point(_ a: WayPoint, _ b: WayPoint, _ f: Double) -> WayPoint {
            WayPoint(lat: a.lat + Int32((Double(b.lat - a.lat) * f).rounded()), lon: a.lon + Int32((Double(b.lon - a.lon) * f).rounded()))
        }
        for (a, b) in zip(line, line.dropFirst()) {
            let length = a.meters(to: b), end = along + length
            if length > 0, end >= from, along <= to {
                if out.isEmpty { out.append(point(a, b, min(1, max(0, (from - along) / length)))) }
                out.append(point(a, b, min(1, max(0, (to - along) / length))))
            }
            along = end
        }
        if out.isEmpty, let last = line.last { out = [last, last] }
        return out
    }
}
