import Foundation

// MARK: - Are you getting fitter: speed at the same pulse, month by month (running package, science.md topic 51)
//
// A heart that beats less at the same easy speed is one of the plainest signs of better endurance. The reading here is the
// other way round, because a pace says more to a runner than a pulse: how fast were they at one and the same pulse.
//
// Only steady stretches count, corrected for the climb and for the warmth of the day; where the climb is not known the run is
// left out. A month gets a point from three runs on, with the spread of its runs, and a direction is only named when it is
// larger than that spread.
//
// The Lab's "pulse at the same pace" (`FitnessInstruments.pulseAtPace`) looks at eight weeks and stays an instrument on trial.
//
// Analysis migration required: no. Computed when shown, stored nowhere.

public enum RunFitness {
    /// About a kilometre of one run.
    public struct Piece: Equatable, Hashable, Sendable {
        /// Moving seconds since the start of the run at which it began, and its length.
        public var from: Double
        public var seconds: Double
        public var meters: Double
        /// Climbed and lost, nil when nothing measured height.
        public var up: Double?
        public var down: Double?
        public var bpm: Double
        public init(from: Double, seconds: Double, meters: Double, up: Double?, down: Double?, bpm: Double) {
            self.from = from; self.seconds = seconds; self.meters = meters; self.up = up; self.down = down; self.bpm = bpm
        }
    }

    public struct Run: Equatable, Sendable {
        public var id: String
        public var day: String
        public var pieces: [Piece]
        /// `HeatLoad` of the run, nil when the weather is not known.
        public var heatLoad: Double?
        public init(id: String, day: String, pieces: [Piece], heatLoad: Double? = nil) {
            self.id = id; self.day = day; self.pieces = pieces; self.heatLoad = heatLoad
        }
    }

    // Assumptions. The first minutes the pulse is still rising; after an hour it drifts upwards by itself.
    static let window = 480.0...3_900.0
    static let minMeters = 400.0
    /// Easy to moderate: below it walking breaks and cold legs, above it the pulse lags behind the pace.
    static let pulseShare = 0.60...0.86
    /// Climb and descent together, metres per metre: steeper than this the correction is larger than the change looked for.
    static let maxHilly = 0.03
    /// A piece this far from the run's usual pace belongs to a change of pace, whose pulse lags.
    static let maxOff = 0.10
    static let minPieces = 2
    /// Pulse beats a minute a piece may lie from the pulse all are read at.
    static let reachBpm = 15.0
    /// Warmer than this heat load a run is not corrected but left out: the correction is made for races up to there.
    static let maxHeat = 24.0

    public static let months = 6
    public static let minRuns = 3
    /// The smallest change named, share of the speed. From one day to the next the pulse at one speed moves by about as much
    /// (science.md topic 51).
    public static let smallest = 0.025
    /// The same while a third or more of the runs have no weather: summer alone can make this difference (assumption).
    public static let smallestBlind = 0.05

    public enum Skipped: String, Codable, CaseIterable, Sendable {
        /// No height measured; too hilly; too hot; no steady stretch in the usual range of pulse.
        case noHeights, hilly, hot, notSteady
    }

    /// Why there is no reading at all: the one thing in the way for the most runs.
    public enum Missing: String, Codable, CaseIterable, Sendable {
        /// No resting or no highest pulse is known yet.
        case noPulseRange
        case noRuns
        /// Runs there are, but none recorded in the app with pulse and kilometres.
        case notRecorded
        case noHeights, hilly, hot, notSteady
    }

    /// What kept every one of `runs` out; nil when one of them could be read. `anyRun`: the wearer ran at all in these months.
    public static func missing(_ runs: [Run], anyRun: Bool, maxHeartRate: Double) -> Missing? {
        guard !runs.isEmpty else { return anyRun ? .notRecorded : .noRuns }
        var count: [Skipped: Int] = [:]
        for r in runs {
            guard case .failure(let why) = steady(r, maxHeartRate: maxHeartRate) else { return nil }
            count[why.reason, default: 0] += 1
        }
        let most = Skipped.allCases.max { count[$0, default: 0] < count[$1, default: 0] }
        return most.flatMap { Missing(rawValue: $0.rawValue) }
    }

    public struct Point: Codable, Equatable, Sendable {
        /// "2026-11".
        public var month: String
        public var runs: Int
        /// Metres per second at the reference pulse: the middle run, and the range that holds the middle half of them.
        public var speed: Double
        public var low: Double
        public var high: Double
    }

    public enum Direction: String, Codable, CaseIterable, Sendable { case up, steady, down, unclear }

    public struct Reading: Codable, Equatable, Sendable {
        /// The pulse every run is read at.
        public var bpm: Double
        public var points: [Point]
        /// Months with runs that were too few for a point.
        public var thin: [String]
        /// nil until three months have a point.
        public var direction: Direction?
        /// Change from the first to the last point along the line through all of them, share of the first.
        public var change: Double?
        public var used: Int
        public var withoutWeather: Int
        public var skipped: [Skipped: Int]
    }

    /// `restingHeartRate` and `maxHeartRate` are the wearer's of today and held still over all months: a resting pulse that
    /// falls as well must not be counted twice. nil without a maximum or without one usable run.
    public static func read(_ runs: [Run], today: String, maxHeartRate: Double, restingHeartRate: Double, gradient: PersonalGradient = .everyday,
                            usedToHeat: Bool = false) -> Reading? {
        guard maxHeartRate > restingHeartRate + 40, restingHeartRate > 20 else { return nil }
        let first = firstMonth(today)
        var skipped: [Skipped: Int] = [:]
        var kept: [(run: Run, pieces: [Piece])] = []
        for r in runs where String(r.day.prefix(7)) >= first && r.day <= today {
            switch steady(r, maxHeartRate: maxHeartRate) {
            case .success(let p): kept.append((r, p))
            case .failure(let why): skipped[why.reason, default: 0] += 1
            }
        }
        // The pulse the wearer runs at most: least has to be carried over from other pulses.
        guard let bpm = median(kept.flatMap { $0.pieces.map(\.bpm) }).map({ $0.rounded() }) else { return nil }
        var byMonth: [String: [Double]] = [:], used = 0, blind = 0
        for (run, pieces) in kept {
            let speeds = pieces.filter { abs($0.bpm - bpm) <= reachBpm }.map { piece -> Double in
                let flat = piece.meters / piece.seconds * climb(piece, gradient)
                let cool = flat * (1 + heat(run.heatLoad, seconds: piece.from + piece.seconds / 2, usedToHeat: usedToHeat))
                // Speed grows in a straight line with the pulse above rest, over the few beats it is carried here.
                return cool * (bpm - restingHeartRate) / (piece.bpm - restingHeartRate)
            }
            guard speeds.count >= minPieces, let v = median(speeds) else { skipped[.notSteady, default: 0] += 1; continue }
            byMonth[String(run.day.prefix(7)), default: []].append(v)
            used += 1
            if run.heatLoad == nil { blind += 1 }
        }
        guard used > 0 else { return nil }
        let points = byMonth.filter { $0.value.count >= minRuns }.sorted { $0.key < $1.key }.map { month, v -> Point in
            let s = v.sorted()
            return Point(month: month, runs: s.count, speed: median(s) ?? 0, low: quantile(s, 0.25), high: quantile(s, 0.75))
        }
        var out = Reading(bpm: bpm, points: points, thin: byMonth.filter { $0.value.count < minRuns }.keys.sorted(), direction: nil, change: nil,
                          used: used, withoutWeather: blind, skipped: skipped)
        if points.count >= 3 { judge(&out, byMonth: byMonth) }
        return out
    }

    // MARK: The parts

    struct Why: Error { var reason: Skipped }

    /// The steady pieces of a run whose climb is known.
    static func steady(_ r: Run, maxHeartRate: Double) -> Result<[Piece], Why> {
        let all = r.pieces.filter { $0.seconds > 0 && $0.meters >= minMeters && $0.bpm > 0 }
        guard !all.isEmpty else { return .failure(Why(reason: .notSteady)) }
        if let h = r.heatLoad, h > maxHeat { return .failure(Why(reason: .hot)) }
        let measured = all.filter { $0.up != nil && $0.down != nil }
        guard !measured.isEmpty else { return .failure(Why(reason: .noHeights)) }
        let level = measured.filter { ($0.up! + $0.down!) / $0.meters <= maxHilly }
        guard !level.isEmpty else { return .failure(Why(reason: .hilly)) }
        let timed = level.filter { window.contains($0.from) && $0.from + $0.seconds <= window.upperBound
            && pulseShare.contains($0.bpm / maxHeartRate) && (1.4...6.5).contains($0.meters / $0.seconds) }
        guard let usual = median(timed.map { $0.meters / $0.seconds }) else { return .failure(Why(reason: .notSteady)) }
        let even = timed.filter { abs($0.meters / $0.seconds / usual - 1) <= maxOff }
        return even.count >= minPieces ? .success(even) : .failure(Why(reason: .notSteady))
    }

    /// How much faster the same effort were on the flat: the climb taken over one part of the piece and the descent over the
    /// rest, both as steep as they were on average.
    static func climb(_ p: Piece, _ gradient: PersonalGradient) -> Double {
        guard let up = p.up, let down = p.down, up + down > 0 else { return 1 }
        let g = min(0.3, (up + down) / p.meters), share = up / (up + down)
        return share * gradient.paceRatio(gradient: g) + (1 - share) * gradient.paceRatio(gradient: -g)
    }

    /// What warmth costs at the same effort, as the race model has it. Cold is left alone: it slows a race, but it lowers the
    /// pulse as well, so a correction would make every winter run look better than it was.
    static func heat(_ load: Double?, seconds: Double, usedToHeat: Bool) -> Double {
        guard let load, load > WeatherEffect.best.upperBound else { return 0 }
        return WeatherEffect.temperature(load: load, seconds: seconds, usedToHeat: usedToHeat).value
    }

    /// The line through the months' points and whether it stands out of the spread of the runs.
    private static func judge(_ r: inout Reading, byMonth: [String: [Double]]) {
        let p = r.points, x = p.map { Double(index($0.month)) }
        var slopes: [Double] = []
        for i in p.indices { for j in p.indices where j > i { slopes.append((p[j].speed - p[i].speed) / (x[j] - x[i])) } }
        guard let slope = median(slopes), p[0].speed > 0 else { return }
        let span = x[x.count - 1] - x[0], change = slope * span / p[0].speed
        r.change = change
        // The standard error of a month's middle run, from how the runs of all months scatter about their own middle.
        let rest = p.flatMap { point in (byMonth[point.month] ?? []).map { $0 / point.speed - 1 } }
        let free = Double(max(1, rest.count - p.count))
        let scatter = (rest.reduce(0) { $0 + $1 * $1 } / free).squareRoot()
        let ends = [p[0], p[p.count - 1]].reduce(0) { $0 + 1 / Double($1.runs) }
        let doubt = 2 * 1.25 * scatter * ends.squareRoot()
        let least = Double(r.withoutWeather) * 3 >= Double(r.used) ? smallestBlind : smallest
        if abs(change) >= least, abs(change) > doubt { r.direction = change > 0 ? .up : .down }
        // Steady is a finding of its own: a change worth naming would have been seen.
        else if abs(change) < least, doubt <= max(smallestBlind, 2 * least) { r.direction = .steady }
        else { r.direction = .unclear }
    }

    static func index(_ month: String) -> Int {
        let p = month.split(separator: "-").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 12 + p[1] : 0
    }

    /// The first month read: the running one and the five before it.
    static func firstMonth(_ today: String) -> String {
        let i = index(String(today.prefix(7))) - (months - 1) - 1
        return String(format: "%04d-%02d", i / 12, i % 12 + 1)
    }

    static func median(_ v: [Double]) -> Double? { v.isEmpty ? nil : quantile(v.sorted(), 0.5) }

    static func quantile(_ sorted: [Double], _ q: Double) -> Double {
        guard let last = sorted.last else { return 0 }
        let at = Double(sorted.count - 1) * q, i = Int(at)
        return i + 1 < sorted.count ? sorted[i] + (sorted[i + 1] - sorted[i]) * (at - Double(i)) : last
    }
}
