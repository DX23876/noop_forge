import Foundation

// MARK: - A way section by section at even effort
//
// One place works out how long a way takes, so the time beside a route and the times of its sections cannot disagree. Without heights that is the
// distance at the wearer's own usual pace. With heights every step costs what its slope makes of it: a run by the runner's own hills
// (`PersonalGradient`), a walk by Tobler's hiking function, a ride by the steady power that gives the usual speed on the flat (`RideModel`).
//
// The usual pace already holds the hills somebody usually meets, so a hilly way is counted a little slow for people who live in the mountains
// (accepted: too slow is the safer side). Breaks are not in it.
//
// Analysis migration required: no. Computed when shown.

/// The wearer's own pace, and what a slope makes of it.
public struct RoutePacer: Equatable, Sendable {
    public var metersPerSecond: Double
    public var gradient: PersonalGradient

    public init(metersPerSecond: Double, gradient: PersonalGradient = .everyday) { self.metersPerSecond = metersPerSecond; self.gradient = gradient }

    /// Assumption: nobody lets a bicycle roll faster than this on a way with crossings, metres a second.
    static let mostRolling = 12.5

    /// Tobler 1993 ("Three presentations on geographical analysis and modeling"): speed on foot goes with exp(-3.5 |slope + 0.05|), fastest a
    /// little downhill. Here against the flat.
    static func walking(gradient: Double) -> Double {
        let g = min(GradientPace.clamp, max(-GradientPace.clamp, gradient))
        return exp(3.5 * (abs(g + 0.05) - 0.05))
    }

    /// Time on a slope over time on the flat.
    func ratio(_ family: PlannedDay.Family) -> (Double) -> Double {
        switch family {
        case .cycling:
            // The usual speed on the flat is the wearer's own, so the weight decides little (assumption: 75 kg).
            let rider = Rider(weightKg: 75)
            let watts = RideModel.power(speedMps: metersPerSecond, gradient: 0, rider: rider)
            var known: [Int: Double] = [:]
            return { g in
                // Whole promille: many steps of a way share a slope.
                let key = Int((min(GradientPace.clamp, max(-GradientPace.clamp, g)) * 1_000).rounded())
                if let r = known[key] { return r }
                let v = RideModel.speed(powerW: max(0, watts), gradient: Double(key) / 1_000, rider: rider) ?? metersPerSecond
                let held = min(max(Self.mostRolling, metersPerSecond), max(RideModel.pushingSpeed, v))
                known[key] = metersPerSecond / held
                return metersPerSecond / held
            }
        case .walking, .hiking: return Self.walking
        default: return { gradient.paceRatio(gradient: $0) }
        }
    }
}

public struct RoutePacing: Codable, Equatable, Sendable {
    public struct Section: Codable, Equatable, Hashable, Sendable, Identifiable {
        public var id: Int
        public var kind: CourseSection.Kind
        public var startM: Double, endM: Double
        /// Metres up on a climb, down on a descent, else the difference between both ends.
        public var changeM: Double
        /// Mean slope and the steepest of it, fractions, below 0 downhill.
        public var gradient: Double, steepest: Double
        /// Moving time of the section, and when it ends after the start. nil without a pace.
        public var seconds: Double?, endS: Double?
        /// Running: steep enough that walking costs less.
        public var walk: Bool
        public var lengthM: Double { endM - startM }
        public var secondsPerKm: Double? { seconds.flatMap { lengthM > 0 ? $0 / lengthM * 1_000 : nil } }
    }

    /// The height profile for a picture: 0 to 1 along the way and between its lowest and highest place, and how steep it goes up there.
    public struct Point: Codable, Equatable, Hashable, Sendable {
        public var x: Double, y: Double
        /// 0 to 3, see `level`.
        public var level: Int
    }

    public var meters: Double
    /// Whole minutes. nil without a pace.
    public var seconds: Double?
    /// Between the lowest and the highest place, metres. nil when the heights are not known.
    public var reliefM: Double?
    public var points: [Point]
    /// Empty without heights: a flat list would claim what nobody knows.
    public var sections: [Section]
    public var climbs: [Section] { sections.filter { $0.kind == .climb } }

    /// How steep a way goes up: below 3, 6 and 10 percent, and above (assumption, near the classes of `ClimbGrade.running`).
    public static func level(_ gradient: Double) -> Int { gradient < 0.03 ? 0 : (gradient < 0.06 ? 1 : (gradient < 0.10 ? 2 : 3)) }
    static let mostPoints = 160

    /// `meters` is what is said beside the way: a line whose real way is known to be longer keeps that length.
    public init?(_ profile: [CoursePoint], meters: Double, pacer: RoutePacer?, family: PlannedDay.Family) {
        guard meters.isFinite, meters > 0 else { return nil }
        self.init(try? CourseRoute.build(profile), meters: meters, pacer: pacer, family: family)
    }

    public init(_ course: CourseRoute?, meters: Double, pacer: RoutePacer?, family: PlannedDay.Family) {
        self.meters = meters
        let pacer = pacer.flatMap { $0.metersPerSecond.isFinite && $0.metersPerSecond > 0.1 ? $0 : nil }
        points = []; sections = []
        guard let course, course.hasElevation, course.samples.count > 2 else {
            seconds = pacer.map { max(60, (meters / $0.metersPerSecond / 60).rounded() * 60) }
            return
        }
        let s = course.samples
        var clock: [Double]?
        if let pacer {
            let ratio = pacer.ratio(family), scale = meters / course.lengthM
            var t = [0.0]
            t.reserveCapacity(s.count)
            for i in 0..<(s.count - 1) {
                let step = (s[i + 1].distanceM - s[i].distanceM) * scale
                t.append(t[i] + step / pacer.metersPerSecond * ratio((s[i].gradient + s[i + 1].gradient) / 2))
            }
            clock = t
            seconds = max(60, (t[t.count - 1] / 60).rounded() * 60)
        }
        let low = course.lowestM ?? 0, high = course.highestM ?? 0
        reliefM = high - low
        let count = min(Self.mostPoints, s.count)
        points = (0..<count).map { k in
            let i = k * (s.count - 1) / (count - 1)
            return Point(x: s[i].distanceM / course.lengthM, y: high > low ? (s[i].elevationM - low) / (high - low) : 0, level: Self.level(s[i].gradient))
        }
        let sport: CourseSport = family == .cycling ? .cycling : (family == .running ? .running : .trail)
        sections = CourseSections.sections(course, sport: sport).map { c in
            let a = course.sampleIndex(at: c.startM), b = max(a, course.sampleIndex(at: c.endM))
            let slopes = s[a...b].map(\.gradient)
            let down = c.kind == .descent
            let steepest = (down ? slopes.min() : slopes.max()) ?? c.gradient
            return Section(id: c.id, kind: c.kind, startM: c.startM, endM: c.endM, changeM: s[b].elevationM - s[a].elevationM, gradient: c.gradient, steepest: steepest,
                           seconds: clock.map { $0[b] - $0[a] }, endS: clock.map { $0[b] }, walk: family == .running && c.gradient >= GradientPace.walkingGradient)
        }
    }

    /// Seconds after the start at a distance along the way, at the pace of its section.
    public func seconds(at m: Double) -> Double? {
        guard let seconds else { return nil }
        guard let s = sections.last(where: { $0.startM <= m }), let own = s.seconds, let end = s.endS, s.lengthM > 0 else { return meters > 0 ? seconds * min(1, max(0, m / meters)) : nil }
        return end - own * (1 - min(1, max(0, (m - s.startM) / s.lengthM)))
    }
}
