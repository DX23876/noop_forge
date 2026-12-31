import Foundation

// MARK: - When the app may say "too much"
//
// Never because of an amount. `AmountScale` says how much somebody does; this file says whether they cope with it,
// from their performance, their nights and how they feel, and it needs one of those before it says anything.
//
//   0  nothing to say
//   1  a big step up: a hard phase without any sign
//   2  more than works right now: a hard phase with performance down, or with poor nights AND feeling worn out
//   3  not coming back: performance down for three weeks although the training was eased
//   4  please have it checked: down for more than eight weeks although it was eased for longer
//
// The figures in here (5 %, three and eight weeks, seven and fourteen easier days) are conventions of this app. The
// consensus on overtraining (Meeusen et al. 2013) gives no cut-offs, says the stages can only be told apart in
// hindsight, and calls the syndrome a diagnosis by exclusion. So no text may say that somebody is overtrained,
// name one cause, or draw the stages as a ladder. Performance is the only sign research agrees on for strength
// (Grandou et al. 2020); how a person feels tells more than resting pulse or its variability (Saw et al. 2016),
// which never raise anything on their own here.
//
// Everything is replayed from the history it is given, so nothing has to be remembered between days and a restored
// backup says the same thing as before.

/// How the wearer said the week felt.
public enum WeekFeeling: String, Sendable, Codable, CaseIterable, Equatable { case fresh, normal, wornOut }

/// One comparable performance: a lift's estimated maximum, or the beats a kilometre cost.
public struct PerformanceMark: Equatable, Sendable {
    public let day: String
    public let value: Double
    public init(day: String, value: Double) { self.day = day; self.value = value }
}

/// Whether one lift or sport is below the level the wearer had, and since when.
public struct PerformanceLevel: Equatable, Sendable {
    public enum State: String, Sendable, Codable, Equatable { case unknown, held, down }
    public let state: State
    /// The first of the sessions that were below the level, while `down`.
    public let since: String?
    /// How far below the level, in percent, while `down`.
    public let dropPercent: Double?

    public init(state: State, since: String?, dropPercent: Double?) {
        self.state = state; self.since = since; self.dropPercent = dropPercent
    }

    public static let unknown = PerformanceLevel(state: .unknown, since: nil, dropPercent: nil)

    /// Sessions whose median speaks for "now".
    public static let recentSessions = 3
    /// Sessions before them whose median is the level, at least and at most.
    public static let levelMinimum = 3
    public static let levelMaximum = 8
    /// The smallest fall that counts. A repeated maximum test moves by about 4 % on its own (Grgic et al. 2020).
    public static let dropShare = 0.05
    /// A lift that scatters more has to fall further: this many standard errors of the difference between the two
    /// medians, from the lift's own scatter. With 5 % alone, five steady lifts scattering by 4 % read as fallen in a
    /// third of all weeks (simulated in `LoadStrainTests`).
    public static let scatterFactor = 2.5
    /// Back once this many sessions in a row are within `backShare` of the level.
    public static let backSessions = 2
    public static let backShare = 0.02
    /// Longer without a comparable session and the app no longer knows; the level starts again after it.
    public static let silenceDays = 28

    /// The level through `day`. While down, the level it fell from stays frozen: with a moving one, somebody who
    /// has been down for two months would be compared with being down.
    public static func read(_ marks: [PerformanceMark], higherIsBetter: Bool = true, through day: String) -> PerformanceLevel {
        let known = marks.filter { $0.day <= day && $0.value > 0 }.sorted { $0.day < $1.day }
        guard let last = known.last, StrengthSession.daysBetween(last.day, and: day) <= silenceDays else { return .unknown }
        // Better is always higher from here on.
        func score(_ m: PerformanceMark) -> Double { higherIsBetter ? m.value : 1 / m.value }

        var run: [PerformanceMark] = []
        var frozen: (level: Double, since: String)?
        for mark in known {
            if let previous = run.last, StrengthSession.daysBetween(previous.day, and: mark.day) > silenceDays {
                run = []; frozen = nil
            }
            run.append(mark)
            if let down = frozen {
                let back = run.suffix(backSessions)
                if back.count == backSessions, back.allSatisfy({ score($0) >= down.level * (1 - backShare) }) {
                    // The low sessions are not the level to compare with next.
                    run = run.filter { $0.day < down.since } + Array(back)
                    frozen = nil
                }
                continue
            }
            guard run.count >= recentSessions + levelMinimum else { continue }
            let recent = Array(run.suffix(recentSessions))
            let level = median(run.dropLast(recentSessions).suffix(levelMaximum).map(score))
            let needed = max(dropShare, scatterFactor * uncertainty(run.dropLast(recentSessions).suffix(levelMaximum).map(score)))
            if median(recent.map(score)) <= level * (1 - needed) { 
                // Since the first session that was itself below, not since the first of the three.
                frozen = (level, (recent.first { score($0) <= level * (1 - needed) } ?? recent[0]).day)
            }
        }
        if let frozen {
            let now = median(run.suffix(recentSessions).map(score))
            return PerformanceLevel(state: .down, since: frozen.since, dropPercent: (1 - now / frozen.level) * 100)
        }
        return run.count >= recentSessions + levelMinimum ? PerformanceLevel(state: .held, since: nil, dropPercent: nil) : .unknown
    }

    /// Lifts that must be down before strength is.
    public static let minimumLifts = 2

    /// The standard error, as a share of the level, of a median of `recentSessions` against the median of `values`.
    /// The scatter comes from the steps between neighbouring sessions, so steady progress does not count as scatter.
    static func uncertainty(_ values: [Double]) -> Double {
        let level = median(values)
        guard values.count >= levelMinimum, level > 0 else { return 0 }
        let steps = zip(values.dropFirst(), values).map { abs($0 - $1) }
        // The median step of a normal scatter is 0.954 of its standard deviation; a median's error is 1.253 of a mean's.
        let deviation = median(steps) / 0.954
        let shares: Double = 1 / Double(recentSessions) + 1 / Double(values.count)
        return deviation / level * 1.253 * shares.squareRoot()
    }

    /// Strength from every lift: down when at least two lifts and half of the known ones are, since the day that
    /// many were. Unknown with fewer than two known lifts.
    public static func strength(_ lifts: [[PerformanceMark]], through day: String) -> PerformanceLevel {
        let known = lifts.map { read($0, through: day) }.filter { $0.state != .unknown }
        guard known.count >= minimumLifts else { return .unknown }
        let quorum = max(minimumLifts, Int((Double(known.count) / 2).rounded(.up)))
        let down = known.filter { $0.state == .down }.sorted { ($0.since ?? "") < ($1.since ?? "") }
        guard down.count >= quorum else { return PerformanceLevel(state: .held, since: nil, dropPercent: nil) }
        return PerformanceLevel(state: .down, since: down[quorum - 1].since, dropPercent: median(down.compactMap(\.dropPercent)))
    }

    static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}

/// A stretch of much more training than the wearer was used to when it began.
public struct HardPhase: Equatable, Sendable {
    public let start: String
    /// The last day of it so far.
    public let end: String
    /// A usual week before it, in the lane's own load. It does not move while the phase lasts.
    public let usualWeek: Double

    /// How far above the usual week a phase starts and stays.
    public static let share = 1.30
    /// After this many days the new amount is what the wearer is used to.
    public static let maximumDays = 28
    /// Days behind the last seven that make the usual week, and how many of them must be known.
    public static let usualDays = 28
    public static let usualKnownDays = 21
    /// A load held in this many of the weeks before is one the wearer is used to (NOOP's own choice).
    public static let heldWeeks = 3
    public static let heldLookbackWeeks = 6
}

/// One lane's daily load as the phase is read from.
public struct StrainLane: Sendable {
    public let load: [String: Double]
    /// Days without a usable figure and days inside a break: neither rest nor training.
    public let unknown: Set<String>
    public let firstDay: String?
    /// Whether the last seven days held a good amount (`AmountScale`), by day.
    public let isEnough: @Sendable (String) -> Bool
    /// The ratio from which `LaneEngine` calls a day "well above usual", by day.
    public let wellAbove: @Sendable (String) -> Double
    public let performance: PerformanceLevel
    /// The last day the phase is read through, when today holds nothing yet: a morning would otherwise lose the day a week
    /// ago to an empty one, and a phase would close overnight and open again in the evening.
    public let readThrough: String?

    public init(load: [String: Double], unknown: Set<String> = [], firstDay: String?,
                isEnough: @escaping @Sendable (String) -> Bool,
                wellAbove: @escaping @Sendable (String) -> Double = { _ in LaneEngine.wellAboveCeiling },
                performance: PerformanceLevel, readThrough: String? = nil) {
        self.readThrough = readThrough
        self.load = load; self.unknown = unknown; self.firstDay = firstDay
        self.isEnough = isEnough; self.wellAbove = wellAbove; self.performance = performance
    }

    /// Whether `day` lies in a hard phase, the only time the app asks how the week felt.
    public func isInHardPhase(on day: String) -> Bool {
        let last = phaseDay(day)
        return phases(through: last, lookback: LoadStrain.lookbackDays).last?.end == last
    }

    func phaseDay(_ day: String) -> String { min(day, readThrough ?? day) }

    /// The load of the seven days through `day`.
    func week(through day: String) -> Double {
        (0..<AmountScale.windowDays).reduce(0) { $0 + (load[WeeklyDigestEngine.addDays(day, -$1)] ?? 0) }
    }

    /// A usual week as of `day`: the four weeks behind the last seven days. Nil while there is too little of it.
    func usualWeek(asOf day: String) -> Double? {
        let last = WeeklyDigestEngine.addDays(day, -AmountScale.windowDays)
        guard let firstDay, StrengthSession.daysBetween(firstDay, and: last) + 1 >= HardPhase.usualDays else { return nil }
        var sum = 0.0, known = 0
        for back in 0..<HardPhase.usualDays {
            let key = WeeklyDigestEngine.addDays(last, -back)
            guard !unknown.contains(key) else { continue }
            sum += load[key] ?? 0
            known += 1
        }
        guard known >= HardPhase.usualKnownDays else { return nil }
        return sum / Double(known) * Double(AmountScale.windowDays)
    }

    /// The most the wearer carried in at least `heldWeeks` of the `heldLookbackWeeks` behind the last seven days. One
    /// or two light weeks lower the average, not what the body is used to: going back to it is no step up. After a
    /// longer break too few of those weeks are left, and the return counts as a step again.
    func heldWeek(asOf day: String) -> Double? {
        let last = WeeklyDigestEngine.addDays(day, -AmountScale.windowDays)
        guard let firstDay else { return nil }
        let weeks = (0..<HardPhase.heldLookbackWeeks).compactMap { back -> Double? in
            let end = WeeklyDigestEngine.addDays(last, -back * AmountScale.windowDays)
            let keys = (0..<AmountScale.windowDays).map { WeeklyDigestEngine.addDays(end, -$0) }
            let known = keys.filter { $0 >= firstDay && !unknown.contains($0) }
            guard known.count >= AmountScale.minimumMeasuredDays else { return nil }
            return known.reduce(0) { $0 + (load[$1] ?? 0) }
        }.sorted(by: >)
        return weeks.count >= HardPhase.heldWeeks ? weeks[HardPhase.heldWeeks - 1] : nil
    }

    /// The hard phases of the last `lookback` days, oldest first.
    func phases(through day: String, lookback: Int) -> [HardPhase] {
        var out: [HardPhase] = []
        var open: HardPhase?
        // A phase that ran its time is not opened again by the same weeks.
        var closedUntil = ""
        for back in stride(from: lookback, through: 0, by: -1) {
            let today = WeeklyDigestEngine.addDays(day, -back)
            let week = self.week(through: today)
            if let phase = open {
                let old = StrengthSession.daysBetween(phase.start, and: today) >= HardPhase.maximumDays
                if old || week < phase.usualWeek * HardPhase.share {
                    out.append(phase); open = nil
                    if old { closedUntil = WeeklyDigestEngine.addDays(today, AmountScale.windowDays) }
                } else {
                    open = HardPhase(start: phase.start, end: today, usualWeek: phase.usualWeek)
                    continue
                }
            }
            guard today > closedUntil, isEnough(today), let average = usualWeek(asOf: today), week > 0 else { continue }
            let usual = max(average, heldWeek(asOf: today) ?? 0)
            guard week >= usual * max(HardPhase.share, wellAbove(today)) else { continue }
            open = HardPhase(start: today, end: today, usualWeek: usual)
        }
        if let open { out.append(open) }
        return out
    }
}

/// What to say beside the scale.
public struct StrainReading: Equatable, Sendable {
    public enum Message: String, Sendable, Codable, CaseIterable, Equatable {
        case none
        /// Stage 1: a big step up, no sign against it.
        case bigStep
        /// One sign alone, which proves nothing.
        case watch
        /// Stage 2 in or right after a hard phase.
        case tooMuchNow
        /// The same for three weeks without easing off.
        case tooMuchStill
        /// Poor nights and feeling worn out in a hard phase while performance holds or is unknown: too little
        /// recovery, which is not the same as too much training.
        case littleRecovery
        /// Performance down with a second sign, but no hard phase to explain it: the training is not blamed.
        case notAtBest
        /// Stage 3.
        case notComingBack
        /// Stage 4.
        case getChecked
        /// It was down a week ago and is back.
        case back
    }
    public let message: Message
    public let lanes: [TrainingLaneKind]
    /// Days since performance fell, while it is down.
    public let downDays: Int?
    /// Offer a doctor beside the message.
    public let suggestDoctor: Bool

    public static let none = StrainReading(message: .none, lanes: [], downDays: nil, suggestDoctor: false)

    public init(message: Message, lanes: [TrainingLaneKind], downDays: Int?, suggestDoctor: Bool) {
        self.message = message; self.lanes = lanes; self.downDays = downDays; self.suggestDoctor = suggestDoctor
    }

    /// 0 to 4. Only from 2 on may any other part of the app hold somebody back.
    public var stage: Int {
        switch message {
        case .none, .watch, .back: return 0
        case .bigStep: return 1
        case .tooMuchNow, .tooMuchStill, .littleRecovery, .notAtBest: return 2
        case .notComingBack: return 3
        case .getChecked: return 4
        }
    }
    public var holdsBack: Bool { stage >= 2 }
}

public enum LoadStrain {
    public static let lookbackDays = 120
    /// Days after a hard phase in which a fall still belongs to it.
    public static let afterPhaseDays = 14
    /// A week counts as eased at or below this share of the usual one before.
    public static let easedShare = 0.80
    public static let stage3Days = 21
    public static let stage3EasedDays = 7
    public static let stage4Days = 56
    public static let stage4EasedDays = 14

    /// The reading for `day`. `unwell` is an illness or a break the wearer reported, which rests everything;
    /// `inDeficit` asks for a second sign, because eating less lowers performance on its own.
    public static func read(strength: StrainLane, cardio: StrainLane, nights: RecoveryState, feeling: WeekFeeling?,
                            inDeficit: Bool = false, unwell: Bool = false, wasDownAWeekAgo: Bool = false,
                            through day: String) -> StrainReading {
        guard !unwell else { return .none }
        let poorNights = nights == .strained, worn = feeling == .wornOut
        let second = poorNights || worn
        let read = [(TrainingLaneKind.strength, strength), (.cardio, cardio)].map { kind, lane in
            Lane(kind: kind, lane: lane, day: day)
        }
        let down = read.filter { $0.since != nil && (!inDeficit || second) }
        func result(_ message: StrainReading.Message, _ lanes: [Lane], doctor: Bool = false) -> StrainReading {
            StrainReading(message: message, lanes: lanes.map(\.kind), downDays: lanes.compactMap(\.downDays).max(),
                          suggestDoctor: doctor)
        }

        let checked = down.filter { $0.downDays! > stage4Days && $0.easedDays >= stage4EasedDays }
        if !checked.isEmpty { return result(.getChecked, checked, doctor: true) }
        let stuck = down.filter { $0.downDays! >= stage3Days && $0.easedDays >= stage3EasedDays }
        if !stuck.isEmpty { return result(.notComingBack, stuck, doctor: worn) }
        let blamed = down.filter(\.fellInPhase)
        if !blamed.isEmpty {
            return result(blamed.contains { $0.downDays! >= stage3Days } ? .tooMuchStill : .tooMuchNow, blamed)
        }
        let hard = read.filter(\.inPhase)
        if !hard.isEmpty, poorNights, worn { return result(.littleRecovery, hard) }
        if !down.isEmpty, second { return result(.notAtBest, down) }
        if read.contains(where: { $0.since != nil }) || (!hard.isEmpty && second) {
            return result(.watch, read.filter { $0.since != nil || $0.inPhase })
        }
        if !hard.isEmpty { return result(.bigStep, hard) }
        return wasDownAWeekAgo ? result(.back, []) : .none
    }

    private struct Lane {
        let kind: TrainingLaneKind
        let since: String?
        let downDays: Int?
        let inPhase: Bool
        /// The fall began in a hard phase or shortly after one.
        let fellInPhase: Bool
        /// Days since the fall whose week was eased against the usual one before it.
        let easedDays: Int

        init(kind: TrainingLaneKind, lane: StrainLane, day: String) {
            self.kind = kind
            let last = lane.phaseDay(day)
            let phases = lane.phases(through: last, lookback: LoadStrain.lookbackDays)
            inPhase = phases.last?.end == last
            guard lane.performance.state == .down, let since = lane.performance.since else {
                self.since = nil; downDays = nil; fellInPhase = false; easedDays = 0
                return
            }
            self.since = since
            let days = StrengthSession.daysBetween(since, and: day)
            downDays = days
            let phase = phases.last { $0.start <= day && since <= WeeklyDigestEngine.addDays($0.end, LoadStrain.afterPhaseDays)
                && since >= WeeklyDigestEngine.addDays($0.start, -AmountScale.windowDays) }
            fellInPhase = phase != nil
            guard let usual = phase?.usualWeek ?? lane.usualWeek(asOf: since), usual > 0 else { easedDays = 0; return }
            easedDays = (0...max(0, days)).filter {
                lane.week(through: WeeklyDigestEngine.addDays(since, $0)) <= usual * LoadStrain.easedShare
            }.count
        }
    }
}
