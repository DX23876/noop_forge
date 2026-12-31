import Foundation
import WhoopProtocol

// EnergyBattery.swift: how much of the day's energy is left, 0 to 100, from waking until bedtime.
//
// RULES FOR THIS FILE. Published patents reach close to it (EP3677171B1, US9519755B2, US10966647B2); this is no legal
// advice, only what the code keeps to:
// - Sleep pressure comes from sleep and time awake alone. Neither the battery nor any heart rate variability adjusts it.
// - No bedtime is recommended and no need for sleep is worked out from the battery and the sleep pressure. The forecast
//   runs to the wearer's usual bedtime and says nothing about when to go to bed.
// - The wearer is not put into one of several states out of a table of scored patterns.
// - No ratio of low to high frequency of heart rate variability.
// - The battery never feeds Charge or any other score.
//
// Nothing here is measured energy. It is an estimate that puts what the app already knows on one scale:
//
// - Time awake and sleep: "process S", sleep pressure, of the two-process model (Daan S, Beersma DGM, Borbély AA 1984,
//   Am J Physiol 246:R161-R183). It rises awake towards 1 with a time constant of 18.2 hours and falls asleep towards 0
//   with one of 4.2 hours. Both constants were fitted to young adults and differ between people. They were read in
//   descriptions of the paper, not in the paper itself.
// - Load: Banister's training impulse (Banister EW 1991; Morton RH et al. 1990), minutes x share of the heart rate reserve
//   x its weight, with the pair of constants the training load of the app uses (`StrainScorer.banisterCoefficients`).
// - Stress: the app's own hourly reading (`DaytimeStress`) against the calm pulse of the wearer's last thirty days. Before
//   that baseline exists there is no stress part: a day measured against itself cannot tell a tense day from a calm one.
//   Hours of walking are left out by that reading; training and the time the pulse needs to come down after it are left
//   out here.
// - The morning: the night through process S, and Charge.
//
// NO SOURCE, chosen so that ordinary days use the scale: every constant marked ASSUMPTION. They were never checked against
// how people feel; `EnergyBatteryCheck` is prepared for that. What they were chosen for stands in the tests: a calm day
// ends well above the floor, an ordinary hard hour leaves room, only a very hard or very long day comes near it.
//
// Process C, the inner clock, is left out. The three-process model needs it to predict sleepiness (Ingre et al. 2014,
// PMC4203690, read in summaries). Here it would move the value without anything the page could name as the cause, and its
// phase is unknown after a night shift or a flight. The tests print the day with and without it.
//
// Analysis migration required: no. Computed when read, stored nowhere.
public enum EnergyBattery {

    // MARK: Constants

    /// Hours, Daan et al. 1984.
    static let riseHours = 18.2, fallHours = 4.2
    /// Sleep pressure at bedtime and at waking in somebody who is awake 16 and asleep 8 hours every day: where the rise and
    /// the fall meet. The start of a history that begins unknown.
    static let usualEvening: Double = {
        let up = exp(-16 / riseHours), down = exp(-8 / fallHours)
        return (1 - up) / (1 - up * down)
    }()
    static let usualMorning = usualEvening * exp(-8 / fallHours)
    /// Awake for longer than this between two recorded sleeps means that a night is missing. ASSUMPTION.
    static let missingNightHours = 30.0
    /// Points for one unit of sleep pressure: a usual day of 16 hours costs about 32 of them. ASSUMPTION.
    static let pressurePoints = 60.0
    /// The share of the morning's points that Charge decides; the night alone decides the rest. ASSUMPTION.
    static let chargeShare = 0.5
    /// What load can take on a day, and how fast it gets there in units of training impulse: an hour at 70 percent of the
    /// heart rate reserve takes about 15, a half marathon about 30. Every further unit takes a little less, so a long day
    /// does not end at the floor by arithmetic alone. ASSUMPTION.
    static let loadMost = 50.0, loadScale = 290.0
    /// Below this share of the heart rate reserve a minute is no load, only time awake: the lower edge of light activity
    /// (ACSM: 30 to 39 percent).
    static let loadFrom = 0.30
    /// Points an hour takes for each step of the stress reading above calm (1 of 3). ASSUMPTION.
    static let pointsPerStressHour = 2.0
    /// A quiet phase: a calm hour by the stress reading, and inside it at least this many minutes in a row with a pulse in
    /// the lowest tenth of the reserve. ASSUMPTION.
    static let quietMinutes = 15, quietBelow = 0.10
    /// Points an hour of quiet gives back at first, and the most a day can give back that way. ASSUMPTION.
    static let quietPerHour = 5.0, quietMost = 8.0
    /// After training the pulse stays up for a while. That phase follows at least this many minutes of load, ends when the
    /// pulse is back at the calm one, and lasts no longer than this. ASSUMPTION.
    static let trainingMinutes = 10, afterMost = 120
    /// An hour with training in it is read again from the rest of its minutes, if there are this many. ASSUMPTION.
    static let restOfHour = 20
    /// A pulse above the maximum counts as measured when it was held for this many minutes and lies no further above it
    /// than a sensor's mistake would. ASSUMPTION, the second as in `MaxHeartRate`.
    static let peakMinutes = 3, plausibleAbove = MaxHeartRate.plausibleAboveFormulaBpm
    /// From two hours after waking at least this share of the time needs a pulse. ASSUMPTION.
    static let minMeasured = 0.5
    /// Awake longer than this counts only if the pulse shows it, and nobody is followed beyond the second. ASSUMPTION.
    static let longAwakeHours = 20.0, longestHours = 36.0

    // MARK: Input

    public struct Sleep: Equatable, Sendable {
        public var start: Int
        public var end: Int
        public var asleepMinutes: Double
        public init(start: Int, end: Int, asleepMinutes: Double) {
            self.start = start; self.end = end
            self.asleepMinutes = min(max(0, asleepMinutes), Double(max(0, end - start)) / 60)
        }
    }

    /// The mean pulse of a minute (or of a single reading, for a watch).
    public struct Pulse: Equatable, Sendable {
        public var ts: Int
        public var bpm: Double
        public init(ts: Int, bpm: Double) { self.ts = ts; self.bpm = bpm }
    }

    /// An hour of the app's stress reading, 0 to 3; nil where it says nothing.
    public struct StressHour: Equatable, Sendable {
        public var startTs: Int
        public var level: Double?
        public init(startTs: Int, level: Double?) { self.startTs = startTs; self.level = level }
    }

    public struct Inputs: Sendable {
        /// Waking from the night this day began with.
        public var wakeTs: Int
        /// This morning's Charge, 0 to 100.
        public var charge: Double?
        /// The sleeps of about the last week, naps and the last night among them, in any order.
        public var sleeps: [Sleep]
        public var pulse: [Pulse]
        /// Empty while there is no `calmPulse`.
        public var stress: [StressHour]
        /// The calm daytime pulse of the wearer's last weeks, which `stress` was read against; nil before it is known.
        public var calmPulse: Double?
        public var restingHR: Double
        /// The maximum heart rate of the profile, and the level the app measured in training, if any.
        public var maxHR: Double
        public var measuredMaxHR: Double?
        /// "male", "female" or anything else, as the profile has it.
        public var sex: String
        /// When the wearer usually goes to bed after this waking.
        public var bedtimeTs: Int
        public init(wakeTs: Int, charge: Double?, sleeps: [Sleep], pulse: [Pulse], stress: [StressHour], calmPulse: Double?,
                    restingHR: Double, maxHR: Double, measuredMaxHR: Double? = nil, sex: String, bedtimeTs: Int) {
            self.wakeTs = wakeTs; self.charge = charge; self.sleeps = sleeps; self.pulse = pulse; self.stress = stress
            self.calmPulse = calmPulse; self.measuredMaxHR = measuredMaxHR
            self.restingHR = restingHR; self.maxHR = maxHR; self.sex = sex; self.bedtimeTs = bedtimeTs
        }
    }

    // MARK: Output

    public enum Missing: String, Error, Codable, CaseIterable, Sendable {
        /// No recorded night to start from.
        case night
        /// The night has no Charge.
        case charge
        /// The strap was off for most of the time since waking.
        case readings
        /// Up for very long without readings that show it: a night was probably not recorded.
        case lastNight
    }

    public enum Cause: String, Codable, CaseIterable, Sendable { case awake, load, stress, quiet, nap }

    /// What one cause has changed since waking, below zero for what it took.
    public struct Portion: Codable, Equatable, Sendable {
        public var cause: Cause
        public var points: Double
        /// Whole points for a screen; all of them add up to `now - start` as shown.
        public var shown: Int
    }

    /// What a stretch of the day was, for the curve. `after`: training is over and the pulse is still coming down. It
    /// costs nothing beyond the time and is never read as stress.
    public enum Phase: String, Codable, CaseIterable, Sendable { case load, after, stress, quiet, nap }
    public struct Stretch: Codable, Equatable, Sendable {
        public var phase: Phase
        public var start: Int
        public var end: Int
    }

    public struct Point: Codable, Equatable, Sendable {
        public var ts: Int
        public var value: Double
    }

    public struct Reading: Codable, Equatable, Sendable {
        public var start: Double
        public var now: Double
        public var wakeTs: Int
        public var bedtimeTs: Int
        /// Every cause that changed something.
        public var portions: [Portion]
        /// From waking to now, a point every five minutes and one for now.
        public var curve: [Point]
        /// From now to bedtime, if nothing but time passes; empty when bedtime is over.
        public var forecast: [Point]
        public var atBedtime: Double?
        /// The share of the time since waking with a pulse, 0 to 1. What happened in the rest is unknown and costs only
        /// the time awake.
        public var measured: Double
        /// Sleep of the night it started with.
        public var asleepMinutes: Double
        public var charge: Double
        /// Stretches of five minutes and more, in order.
        public var stretches: [Stretch]
        /// False while the wearer's calm pulse is not known yet: stress is not in the value then.
        public var stressKnown: Bool
        /// The measured maximum heart rate the load was counted with, when it lies above the profile's; nil otherwise.
        public var measuredMaxHR: Double?
        public var change: Double { now - start }

        public func points(_ c: Cause) -> Double { portions.first { $0.cause == c }?.points ?? 0 }

        /// The reading as a battery, for both phones to draw alike.
        public var picture: Picture {
            func share(_ v: Double) -> Double { min(1, max(0, v / 100)) }
            let filled = share(now), morning = share(start)
            // What was taken fills the room between this morning and now. Quiet time and naps gave some back, so the
            // slices keep their proportions and together are exactly that room.
            let taken = portions.filter { $0.points < 0 }, all = taken.reduce(0) { $0 - $1.points }
            let room = max(0, morning - filled)
            return Picture(filled: filled, morning: morning, bedtime: atBedtime.map { min(filled, share($0)) },
                           used: room > 0 && all > 0 ? taken.map { Slice(cause: $0.cause, share: room * -$0.points / all) } : [])
        }
    }

    /// Shares of the whole battery, 0 to 1.
    public struct Picture: Codable, Equatable, Sendable {
        public var filled: Double
        public var morning: Double
        /// Where a calm rest of the day would end; nil when bedtime is over.
        public var bedtime: Double?
        /// From the filled part up to this morning's level, in the order of `Cause`.
        public var used: [Slice]
    }
    public struct Slice: Codable, Equatable, Sendable {
        public var cause: Cause
        public var share: Double
    }

    // MARK: Sleep pressure

    static func risen(_ s: Double, hours: Double) -> Double { 1 - (1 - s) * exp(-max(0, hours) / riseHours) }

    /// Over a sleep: the minutes awake in bed first, then the sleep.
    static func slept(_ s: Double, _ sleep: Sleep) -> Double {
        let span = Double(max(0, sleep.end - sleep.start)) / 3_600, asleep = min(span, sleep.asleepMinutes / 60)
        return risen(s, hours: span - asleep) * exp(-asleep / fallHours)
    }

    /// Sleep pressure at `wakeTs` after everything recorded before it.
    static func pressure(at wakeTs: Int, sleeps: [Sleep]) -> Double {
        var s = usualEvening, last: Int?
        for sleep in sleeps.sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) where sleep.start < wakeTs && sleep.end > sleep.start {
            let start = max(sleep.start, last ?? sleep.start), end = min(sleep.end, wakeTs)
            guard end > start else { continue }
            let awake = Double(start - (last ?? start)) / 3_600
            s = last == nil || awake > missingNightHours ? usualEvening : risen(s, hours: awake)
            s = slept(s, Sleep(start: start, end: end, asleepMinutes: sleep.asleepMinutes))
            last = end
        }
        guard let last else { return usualMorning }
        return risen(s, hours: Double(wakeTs - last) / 3_600)
    }

    // MARK: The day

    public static func read(_ i: Inputs, now: Int) -> Result<Reading, Missing> {
        guard let night = i.sleeps.filter({ $0.end <= i.wakeTs + 60 && $0.end > $0.start && $0.asleepMinutes > 0 }).max(by: { $0.end < $1.end }),
              i.wakeTs - night.end < 3_600, now >= i.wakeTs else { return .failure(.night) }
        guard let charge = i.charge, charge.isFinite else { return .failure(.charge) }
        let hours = Double(now - i.wakeTs) / 3_600
        guard hours <= longestHours else { return .failure(.lastNight) }
        let minutes = (now - i.wakeTs) / 60
        let ordered = i.pulse.filter { $0.bpm.isFinite && (25...250).contains($0.bpm) }.sorted { $0.ts < $1.ts }
        let maxHR = max(i.maxHR, i.measuredMaxHR ?? 0, held(ordered.filter { $0.ts >= i.wakeTs && $0.ts < now }, above: i.maxHR) ?? 0)
        let reserve = maxHR - i.restingHR
        guard i.restingHR > 0, reserve > 0, reserve.isFinite else { return .failure(.readings) }

        // One value a minute, each reading kept as long as its stream is dense (`StrainScorer.gapCapMinutes`).
        var x = [Double?](repeating: nil, count: minutes)
        let hold = max(1, Int(StrainScorer.gapCapMinutes(ordered.map { HRSample(ts: $0.ts, bpm: Int($0.bpm)) }).rounded()))
        for (n, p) in ordered.enumerated() where p.ts >= i.wakeTs - hold * 60 && p.ts < now {
            let first = Int((Double(p.ts - i.wakeTs) / 60).rounded(.down))
            let next = n + 1 < ordered.count ? Int((Double(ordered[n + 1].ts - i.wakeTs) / 60).rounded(.down)) : Int.max
            for m in max(0, first)..<max(max(0, first), min(minutes, min(next, first + hold))) {
                x[m] = min(1, max(0, (p.bpm - i.restingHR) / reserve))
            }
        }
        let naps = i.sleeps.filter { $0.end > i.wakeTs && $0.start >= i.wakeTs && $0.start < now && $0.end > $0.start }.sorted { $0.start < $1.start }
        var asleep = [Double?](repeating: nil, count: minutes)
        for nap in naps {
            let share = min(1, nap.asleepMinutes * 60 / Double(nap.end - nap.start))
            for m in max(0, (nap.start - i.wakeTs) / 60)..<max(max(0, (nap.start - i.wakeTs) / 60), min(minutes, (nap.end - i.wakeTs) / 60)) { asleep[m] = share }
        }

        // Enough to say anything?
        let known = { (r: Range<Int>) in r.isEmpty ? 1 : Double(r.filter { x[$0] != nil || asleep[$0] != nil }.count) / Double(r.count) }
        let measured = known(0..<minutes)
        if hours > longAwakeHours, known(16 * 60..<minutes) < 0.7 { return .failure(.lastNight) }
        if hours >= 2, measured < minMeasured { return .failure(.readings) }

        let isLoad = x.indices.map { m in asleep[m] == nil && (x[m] ?? 0) >= loadFrom }
        let back = i.calmPulse.map { ($0 + DaytimeStress.calmExcessBPM - i.restingHR) / reserve } ?? quietBelow
        let after = afterTraining(isLoad, pulse: x, back: back, asleep: asleep.map { $0 != nil })
        let stress = stressMinutes(i, minutes: minutes, trained: { isLoad[$0] || after[$0] }) { m in asleep[m] == nil ? x[m].map { i.restingHR + $0 * reserve } : nil }
        let quiet = quietRuns(x.indices.map { m in
            asleep[m] == nil && !after[m] && (x[m] ?? 1) <= quietBelow && (stress[m] ?? 0) < DaytimeStress.calmBandCeiling
        })

        var s = pressure(at: i.wakeTs, sleeps: i.sleeps)
        let start = min(100, max(0, (100 - pressurePoints * s) * (1 - chargeShare + chargeShare * min(100, max(0, charge)) / 100)))
        let c = StrainScorer.banisterCoefficients(sex: i.sex)
        var value = start, impulse = 0.0, sum: [Cause: Double] = [:], phases: [Phase?] = [], curve = [Point(ts: i.wakeTs, value: start)]
        for m in 0..<minutes {
            var parts: [(Cause, Double)] = []
            var phase: Phase? = after[m] ? .after : nil
            let before = s
            if let share = asleep[m] {
                s = risen(s, hours: (1 - share) / 60) * exp(-share / 60 / fallHours)
                phase = .nap
                parts.append((.nap, pressurePoints * (before - s)))
            } else {
                s = risen(s, hours: 1.0 / 60)
                parts.append((.awake, pressurePoints * (before - s)))
                if isLoad[m], let v = x[m] {
                    phase = .load
                    let more = impulse + v * c.scale * exp(c.b * v)
                    parts.append((.load, loadPoints(impulse) - loadPoints(more)))
                    impulse = more
                } else if quiet[m] {
                    phase = .quiet
                    parts.append((.quiet, quietPerHour / 60 * max(0, 1 - sum[.quiet, default: 0] / quietMost)))
                } else if !after[m], let l = stress[m], l > DaytimeStress.calmBandCeiling {
                    phase = .stress
                    parts.append((.stress, -pointsPerStressHour / 60 * (min(3, l) - DaytimeStress.calmBandCeiling)))
                }
            }
            // At the ends of the scale a part counts only as far as it still moves the value, so the parts always add up.
            let taken = parts.reduce(0) { $0 + min(0, $1.1) }, given = parts.reduce(0) { $0 + max(0, $1.1) }
            let raw = value + taken + given
            let cutTaken = raw < 0 && taken < 0 ? (value + given) / -taken : 1, cutGiven = raw > 100 && given > 0 ? (100 - value - taken) / given : 1
            for (cause, p) in parts {
                let q = p * (p < 0 ? cutTaken : cutGiven)
                sum[cause, default: 0] += q; value += q
            }
            value = min(100, max(0, value))
            phases.append(phase)
            if (m + 1) % 5 == 0 { curve.append(Point(ts: i.wakeTs + (m + 1) * 60, value: value)) }
        }
        if curve.last?.ts != now { curve.append(Point(ts: now, value: value)) }

        var forecast: [Point] = []
        if i.bedtimeTs > now {
            for ts in stride(from: now, to: i.bedtimeTs, by: 900) + [i.bedtimeTs] {
                forecast.append(Point(ts: ts, value: max(0, value - pressurePoints * (risen(s, hours: Double(ts - now) / 3_600) - s))))
            }
        }
        return .success(Reading(start: start, now: value, wakeTs: i.wakeTs, bedtimeTs: i.bedtimeTs,
                                portions: portions(sum, change: Int(value.rounded()) - Int(start.rounded())), curve: curve,
                                forecast: forecast, atBedtime: forecast.last?.value, measured: measured, asleepMinutes: night.asleepMinutes,
                                charge: charge, stretches: stretches(phases, from: i.wakeTs), stressKnown: i.calmPulse != nil,
                                measuredMaxHR: maxHR > i.maxHR + 0.5 ? maxHR : nil))
    }

    /// What a stretch of training would take on top of `reading`'s day: the later unit takes less, as in `read`. nil below the edge of load.
    public static func cost(minutes: Double, meanPulse: Double, restingHR: Double, maxHR: Double, sex: String, after reading: Reading) -> Double? {
        let maximum = max(maxHR, reading.measuredMaxHR ?? 0)
        guard minutes > 0, maximum > restingHR + 20 else { return nil }
        let v = min(1, (meanPulse - restingHR) / (maximum - restingHR))
        guard v >= loadFrom else { return nil }
        let c = StrainScorer.banisterCoefficients(sex: sex)
        let taken = min(loadMost * 0.99, max(0, -reading.points(.load)))
        let before = -loadScale * log(1 - taken / loadMost)
        return min(reading.now, loadPoints(before + minutes * v * c.scale * exp(c.b * v)) - taken)
    }

    /// What a training impulse has taken by now.
    static func loadPoints(_ impulse: Double) -> Double { loadMost * (1 - exp(-impulse / loadScale)) }

    /// The highest pulse held for `peakMinutes` minutes in a row above `max`; nil without one, or when it cannot be real.
    static func held(_ pulse: [Pulse], above max: Double) -> Double? {
        guard pulse.count >= peakMinutes else { return nil }
        let runs = (0...(pulse.count - peakMinutes)).compactMap { n -> Double? in
            let run = pulse[n..<(n + peakMinutes)]
            return run.last!.ts - run.first!.ts <= peakMinutes * 60 ? run.map(\.bpm).min() : nil
        }
        return runs.filter { $0 > max && $0 <= max + plausibleAbove }.max()
    }

    /// The minutes after training in which the pulse has not come down to `back` yet.
    static func afterTraining(_ load: [Bool], pulse: [Double?], back: Double, asleep: [Bool]) -> [Bool] {
        var out = [Bool](repeating: false, count: load.count), trained = 0, since = Int.max, open = false
        for m in load.indices {
            if load[m] {
                // A break of up to ten minutes belongs to the session.
                if since > 10 { trained = 0 }
                trained += 1; since = 0
                open = trained >= trainingMinutes
                continue
            }
            since = since == Int.max ? since : since + 1
            if since > afterMost || asleep[m] { open = false }
            guard open else { continue }
            if let p = pulse[m] {
                if p <= back { open = false } else { out[m] = true }
            }
        }
        return out
    }

    /// The stress reading of each minute. An hour with training in it was read with the training's pulse, or with what was
    /// left of it: it is read again, on the same curve, from its other minutes.
    private static func stressMinutes(_ i: Inputs, minutes: Int, trained: (Int) -> Bool, pulse: (Int) -> Double?) -> [Double?] {
        var out = [Double?](repeating: nil, count: minutes)
        guard let calm = i.calmPulse else { return out }
        for h in i.stress {
            guard var level = h.level else { continue }
            let first = max(0, (h.startTs - i.wakeTs) / 60), last = min(minutes, (h.startTs + 3_600 - i.wakeTs) / 60)
            guard first < last else { continue }
            if (first..<last).contains(where: trained) {
                let pulses = (first..<last).filter { !trained($0) }.compactMap(pulse)
                guard pulses.count >= restOfHour else { continue }
                level = DaytimeStress.level(excessBPM: pulses.reduce(0, +) / Double(pulses.count) - calm)
            }
            for m in first..<last { out[m] = level }
        }
        return out
    }

    /// Runs of one phase; under five minutes they are left out.
    static func stretches(_ phases: [Phase?], from wakeTs: Int) -> [Stretch] {
        var out: [Stretch] = [], from = 0
        for m in 0...phases.count where m == phases.count || phases[m] != phases[from] {
            if m > from, let p = phases[from], m - from >= 5 { out.append(.init(phase: p, start: wakeTs + from * 60, end: wakeTs + m * 60)) }
            if m < phases.count { from = m }
        }
        return out
    }

    /// Only runs of `quietMinutes` and more stay.
    static func quietRuns(_ calm: [Bool]) -> [Bool] {
        var out = calm, from = 0
        for m in 0...calm.count where m == calm.count || !calm[m] {
            if m - from < quietMinutes { for k in from..<m { out[k] = false } }
            from = m + 1
        }
        return out
    }

    /// Whole points that add up to `change`: rounded down, the rest to the largest remainders.
    static func portions(_ sum: [Cause: Double], change: Int) -> [Portion] {
        let used = Cause.allCases.filter { abs(sum[$0] ?? 0) > 1e-9 }
        var whole = used.map { Int((sum[$0] ?? 0).rounded(.down)) }
        let order = used.indices.sorted { a, b in
            let (ra, rb) = ((sum[used[a]] ?? 0) - Double(whole[a]), (sum[used[b]] ?? 0) - Double(whole[b]))
            return ra == rb ? a < b : ra > rb
        }
        var left = change - whole.reduce(0, +), n = 0
        while left != 0, !order.isEmpty {
            whole[order[n % order.count]] += left > 0 ? 1 : -1
            left += left > 0 ? -1 : 1
            n += 1
        }
        return zip(used, whole).map { Portion(cause: $0, points: sum[$0] ?? 0, shown: $1) }
    }
}
