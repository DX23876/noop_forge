import Foundation

// RoutePlan.swift: a way the wearer sets point by point.
//
// The points are the wearer's. Between two of them lies a leg: a path somebody found (map data on the phone, Apple's directions after a yes, a
// file), or a straight line. An edit never draws anything by itself: it leaves the legs it touches open, and the host fills them (`fill`). An open
// leg is drawn as a straight line meanwhile, so the map answers a tap at once.
//
// Undo is a copy of the plan from before: it is a value.
//
// A line from Apple's directions may be shown and followed, never kept: `Leg.encode` writes the wearer's two points and how far it was between them.
// That is the one place where it is decided, so nothing that stores, sends or exports a plan can hold more. Read again, the leg waits for its line
// (`isBare`) and is asked for as an open one is; without an answer it stays the straight line between the points.
//
// Analysis migration required: no. The wearer's input.

public struct RoutePlan: Codable, Equatable, Sendable {
    public enum Shape: String, Codable, CaseIterable, Sendable { case oneWay, outAndBack, loop }
    /// Where the line of a leg comes from.
    public enum Source: String, Codable, CaseIterable, Sendable {
        /// Not looked for yet.
        case open
        case straight
        /// Map data on the phone (`WayRegion`): `RouteCredits` belongs beside it.
        case region
        case apple
        case file
    }

    public struct Leg: Codable, Equatable, Sendable {
        public var from: RouteFix, to: RouteFix
        public var line: [RouteFix]
        /// Heights at even steps along the way, not one for each point. nil when they are not known.
        public var heights: [Double]?
        public var source: Source
        /// Metres of it that follow no path.
        public var straightM: Double
        /// A leg of Apple's as it was read from a store: only the points are there. How far the way was then, else nil.
        private(set) var keptM: Double?
        public var isBare: Bool { keptM != nil }
        /// Drawn as what it is, a line that follows no path.
        public var isStraight: Bool { source == .open || source == .straight || isBare }

        static func open(_ a: RouteFix, _ b: RouteFix) -> Leg { Leg(from: a, to: b, line: [a, b], heights: nil, source: .open, straightM: 0) }
        public var meters: Double { keptM ?? RouteMatch.length(line) }
        /// The same way walked from its end.
        var reversed: Leg {
            var l = Leg(from: to, to: from, line: Array(line.reversed()), heights: heights.map { Array($0.reversed()) }, source: source, straightM: straightM)
            l.keptM = keptM
            return l
        }
        /// As it may be kept and given on.
        var kept: Leg {
            guard source == .apple, !isBare else { return self }
            var l = Leg(from: from, to: to, line: [from, to], heights: nil, source: .apple, straightM: straightM)
            l.keptM = meters
            return l
        }

        init(from: RouteFix, to: RouteFix, line: [RouteFix], heights: [Double]?, source: Source, straightM: Double) {
            self.from = from; self.to = to; self.line = line; self.heights = heights; self.source = source; self.straightM = straightM
        }

        enum CodingKeys: String, CodingKey { case from, to, line, heights, source, straightM, meters }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            from = try c.decode(RouteFix.self, forKey: .from); to = try c.decode(RouteFix.self, forKey: .to)
            let read = RouteMatch.decode(try c.decode(String.self, forKey: .line)) ?? []
            line = read.count >= 2 ? read : [from, to]
            heights = try c.decodeIfPresent([Double].self, forKey: .heights)
            // A source a newer app wrote is looked for again.
            source = Source(rawValue: try c.decode(String.self, forKey: .source)) ?? .open
            straightM = try c.decodeIfPresent(Double.self, forKey: .straightM) ?? 0
            guard source == .apple else { return }
            keptM = try c.decodeIfPresent(Double.self, forKey: .meters).flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? RouteMatch.length(line)
            line = [from, to]; heights = nil
        }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(from, forKey: .from); try c.encode(to, forKey: .to)
            let l = kept
            try c.encodeIfPresent(l.keptM?.rounded(), forKey: .meters)
            try c.encode(RouteMatch.encode(l.line), forKey: .line)
            try c.encodeIfPresent(l.heights?.map { ($0 * 10).rounded() / 10 }, forKey: .heights)
            try c.encode(source.rawValue, forKey: .source); try c.encode(straightM.rounded(), forKey: .straightM)
        }
    }

    /// What the wearer can do to a plan.
    public enum Edit: Equatable, Sendable {
        case add(RouteFix)
        case insert(RouteFix, after: Int)
        case move(Int, to: RouteFix)
        case remove(Int)
        case shape(Shape)
        case family(PlannedDay.Family)
        /// The other way round. A loop still starts where it starts; a way out and back is the same both ways.
        case reverse
        /// Around steep climbs where the map data on the phone knows the heights.
        case avoidSteep(Bool)
        /// Looks for every way again, after the wearer chose another way of finding them. A line from a file stays.
        case reopen
    }

    public private(set) var points: [RouteFix]
    public private(set) var legs: [Leg]
    public private(set) var shape: Shape
    public private(set) var family: PlannedDay.Family
    /// Only ways out of map data can follow this wish: no other source says how steep a path is before it is chosen.
    public private(set) var avoidsSteep = false

    /// The sports a way is planned for.
    public static let families: [PlannedDay.Family] = [.running, .walking, .hiking, .cycling]
    /// Assumption: more points than this are no longer set by hand.
    public static let mostPoints = 80
    /// A path that ends farther from the point than this does not lead there, metres. Assumption.
    static let farM = 250.0
    /// The way from a point to its path is not worth a word up to here, metres. Assumption.
    static let beside = 40.0

    public init(family: PlannedDay.Family = .running, shape: Shape = .oneWay) {
        points = []; legs = []; self.shape = shape
        self.family = Self.families.contains(family) ? family : .walking
    }

    enum CodingKeys: String, CodingKey { case points, legs, shape, family, avoidsSteep }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let read = try c.decode([RouteFix].self, forKey: .points)
        guard read.allSatisfy(RouteTrack.isValid) else { throw DecodingError.dataCorruptedError(forKey: .points, in: c, debugDescription: "position") }
        points = Array(read.prefix(Self.mostPoints))
        legs = try c.decode([Leg].self, forKey: .legs)
        shape = Shape(rawValue: try c.decode(String.self, forKey: .shape)) ?? .oneWay
        family = PlannedDay.Family(rawValue: try c.decode(String.self, forKey: .family)) ?? .walking
        avoidsSteep = try c.decodeIfPresent(Bool.self, forKey: .avoidsSteep) ?? false
        arrange()
    }

    // MARK: Editing

    public var isFull: Bool { points.count >= Self.mostPoints }

    /// The plan after an edit. One that cannot be done (a point that is none, no room for more) changes nothing.
    public func applying(_ edit: Edit) -> RoutePlan {
        var p = self
        switch edit {
        case .add(let fix):
            guard let at = Self.place(fix), !isFull, at != points.last else { return self }
            p.points.append(at)
        case .insert(let fix, let i):
            guard let at = Self.place(fix), !isFull, points.indices.contains(i), at != points[i] else { return self }
            p.points.insert(at, at: i + 1)
        case .move(let i, let fix):
            guard let at = Self.place(fix), points.indices.contains(i) else { return self }
            p.points[i] = at
        case .remove(let i):
            guard points.indices.contains(i) else { return self }
            p.points.remove(at: i)
        case .shape(let s): p.shape = s
        case .family(let f):
            guard Self.families.contains(f) else { return self }
            p.family = f
            // On foot is on foot. A ride may not go everywhere a walk does.
            if (f == .cycling) != (family == .cycling) { p.reopen(bare: true) }
        case .reopen: p.reopen(bare: false)
        case .reverse:
            guard canReverse else { return self }
            let way: [RouteFix] = points.reversed()
            p.points = shape == .loop ? [points[0]] + Array(way.dropLast()) : way
            // A ride may not go back along every way it came: those are looked for again.
            let rides = family == .cycling
            p.legs = legs.reversed().map { (l: Leg) -> Leg in
                if rides, l.source == .region || l.source == .apple { return Leg.open(l.to, l.from) }
                return l.reversed
            }
        case .avoidSteep(let on):
            guard on != avoidsSteep else { return self }
            p.avoidsSteep = on
            p.legs = legs.map { (l: Leg) -> Leg in l.source == .region ? Leg.open(l.from, l.to) : l }
        }
        p.arrange()
        return p
    }

    public var canReverse: Bool { isReady && shape != .outAndBack }

    /// Whether the way can be cut in two at a point: one with some way before and behind it.
    public func canSplit(at i: Int) -> Bool { i > 0 && (shape == .loop ? i < points.count : i < points.count - 1) }

    /// The way up to a point and the way from there on, each with the lines it has. Of a loop the second one leads back to the start. A way out and
    /// back stays one on both sides.
    public func split(at i: Int) -> (first: RoutePlan, second: RoutePlan)? {
        guard canSplit(at: i) else { return nil }
        var a = self, b = self
        a.points = Array(points[...i])
        b.points = Array(points[i...])
        if shape == .loop {
            a.shape = .oneWay; b.shape = .oneWay
            b.points.append(points[0])
        }
        a.arrange(); b.arrange()
        return (a, b)
    }

    /// A bare leg is looked for in any case. Opened, it would forget how far it was.
    private mutating func reopen(bare: Bool) { legs = legs.map { $0.source == .file || ($0.isBare && !bare) ? $0 : .open($0.from, $0.to) } }

    /// A position as a leg stores it, about a metre exact.
    private static func place(_ f: RouteFix) -> RouteFix? {
        guard RouteTrack.isValid(f) else { return nil }
        return RouteFix(lat: (f.lat * 1e5).rounded() / 1e5, lon: (f.lon * 1e5).rounded() / 1e5)
    }

    /// The legs the points ask for: one that is known stays, every other one is open.
    private mutating func arrange() {
        var ends = zip(points, points.dropFirst()).map { ($0, $1) }
        if shape == .loop, points.count >= 2, let a = points.first, let z = points.last, a != z { ends.append((z, a)) }
        let known = legs
        legs = ends.map { a, b in known.first { $0.from == a && $0.to == b } ?? .open(a, b) }
    }

    // MARK: Finding the ways

    public struct Gap: Equatable, Hashable, Sendable { public var from: RouteFix, to: RouteFix }
    /// The legs nobody looked for yet, and those whose line was not kept.
    public var gaps: [Gap] {
        var out: [Gap] = []
        for l in legs where l.source == .open || l.isBare {
            let g = Gap(from: l.from, to: l.to)
            if !out.contains(g) { out.append(g) }
        }
        return out
    }

    /// Lays a found path into the open legs between two points. False when it does not lead from the one to the other: the leg then stays open.
    /// An answer for a leg that is gone meanwhile changes nothing.
    @discardableResult
    public mutating func fill(_ gap: Gap, path: [RouteFix], heights: [Double]? = nil, source: Source) -> Bool {
        let path = path.filter(RouteTrack.isValid)
        guard let a = path.first, let z = path.last, path.count >= 2 else { return false }
        let before = RouteMatch.distance(gap.from, a), after = RouteMatch.distance(z, gap.to)
        guard before <= Self.farM, after <= Self.farM else { return false }
        var line = [gap.from]
        for f in path + [gap.to] where RouteMatch.distance(line[line.count - 1], f) >= 0.5 { line.append(f) }
        if line.count < 2 { line.append(gap.to) }
        let aside = (before > Self.beside ? before : 0) + (after > Self.beside ? after : 0)
        for i in legs.indices where (legs[i].source == .open || legs[i].isBare) && legs[i].from == gap.from && legs[i].to == gap.to {
            legs[i] = Leg(from: gap.from, to: gap.to, line: line, heights: heights, source: source, straightM: aside)
        }
        return true
    }

    /// Makes what is still open a straight line. A bare leg is drawn as one already and keeps what is known of it.
    public mutating func fillStraight() {
        for i in legs.indices where legs[i].source == .open {
            let l = legs[i]
            legs[i] = Leg(from: l.from, to: l.to, line: [l.from, l.to], heights: nil, source: .straight, straightM: l.meters)
        }
    }

    // MARK: What it comes to

    /// The whole way as it is walked, there and back where it is one.
    public var line: [RouteFix] {
        var out: [RouteFix] = []
        for l in legs { for f in l.line where out.last != f { out.append(f) } }
        if out.isEmpty { return points }
        return shape == .outAndBack ? out + out.reversed().dropFirst() : out
    }
    public var meters: Double { twice * legs.reduce(0) { $0 + $1.meters } }
    /// Metres that follow no path.
    public var straightMeters: Double { twice * legs.reduce(0) { $0 + ($1.source == .open ? $1.meters : $1.straightM) } }
    private var twice: Double { shape == .outAndBack ? 2 : 1 }

    /// Metres up, counted as everywhere (`CourseRoute`). nil unless the height of every leg is known.
    public var climb: Double? {
        guard !legs.isEmpty else { return nil }
        var all: [Double] = []
        for l in legs {
            guard let h = l.heights, !h.isEmpty else { return nil }
            all += h
        }
        return CourseRoute.climb(shape == .outAndBack ? all + all.reversed() : all)
    }

    public var usesApple: Bool { legs.contains { $0.source == .apple } }
    /// Part of it is only known by its points.
    public var isBare: Bool { legs.contains(where: \.isBare) }
    /// The plan as it may be kept and given on: without a line of Apple's.
    public var kept: RoutePlan {
        var p = self
        p.legs = legs.map(\.kept)
        return p
    }
    public var usesMapData: Bool { legs.contains { $0.source == .region } }
    public var isReady: Bool { points.count >= 2 && !legs.isEmpty }
    /// Long enough to be followed in a workout.
    public var canBeFollowed: Bool { isReady && RouteToFollow(line) != nil }

    /// The line with its heights, evenly spaced. Without heights where a leg does not know its own. Empty before there is a way.
    public var profile: [CoursePoint] {
        guard isReady else { return [] }
        let knows = legs.allSatisfy { !($0.heights ?? []).isEmpty }
        var out: [CoursePoint] = []
        for l in legs {
            let total = RouteMatch.length(l.line)
            var at = 0.0
            for (i, f) in l.line.enumerated() {
                if i > 0 { at += RouteMatch.distance(l.line[i - 1], f) }
                guard knows, let h = l.heights else { out.append(CoursePoint(lat: f.lat, lon: f.lon)); continue }
                // Points of a line lie far apart where it is straight: the heights in between come along.
                if i > 0, total > 0 {
                    let a = l.line[i - 1], from = at - RouteMatch.distance(a, f), step = total / Double(max(1, h.count - 1))
                    var k = Int(from / step) + 1
                    while Double(k) * step < at - 0.5, k < h.count - 1 {
                        let t = (Double(k) * step - from) / max(0.001, at - from)
                        if t > 0 { out.append(CoursePoint(lat: a.lat + (f.lat - a.lat) * t, lon: a.lon + (f.lon - a.lon) * t, elevationM: h[k])) }
                        k += 1
                    }
                }
                let place = total > 0 ? at / total * Double(h.count - 1) : 0, j = min(h.count - 1, Int(place)), next = min(h.count - 1, j + 1)
                out.append(CoursePoint(lat: f.lat, lon: f.lon, elevationM: h[j] + (h[next] - h[j]) * (place - Double(j))))
            }
        }
        return shape == .outAndBack ? out + out.reversed().dropFirst() : out
    }

    /// How it goes at the wearer's own pace, section by section where the heights are known.
    public func pacing(_ pacer: RoutePacer?) -> RoutePacing? {
        guard isReady else { return nil }
        return RoutePacing(profile, meters: meters, pacer: pacer, family: family)
    }

    // MARK: From a file

    /// A course from a file as a plan: about a point a kilometre, so that a part of it can be moved.
    public init(file raw: [CoursePoint], family: PlannedDay.Family) throws {
        let course = try CourseRoute.build(raw)
        self.init(family: family)
        let places = raw.filter { CourseRoute.isValid($0) }.map { RouteFix(lat: $0.lat, lon: $0.lon) }
        let line = RouteMatch.simplified(places, toleranceM: 3).compactMap(Self.place)
        var along = [0.0]
        for (a, b) in zip(line, line.dropFirst()) { along.append(along[along.count - 1] + RouteMatch.distance(a, b)) }
        let total = along[along.count - 1]
        guard line.count >= 2, total > 0 else { throw CourseRouteError.tooShort }
        let parts = min(12, max(1, Int((total / 1_000).rounded())))
        var cuts = [0]
        for k in 1...parts {
            let aim = total * Double(k) / Double(parts)
            let i = k == parts ? line.count - 1 : (along.firstIndex { $0 >= aim } ?? line.count - 1)
            // Two points at one place would make a leg without a length.
            if i > cuts[cuts.count - 1], line[i] != line[cuts[cuts.count - 1]] { cuts.append(i) }
        }
        guard cuts.count >= 2 else { throw CourseRouteError.tooShort }
        points = cuts.map { line[$0] }
        legs = zip(cuts, cuts.dropFirst()).map { a, b in
            var heights: [Double]?
            if course.hasElevation {
                let from = along[a] / total * course.lengthM, to = along[b] / total * course.lengthM
                let inside = course.samples.filter { $0.distanceM >= from - 1 && $0.distanceM <= to + 1 }.map(\.elevationM)
                heights = inside.isEmpty ? [course.samples[course.sampleIndex(at: from)].elevationM] : inside
            }
            return Leg(from: line[a], to: line[b], line: Array(line[a...b]), heights: heights, source: .file, straightM: 0)
        }
    }
}
