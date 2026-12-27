import Foundation

// MARK: - Heat form: how used somebody is to training in the heat
//
// Counted from sessions, never measured. A day with about an hour in the heat adds, a day without takes a little away.
//
// Sources: Racinais et al. 2015, Consensus recommendations on training and competing in the heat (Sports Med
// 45:925-938, doi:10.1007/s40279-015-0343-6, PMC4473280): repeated exercise in the heat over one to two weeks. Daanen,
// Racinais, Periard 2018 (Sports Med 48:409-430, doi:10.1007/s40279-017-0808-x, PMC5775394): after the last heat day
// about 2.5 percent of the adaptation of pulse and core temperature is lost per day. Both were read as abstracts and
// summaries on 2026-12-26, not in full.
//
// Analysis migration required: no. Computed when shown.

/// The heat in one session.
public struct SessionHeat: Codable, Equatable, Sendable {
    public enum Source: String, Codable, CaseIterable, Sendable {
        /// From the weather at the place and hours of the session.
        case weather
        /// The wearer said it was hot, or was not.
        case wearer
    }
    /// Local day of the start.
    public var day: String
    public var source: Source
    /// The mean heat load and the hottest hour; nil when only the wearer's word is known.
    public var load: Double?
    public var peak: Double?
    /// Minutes in the heat.
    public var hotMinutes: Double
    /// True when the sun was estimated from its height alone, because the weather named neither radiation nor cloud.
    public var sunEstimated: Bool

    public var heatClass: HeatClass? { load.map(HeatClass.of(load:)) }

    public init(day: String, source: Source, load: Double? = nil, peak: Double? = nil, hotMinutes: Double, sunEstimated: Bool = false) {
        self.day = day; self.source = source; self.load = load; self.peak = peak
        self.hotMinutes = max(0, hotMinutes); self.sunEstimated = sunEstimated
    }
}

/// The weather of one hour at one place, as the caller has it. The place is rounded as it leaves the phone.
public struct HeatHour: Codable, Equatable, Sendable {
    /// One decimal of a degree, about 10 km (`OpenMeteo.rounded`).
    public var lat: Double
    public var lon: Double
    /// Start of the hour, unix seconds.
    public var ts: Int
    public var conditions: RaceConditions
    public init(lat: Double, lon: Double, ts: Int, conditions: RaceConditions) {
        self.lat = OpenMeteo.rounded(lat); self.lon = OpenMeteo.rounded(lon)
        self.ts = Self.hour(ts); self.conditions = conditions
    }
    /// Whatever sent it, place and hour are rounded.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(lat: try c.decode(Double.self, forKey: .lat), lon: try c.decode(Double.self, forKey: .lon),
                  ts: try c.decode(Int.self, forKey: .ts), conditions: try c.decode(RaceConditions.self, forKey: .conditions))
    }

    static func hour(_ ts: Int) -> Int { Int((Double(ts) / 3_600).rounded(.down)) * 3_600 }
}

/// An hour whose weather is missing.
public struct HeatNeed: Codable, Equatable, Hashable, Sendable {
    public var lat: Double
    public var lon: Double
    /// Start of the hour, unix seconds.
    public var ts: Int
    public init(lat: Double, lon: Double, ts: Int) { self.lat = lat; self.lon = lon; self.ts = ts }
}

public enum HeatForm {

    /// Above this load an hour counts as heat: the lower edge of the class "hot". Assumption: the consensus asks for a
    /// raised core and skin temperature and sweating and names no weather.
    public static let hotLoad = 23.0
    /// A heat day has about an hour in the heat; 55 minutes leave room for a warm-up. Assumption.
    public static let dayMinutes = 55.0
    /// What a heat day adds of what is missing. Assumption, chosen so that seven days in a row reach 0.75 and fourteen
    /// 0.94: most of it in one week, the rest in two.
    static let gain = 0.18
    /// What a day without heat leaves (Daanen 2018).
    static let keep = 0.975
    /// Used to heat from here, until it falls below the second. Assumptions: about a week of heat days, and about two to
    /// three weeks without any.
    static let usedFrom = 0.7, usedUntil = 0.5

    // MARK: One session

    /// Where a session was in one of its hours.
    public struct Spot: Equatable, Sendable {
        public var ts: Double
        public var lat: Double
        public var lon: Double
        public init(ts: Double, lat: Double, lon: Double) { self.ts = ts; self.lat = lat; self.lon = lon }
    }

    public enum Reading: Equatable, Sendable {
        case heat(SessionHeat)
        /// Weather to ask for first.
        case needs([HeatNeed])
        /// No place is known: indoors, or outdoors without a route. Only the wearer can say whether it was hot.
        case askWearer
    }

    /// Reads one session. `spots` are positions along it, at least the first; `answer` is the wearer's word and goes
    /// before everything.
    public static func session(day: String, startTs: Int, endTs: Int, spots: [Spot], weather: [HeatHour], answer: Bool? = nil) -> Reading {
        // A clock left running overnight is no heat training: at most six hours count (assumption).
        let end = min(endTs, startTs + 6 * 3_600), minutes = Double(max(0, end - startTs)) / 60
        if let answer, spots.isEmpty { return .heat(SessionHeat(day: day, source: .wearer, hotMinutes: answer ? minutes : 0)) }
        guard let first = spots.first, minutes > 0 else { return .askWearer }
        var missing: [HeatNeed] = [], sum = 0.0, known = 0.0, hot = 0.0, peak: Double?, estimated = false
        var hour = HeatHour.hour(startTs)
        while hour < end {
            let from = max(startTs, hour), to = min(end, hour + 3_600), middle = Double(from + to) / 2, share = Double(to - from) / 60
            let spot = spots.last { $0.ts <= middle } ?? first
            if let c = nearest(spot, hour: hour, in: weather),
               let load = HeatLoad.outdoor(c, sunHeightDeg: Daylight.sunHeightDeg(lat: spot.lat, lon: spot.lon, ts: middle)) {
                sum += load * share; known += share
                if load > hotLoad { hot += share }
                peak = max(peak ?? load, load)
                if c.radiationWm2 == nil, c.cloud == nil { estimated = true }
            } else {
                missing.append(HeatNeed(lat: OpenMeteo.rounded(spot.lat), lon: OpenMeteo.rounded(spot.lon), ts: hour))
            }
            hour += 3_600
        }
        if let answer {
            return .heat(SessionHeat(day: day, source: .wearer, load: known > 0 ? sum / known : nil, peak: peak, hotMinutes: answer ? minutes : 0, sunEstimated: estimated))
        }
        guard missing.isEmpty, known > 0 else { return .needs(missing) }
        return .heat(SessionHeat(day: day, source: .weather, load: sum / known, peak: peak, hotMinutes: hot, sunEstimated: estimated))
    }

    /// The weather of the hour at the nearest place not further than about one step of the rounding.
    private static func nearest(_ s: Spot, hour: Int, in weather: [HeatHour]) -> RaceConditions? {
        let lat = OpenMeteo.rounded(s.lat), lon = OpenMeteo.rounded(s.lon)
        return weather.filter { $0.ts == hour && abs($0.lat - lat) < 0.15 && abs($0.lon - lon) < 0.15 }
            .min { abs($0.lat - lat) + abs($0.lon - lon) < abs($1.lat - lat) + abs($1.lon - lon) }?.conditions
    }

    // MARK: The form

    public enum Phase: String, Codable, CaseIterable, Sendable {
        /// No heat days to speak of.
        case none
        /// On the way: heat days, not enough yet.
        case building
        /// Used to heat.
        case used
        /// Still used to heat, with no heat day for a week or more.
        case fading
    }

    public struct State: Codable, Equatable, Sendable {
        public var phase: Phase
        /// 0 to 1.
        public var form: Double
        /// What the race model takes as "I have trained in the heat".
        public var usedToHeat: Bool
        /// Heat days in the last 14.
        public var heatDays14: Int
        public var lastHeatDay: String?
        public var daysSinceHeat: Int?
        /// Days in the heat still wanted in a row until `used`; 0 when there.
        public var daysToGo: Int
        /// The form of each day, oldest first, for a line.
        public var course: [Day]
        public struct Day: Codable, Equatable, Sendable { public var day: String; public var form: Double; public var heatDay: Bool }
    }

    /// The form today from the sessions of the last weeks. Days before the first session count as days without heat.
    public static func state(_ sessions: [SessionHeat], today: String, days: Int = 90) -> State {
        var minutes: [String: Double] = [:]
        for s in sessions { minutes[s.day, default: 0] += s.hotMinutes }
        var f = 0.0, used = false, course: [State.Day] = [], last: String?
        for back in stride(from: max(1, days) - 1, through: 0, by: -1) {
            let day = StudioDay.add(today, -back), hot = minutes[day, default: 0] >= dayMinutes
            if hot { f += (1 - f) * gain; last = day }
            // Today is not over: it takes nothing away.
            else if back > 0 { f *= keep }
            if f >= usedFrom { used = true } else if f < usedUntil { used = false }
            course.append(State.Day(day: day, form: f, heatDay: hot))
        }
        let since = last.flatMap { StudioDay.days(from: $0, to: today) }
        var togo = 0, g = f
        while !used, g < usedFrom { g += (1 - g) * gain; togo += 1 }
        let phase: Phase = used ? (since ?? 0 >= 7 ? .fading : .used) : (f >= 0.1 ? .building : .none)
        return State(phase: phase, form: f, usedToHeat: used, heatDays14: course.suffix(14).filter(\.heatDay).count,
                     lastHeatDay: last, daysSinceHeat: since, daysToGo: togo, course: course)
    }

    // MARK: Training now

    public enum Advice: String, Codable, CaseIterable, Sendable {
        case none
        /// Shorter and easier, drink, shade.
        case care
        /// Extreme heat: not at all, however used to it somebody is.
        case against
    }

    /// The advice for training at a load. Extreme heat always advises against it.
    public static func advice(load: Double, usedToHeat: Bool) -> Advice {
        switch HeatClass.of(load: load) {
        case .extreme: return .against
        case .hot: return .care
        case .warm: return usedToHeat ? .none : .care
        case .neutral, .cool: return .none
        }
    }

    // MARK: The pulse at the same work and warmth

    public struct Effort: Codable, Equatable, Sendable {
        public var id: String
        public var day: String
        public var family: PlannedDay.Family
        public var load: Double
        /// Mean metres per second on foot, mean watts on the bike.
        public var output: Double
        public var heartRate: Double
        public init(id: String, day: String, family: PlannedDay.Family, load: Double, output: Double, heartRate: Double) {
            self.id = id; self.day = day; self.family = family; self.load = load; self.output = output; self.heartRate = heartRate
        }
    }

    public struct PulseChange: Codable, Equatable, Sendable {
        public enum Direction: String, Codable, CaseIterable, Sendable { case lower, same, higher }
        public var family: PlannedDay.Family
        public var direction: Direction
        /// Beats per minute, negative = lower than before.
        public var beats: Double
        /// Sessions compared, now and before.
        public var now: Int
        public var before: Int
    }

    /// The pulse of the last two weeks against the six weeks before, only between sessions within 2 degrees of heat load
    /// and 5 percent of pace or power of each other, in the warmth (above 18). nil with fewer than two such sessions on
    /// either side. It says what changed, not why: better fitness lowers the pulse too. All limits are assumptions; less
    /// than 3 beats is called the same, since a pulse varies that much from day to day.
    public static func pulse(_ efforts: [Effort], family: PlannedDay.Family, today: String) -> PulseChange? {
        let mine = efforts.filter { $0.family == family && $0.load > 18 && $0.output > 0 && (60...220).contains($0.heartRate) }
            .compactMap { e in StudioDay.days(from: e.day, to: today).map { (e, $0) } }
        let now = mine.filter { (0..<14).contains($0.1) }.map(\.0), before = mine.filter { (14..<56).contains($0.1) }.map(\.0)
        var differences: [Double] = [], a = Set<String>(), b = Set<String>()
        for n in now { for o in before where abs(n.load - o.load) <= 2 && abs(n.output / o.output - 1) <= 0.05 {
            differences.append(n.heartRate - o.heartRate); a.insert(n.id); b.insert(o.id)
        } }
        guard a.count >= 2, b.count >= 2 else { return nil }
        differences.sort()
        let m = differences.count / 2, beats = differences.count % 2 == 1 ? differences[m] : (differences[m - 1] + differences[m]) / 2
        return PulseChange(family: family, direction: beats <= -3 ? .lower : (beats >= 3 ? .higher : .same), beats: beats, now: a.count, before: b.count)
    }
}
