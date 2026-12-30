import Foundation

// MARK: - The movement check
//
// Four simple self-tests every few weeks. A result is only ever set beside the wearer's own earlier one: there is no normal
// value here, no grade and no finding about the body. What it steers is which short programme the app suggests.
//
// The tests are common ones that need a wall, a ruler and the floor: the knee to the wall (distance of the big toe), the
// straight leg raise (how far up beside the other leg), the arms overhead at the wall (gap of the thumbs) and the deep squat.
//
// `MovementFocus` answers "which areas first?" and nothing else, so a daily routine by weak areas and by the day's training
// can later ask the same question.
//
// Analysis migration required: no. The wearer's own input.

public enum MovementTest: String, Codable, CaseIterable, Sendable {
    case kneeToWall, legRaise, armsOverhead, deepSquat

    public enum Measure: Equatable, Sendable {
        /// Centimetres on the ruler, more of them being better or worse.
        case centimetres(ClosedRange<Double>, moreIsBetter: Bool)
        /// One of three descriptions, 1 to 3, a higher one being further.
        case level
    }

    public var measure: Measure {
        switch self {
        case .kneeToWall: return .centimetres(0...25, moreIsBetter: true)
        case .armsOverhead: return .centimetres(0...40, moreIsBetter: false)
        case .legRaise, .deepSquat: return .level
        }
    }
    public var perSide: Bool { self == .kneeToWall || self == .legRaise }

    /// The areas a test looks at, the first being the one it says most about.
    public var areas: [MovementArea] {
        switch self {
        case .kneeToWall: return [.ankles]
        case .legRaise: return [.hamstrings]
        case .armsOverhead: return [.shoulders, .upperBack]
        case .deepSquat: return [.hips, .ankles]
        }
    }

    /// A difference below this is the ruler and the day, not the body. Two centimetres at the wall: a change under about
    /// 1.9 cm cannot be told from chance there. The same is taken for the arms (assumption).
    public var smallestChange: Double {
        switch measure {
        case .centimetres: return 2
        case .level: return 1
        }
    }
}

public struct MovementResult: Codable, Equatable, Sendable {
    public var test: MovementTest
    /// Left and right for a test per side, else only `left`. Centimetres or a level from 1 to 3.
    public var left: Double?
    public var right: Double?
    /// It hurt, so the wearer stopped. The values are not read then.
    public var hurt: Bool

    public init(test: MovementTest, left: Double? = nil, right: Double? = nil, hurt: Bool = false) {
        self.test = test; self.hurt = hurt
        self.left = hurt ? nil : left.flatMap { Self.valid($0, test) }
        self.right = hurt || !test.perSide ? nil : right.flatMap { Self.valid($0, test) }
    }

    static func valid(_ value: Double, _ test: MovementTest) -> Double? {
        guard value.isFinite else { return nil }
        switch test.measure {
        case .centimetres(let range, _): return range.contains(value) ? value : nil
        case .level: return (1...3).contains(value) ? value.rounded() : nil
        }
    }

    public var isComplete: Bool { hurt || (left != nil && (!test.perSide || right != nil)) }
}

public struct MovementCheck: Codable, Equatable, Sendable, Identifiable {
    /// The day it was done, which is its id: a second check of a day replaces the first.
    public var day: String
    public var results: [MovementResult]
    public var id: String { day }

    public init(day: String, results: [MovementResult]) {
        self.day = day
        var seen = Set<MovementTest>()
        self.results = results.filter { $0.isComplete && seen.insert($0.test).inserted }
    }

    public func result(_ test: MovementTest) -> MovementResult? { results.first { $0.test == test } }
}

public enum MovementCheckup {
    /// Four weeks: long enough for a change that is more than the day's form (NOOP choice).
    public static let everyDays = 28

    public enum Change: String, Codable, Sendable { case further, same, less }

    /// One side of a test beside the wearer's own earlier value.
    public struct Comparison: Equatable, Sendable {
        public var now: Double
        public var before: Double?
        public var beforeDay: String?
        public var change: Change?
    }

    /// The day the next check is due; nil before the first, which is offered but never due.
    public static func due(after checks: [MovementCheck]) -> String? {
        checks.map(\.day).max().map { StudioDay.add($0, everyDays) }
    }

    public static func isDue(_ checks: [MovementCheck], today: String) -> Bool {
        due(after: checks).map { $0 <= today } ?? false
    }

    static func change(_ test: MovementTest, now: Double, before: Double) -> Change {
        let more: Bool
        switch test.measure {
        case .centimetres(_, let moreIsBetter): more = moreIsBetter
        case .level: more = true
        }
        let gain = more ? now - before : before - now
        if abs(gain) < test.smallestChange - 0.0001 { return .same }
        return gain > 0 ? .further : .less
    }

    /// The latest value of each side of `test` in `check`, with the last earlier one that has that side.
    public static func compare(_ test: MovementTest, in check: MovementCheck, history: [MovementCheck]) -> (left: Comparison?, right: Comparison?) {
        guard let now = check.result(test), !now.hurt else { return (nil, nil) }
        let earlier = history.filter { $0.day < check.day }.sorted { $0.day > $1.day }
        func side(_ value: Double?, _ of: (MovementResult) -> Double?) -> Comparison? {
            guard let value else { return nil }
            for old in earlier {
                guard let r = old.result(test), let was = of(r) else { continue }
                return Comparison(now: value, before: was, beforeDay: old.day, change: change(test, now: value, before: was))
            }
            return Comparison(now: value, before: nil, beforeDay: nil, change: nil)
        }
        return (side(now.left) { $0.left }, side(now.right) { $0.right })
    }
}

/// Which areas to move first, from the wearer's own checks.
public enum MovementFocus {
    /// The areas of the last check in their order. First what got less than last time, then a clear difference between left
    /// and right, then the rest by how much way the test itself has left. The order picks a programme; it is no judgement and
    /// no page shows it as one. A test that hurt names no area: nothing is suggested for it.
    public static func areas(_ checks: [MovementCheck]) -> [MovementArea] {
        guard let last = checks.max(by: { $0.day < $1.day }) else { return [] }
        let hurt = Set(last.results.filter(\.hurt).flatMap(\.test.areas))
        let ranked = last.results.filter { !$0.hurt }.map { r -> (rank: Int, room: Double, order: Int, test: MovementTest) in
            let c = MovementCheckup.compare(r.test, in: last, history: checks)
            let less = c.left?.change == .less || c.right?.change == .less
            let apart = uneven(r)
            let rank = less ? 0 : (apart ? 1 : 2)
            return (rank, room(r), MovementTest.allCases.firstIndex(of: r.test) ?? 0, r.test)
        }
        let sorted = ranked.sorted { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            if a.room != b.room { return a.room > b.room }
            return a.order < b.order
        }
        var out: [MovementArea] = []
        for area in sorted.flatMap(\.test.areas) where !hurt.contains(area) && !out.contains(area) { out.append(area) }
        return out
    }

    /// A difference between the sides that is more than the ruler's.
    public static func uneven(_ r: MovementResult) -> Bool {
        guard let left = r.left, let right = r.right else { return false }
        return abs(left - right) >= r.test.smallestChange
    }

    /// How much way is left on the test's own scale, 0 to 1, the shorter side counting.
    private static func room(_ r: MovementResult) -> Double {
        let values = [r.left, r.right].compactMap { $0 }
        guard let low = values.min(), let high = values.max() else { return 0 }
        switch r.test.measure {
        case .level: return (3 - low) / 2
        case .centimetres(let range, let moreIsBetter):
            // Half the ruler is as far as the order looks.
            let half = range.upperBound / 2
            return moreIsBetter ? max(0, 1 - low / half) : min(1, high / half)
        }
    }

    /// The short programme the last check suggests, nil without one or when everything hurt.
    public static func suggestion(_ checks: [MovementCheck]) -> MovementProgramme? {
        MovementProgrammes.short(for: areas(checks))
    }
}

/// The weekdays a wearer keeps for programmes they picked, beside any plan they follow.
public struct MovementWeek: Codable, Equatable, Sendable {
    /// Programme id to its weekdays (1 Monday to 7 Sunday).
    public private(set) var days: [String: [Int]]
    /// The day each programme was last played to its end.
    public private(set) var done: [String: String]

    public init(days: [String: [Int]] = [:], done: [String: String] = [:]) { self.days = days; self.done = done }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent([String: [Int]].self, forKey: .days) ?? [:]
        done = try c.decodeIfPresent([String: String].self, forKey: .done) ?? [:]
    }

    public func weekdays(_ id: String) -> [TrainingWeekday] {
        (days[id] ?? []).compactMap(TrainingWeekday.init(rawValue:)).sorted { $0.rawValue < $1.rawValue }
    }

    /// Keeps `id` on `weekdays`; none lets it go.
    public mutating func set(_ id: String, _ weekdays: Set<TrainingWeekday>) {
        guard MovementProgrammes.programme(id) != nil else { return }
        days[id] = weekdays.isEmpty ? nil : weekdays.map(\.rawValue).sorted()
    }

    public mutating func finish(_ id: String, on day: String) {
        guard MovementProgrammes.programme(id) != nil else { return }
        done[id] = day
    }

    /// The kept programmes in the catalogue's order.
    public var kept: [MovementProgramme] { MovementProgrammes.all.filter { !weekdays($0.id).isEmpty } }

    /// What waits on `day`: kept for its weekday and not done yet.
    public func on(_ day: String) -> [MovementProgramme] {
        guard let weekday = StudioDay.weekday(day) else { return [] }
        return kept.filter { weekdays($0.id).contains(weekday) && done[$0.id] != day }
    }
}
