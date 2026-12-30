import Foundation

// MARK: - How much is a good amount
//
// `LaneEngine` compares a lane with the wearer's own usual. That says whether something changed, never whether it
// is enough: somebody who trains forty minutes every week reads "as usual" for ever. This file answers the other
// question on one scale per lane, with the same words for everybody:
//
//     Too little · Good · A lot          (open to the right: "too much" is no place on it)
//
//   • CARDIO counts active minutes of the last seven days, vigorous ones double (WHO 2020): good from 150, a lot
//     above 300.
//   • STRENGTH counts strength days: good from two. A lot needs more than sixty working sets as well, which is
//     NOOP's own choice (six large body regions of ten sets), not a limit anybody measured.
//
// The floor is the same for every adult and never sinks because somebody does less. A goal is a MARK on the scale
// (`LoadMark`), not another meaning of the words. An amount alone is never a warning.
//
// Pure: every input is passed in, every day is a `yyyy-MM-dd` key, and nothing here reads a clock.

/// One day of a lane as the scale counts it.
public struct LoadScaleDay: Equatable, Sendable {
    /// Cardio: moderate-equivalent active minutes. Strength: working sets done, 0 when a session has none recorded.
    public let amount: Int
    /// Strength: whether the day counts as a strength day (`AmountScale.isStrengthDay`). Unused for cardio.
    public let isStrengthDay: Bool

    public init(amount: Int, isStrengthDay: Bool = false) {
        self.amount = amount; self.isStrengthDay = isStrengthDay
    }
}

/// What the scale says about the last seven days.
public enum LoadAmountWord: String, Sendable, Codable, CaseIterable, Equatable {
    case tooLittle
    case good
    case aLot
    /// Under a good amount after good weeks: a rest, not a lack.
    case easyWeek
    /// The first week of a history: counted, not judged.
    case soFar
    /// Fewer than five of the seven days were measured and what was measured is under a good amount.
    case notMeasured
    /// A break or an illness the wearer reported: nothing is rated.
    case resting

    /// Whether the last seven days hold a good amount.
    public var isEnough: Bool { self == .good || self == .aLot }
}

/// One lane on the scale.
public struct LoadScaleReading: Equatable, Sendable {
    public let lane: TrainingLaneKind
    public let day: String
    public let word: LoadAmountWord
    /// Minutes or working sets of the last seven days.
    public let amount: Int
    /// Strength days of the last seven days; 0 for cardio.
    public let strengthDays: Int
    /// Days of the last seven that were measured.
    public let measuredDays: Int

    public init(lane: TrainingLaneKind, day: String, word: LoadAmountWord, amount: Int, strengthDays: Int,
                measuredDays: Int) {
        self.lane = lane; self.day = day; self.word = word; self.amount = amount
        self.strengthDays = strengthDays; self.measuredDays = measuredDays
    }

    /// What the lower edge is counted in: minutes for cardio, days for strength.
    public var counted: Int { lane == .cardio ? amount : strengthDays }
    /// How much is missing to a good amount, zero once reached.
    public var missingToGood: Int { max(0, AmountScale.good(lane) - counted) }
    /// Whether the figure is "at least this much" because days were not measured.
    public var isAtLeast: Bool { measuredDays < AmountScale.windowDays }
}

public enum AmountScale {
    public static let windowDays = 7
    /// Cardio is a lot above this many minutes.
    public static let aLotMinutes = WHOGuideline.upperMinutesPerWeek
    /// Strength is a lot above this many working sets (NOOP's own choice).
    public static let aLotSets = 60
    /// Working sets, or minutes where a session has no sets, from which a day is a strength day. One set of
    /// curls is not the muscle-strengthening day the guideline means (NOOP's own choice).
    public static let strengthDaySets = 4
    public static let strengthDayMinutes = 10
    /// Measured days "too little" needs. "Good" needs none: it was at least that much.
    public static let minimumMeasuredDays = 5
    /// Days of a history before "too little" is said.
    public static let firstDays = 7

    /// An easy week needs this many good days among the `easyLookbackDays` before it.
    public static let easyLookbackDays = 28
    public static let easyGoodDays = 21
    /// Days an easy week lasts, and again from the first training after a break.
    public static let easyDays = 7
    /// The longest break after which the first week back is still an easy week.
    public static let easyBreakDays = 28
    /// Cardio minutes from which a day ends a break; a few brisk minutes on the stairs do not.
    public static let trainedMinutes = 10
    /// From this age a stronger cut costs more muscle, so every one of the days before must have been good, which
    /// allows one easy week in four.
    public static let easyStrictAge = 65

    /// The youngest age the adult scale speaks for.
    public static let adultAge = 18

    /// The lower edge of a good amount.
    public static func good(_ lane: TrainingLaneKind) -> Int {
        lane == .cardio ? WHOGuideline.minutesPerWeek : WHOGuideline.strengthDaysPerWeek
    }

    public static func isStrengthDay(sets: Int, minutesWithoutSets: Int) -> Bool {
        sets >= strengthDaySets || minutesWithoutSets >= strengthDayMinutes
    }

    /// A lane's reading through `day`, or nil under 18, where the guideline is another one.
    ///
    /// `days` holds the days with something in them. `unmeasured` are the days the data cannot speak for (the
    /// band was off and nothing was entered); every other day without an entry was zero. `firstDay` is the first
    /// day of the wearer's history, `reportedPause` the days inside a break or illness the wearer reported.
    public static func reading(lane: TrainingLaneKind, days: [String: LoadScaleDay], unmeasured: Set<String> = [],
                               firstDay: String?, reportedPause: Set<String> = [], age: Int? = nil,
                               through day: String) -> LoadScaleReading? {
        if let age, age < adultAge { return nil }
        let window = Window(lane: lane, days: days, unmeasured: unmeasured, firstDay: firstDay)
        let now = window.sum(through: day)
        let word: LoadAmountWord
        if reportedPause.contains(day) {
            word = .resting
        } else if let enough = Self.enough(lane, now) {
            word = enough
        } else if window.age(of: day) <= firstDays {
            word = .soFar
        } else if isEasyWeek(window, through: day, age: age) {
            word = .easyWeek
        } else {
            word = now.measured < minimumMeasuredDays ? .notMeasured : .tooLittle
        }
        return LoadScaleReading(lane: lane, day: day, word: word, amount: now.amount, strengthDays: now.strengthDays,
                                measuredDays: now.measured)
    }

    /// Whether the seven days through `day` held at least a good amount.
    public static func isGood(lane: TrainingLaneKind, days: [String: LoadScaleDay], unmeasured: Set<String> = [],
                              through day: String) -> Bool {
        Window(lane: lane, days: days, unmeasured: unmeasured, firstDay: nil).isGood(day)
    }

    /// `good` or `aLot` when the sum reaches them, else nil.
    static func enough(_ lane: TrainingLaneKind, _ sum: Sum) -> LoadAmountWord? {
        switch lane {
        case .cardio:
            guard sum.amount >= good(.cardio) else { return nil }
            return sum.amount > aLotMinutes ? .aLot : .good
        case .strength:
            guard sum.strengthDays >= good(.strength) else { return nil }
            return sum.amount > aLotSets ? .aLot : .good
        }
    }

    struct Sum: Equatable {
        var amount = 0
        var strengthDays = 0
        var measured = 0
    }

    struct Window {
        let lane: TrainingLaneKind
        let days: [String: LoadScaleDay]
        let unmeasured: Set<String>
        let firstDay: String?

        /// Which day of the history `day` is, 1 on the first. A lane without any history is not new: nothing
        /// was ever done, and that may be said.
        func age(of day: String) -> Int {
            guard let firstDay else { return .max }
            return max(0, StrengthSession.daysBetween(firstDay, and: day)) + 1
        }

        func sum(through day: String) -> Sum {
            var out = Sum()
            for back in 0..<AmountScale.windowDays {
                let key = WeeklyDigestEngine.addDays(day, -back)
                if let entry = days[key] {
                    out.amount += max(0, entry.amount)
                    if entry.isStrengthDay { out.strengthDays += 1 }
                }
                if !unmeasured.contains(key) { out.measured += 1 }
            }
            return out
        }

        func isGood(_ day: String) -> Bool { AmountScale.enough(lane, sum(through: day)) != nil }

        func trained(_ day: String) -> Bool {
            guard let entry = days[day] else { return false }
            return lane == .strength ? entry.isStrengthDay : entry.amount >= AmountScale.trainedMinutes
        }
    }

    /// Whether `day`, which is under a good amount, belongs to an easy week: at least `easyGoodDays` of the days
    /// before the quiet stretch were good, and the stretch is no older than `easyDays`, or training came back
    /// within that time after a break of at most `easyBreakDays`.
    private static func isEasyWeek(_ window: Window, through day: String, age: Int?) -> Bool {
        var quiet = 1
        var before = WeeklyDigestEngine.addDays(day, -1)
        let limit = easyBreakDays + 2 * easyDays
        while quiet <= limit, !window.isGood(before) {
            quiet += 1
            before = WeeklyDigestEngine.addDays(before, -1)
        }
        guard quiet <= limit else { return false }
        let needed = (age ?? 0) >= easyStrictAge ? easyLookbackDays : easyGoodDays
        let good = (0..<easyLookbackDays).filter { window.isGood(WeeklyDigestEngine.addDays(before, -$0)) }.count
        guard good >= needed else { return false }
        if quiet <= easyDays { return true }

        // Longer than an easy week: only the first days back after a break still count as one.
        for back in 0..<easyDays {
            let start = WeeklyDigestEngine.addDays(day, -back)
            guard window.trained(start) else { continue }
            var gap = 0
            var cursor = WeeklyDigestEngine.addDays(start, -1)
            while gap <= easyBreakDays, !window.trained(cursor) {
                gap += 1
                cursor = WeeklyDigestEngine.addDays(cursor, -1)
            }
            if gap >= easyDays, gap <= easyBreakDays { return true }
        }
        return false
    }
}

// MARK: - The line

/// One point of a lane's line: the seven days through `day`.
public struct LoadScalePoint: Equatable, Sendable {
    public let day: String
    /// Minutes for cardio, working sets for strength. Nil where too few days were measured or before the history.
    public let amount: Int?
    public let isStrengthDay: Bool

    public init(day: String, amount: Int?, isStrengthDay: Bool) {
        self.day = day; self.amount = amount; self.isStrengthDay = isStrengthDay
    }
}

extension AmountScale {
    public static let courseDays = 56
    static let usualDays = 28

    /// Where a lane's line reads "Good" and "A lot", in the line's own unit. Strength has no lower edge: its guideline
    /// counts days, which the page draws as dots, and an edge in sets would contradict the word.
    public static func edges(_ lane: TrainingLaneKind) -> (good: Int?, aLot: Int) {
        lane == .cardio ? (good(.cardio), aLotMinutes) : (nil, aLotSets)
    }

    /// The last `count` days as the page draws them, oldest first.
    public static func course(lane: TrainingLaneKind, days: [String: LoadScaleDay], unmeasured: Set<String> = [],
                              firstDay: String?, through day: String, count: Int = courseDays) -> [LoadScalePoint] {
        let window = Window(lane: lane, days: days, unmeasured: unmeasured, firstDay: firstDay)
        return (0..<count).reversed().map { back in
            let key = WeeklyDigestEngine.addDays(day, -back)
            let sum = window.sum(through: key)
            let known = firstDay.map { key >= $0 } ?? false
            // A good amount counts even with gaps: it was at least this much.
            let drawn = known && (sum.measured >= minimumMeasuredDays || enough(lane, sum) != nil)
            return LoadScalePoint(day: key, amount: drawn ? sum.amount : nil,
                                  isStrengthDay: days[key]?.isStrengthDay ?? false)
        }
    }

    /// What the wearer usually does in a week: the four weeks behind the last seven days. Nil until they are known.
    public static func usual(lane: TrainingLaneKind, days: [String: LoadScaleDay], unmeasured: Set<String> = [],
                             firstDay: String?, through day: String) -> Int? {
        let last = WeeklyDigestEngine.addDays(day, -windowDays)
        guard let firstDay, firstDay <= WeeklyDigestEngine.addDays(last, -(usualDays - 1)) else { return nil }
        let keys = (0..<usualDays).map { WeeklyDigestEngine.addDays(last, -$0) }.filter { !unmeasured.contains($0) }
        guard keys.count >= HardPhase.usualKnownDays else { return nil }
        let sum = keys.reduce(0) { $0 + max(0, days[$1]?.amount ?? 0) }
        return Int((Double(sum) / Double(keys.count) * Double(windowDays)).rounded())
    }
}

// MARK: - The mark ahead

/// The one mark a lane shows ahead of the wearer.
public struct LoadMark: Equatable, Sendable {
    public enum Kind: String, Sendable, Codable, Equatable {
        /// The lower edge of a good amount.
        case good
        /// What the goal asks for beyond it.
        case goal
        /// The wearer's own weekly goal, above the good amount.
        case ownGoal
        /// The next step on the way to a good amount.
        case step
    }
    public let kind: Kind
    /// Minutes for cardio, strength days for strength.
    public let value: Int

    public init(kind: Kind, value: Int) { self.kind = kind; self.value = value }
}

/// The next step towards the mark, remembered between weeks. It rises after two reached weeks, stays where it is
/// after a missed one, and gets smaller after three missed in a row. The words of the scale do not move with it.
public struct LoadStep: Codable, Equatable, Sendable {
    /// Minutes or strength days a week.
    public var value: Int
    public var reached: Int
    public var missed: Int

    public init(value: Int, reached: Int = 0, missed: Int = 0) {
        self.value = value; self.reached = reached; self.missed = missed
    }

    /// NOOP's own choices.
    public static let minimumMinutes = 30
    public static let share = 0.15
    public static let raiseAfter = 2
    public static let shrinkAfter = 3
    static let rounding = 5

    /// The step from an amount the wearer is used to: thirty minutes or fifteen percent more, whichever is more,
    /// or one strength day more, and never past the mark.
    public static func value(from usual: Int, lane: TrainingLaneKind, mark: Int) -> Int {
        guard lane == .cardio else { return min(mark, max(0, usual) + 1) }
        let more = Double(max(0, usual)) + max(Double(minimumMinutes), Double(max(0, usual)) * share)
        return min(mark, Int((more / Double(rounding)).rounded()) * rounding)
    }

    /// The step after one more complete week.
    public func after(week amount: Int, lane: TrainingLaneKind, mark: Int) -> LoadStep {
        if amount >= value {
            guard reached + 1 >= Self.raiseAfter else { return LoadStep(value: value, reached: reached + 1) }
            return LoadStep(value: Self.value(from: value, lane: lane, mark: mark))
        }
        guard missed + 1 >= Self.shrinkAfter else { return LoadStep(value: value, missed: missed + 1) }
        // Never larger than before, and never a step of nothing.
        let smaller = min(value, Self.value(from: amount, lane: lane, mark: mark))
        return LoadStep(value: max(lane == .cardio ? Self.rounding : 1, smaller))
    }
}

extension AmountScale {
    /// The mark beyond which a lane needs nothing more: the good amount, the goal's figure or the wearer's own
    /// weekly goal, whichever asks for most. An own goal only ever raises it.
    public static func target(lane: TrainingLaneKind, goal: Int?, ownGoal: Int?) -> LoadMark {
        var mark = LoadMark(kind: .good, value: good(lane))
        if let goal, goal > mark.value { mark = LoadMark(kind: .goal, value: goal) }
        if let ownGoal, ownGoal > mark.value { mark = LoadMark(kind: .ownGoal, value: ownGoal) }
        return mark
    }

    /// The one mark to show. Under a good amount that is the next step, or the wearer's own smaller goal in its
    /// place; from there on it is the target.
    public static func mark(for reading: LoadScaleReading, target: LoadMark, step: LoadStep?,
                            ownGoal: Int?) -> LoadMark {
        guard !reading.word.isEnough else { return target }
        let edge = good(reading.lane)
        if let ownGoal, ownGoal > 0, ownGoal < edge { return LoadMark(kind: .step, value: ownGoal) }
        if let step, step.value < edge { return LoadMark(kind: .step, value: step.value) }
        return LoadMark(kind: .good, value: edge)
    }
}
