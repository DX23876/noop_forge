import Foundation

// MARK: - The quick counter: "20 push-ups" in between
//
// A tap is not a workout: it makes no session, no training day and no strength day of a goal. What it adds is the day's
// count and, where it was a real set, sets for the muscles. A logged workout always wins: taps of the same exercise during
// it or a few minutes around it are the same repetitions and count once.
//
// What counts as a set (assumptions): taps within three minutes belong together; at least five repetitions and at least
// six tenths of the wearer's usual best, because twenty easy squats of somebody who does sixty ask little of the muscle;
// at most six sets of one exercise a day.
//
// Analysis migration required: no. The taps are the wearer's input and no stored score reads them.

public enum RepMove: String, Codable, CaseIterable, Sendable, Identifiable {
    case pushUps, squats, pullUps, dips, sitUps, lunges, calfRaises

    public var id: String { rawValue }

    /// The catalogue exercise whose muscles a tap counts for.
    public var exerciseId: String {
        switch self {
        case .pushUps: return "noop:push-up"
        case .squats: return "exdb:1685"
        case .pullUps: return "noop:pull-up"
        case .dips: return "exdb:0251"
        case .sitUps: return "exdb:0735"
        case .lunges: return "exdb:1460"
        case .calfRaises: return "exdb:1373"
        }
    }

    /// Entries of the catalogue whose logged sets are the same movement.
    var also: [String] {
        switch self {
        case .pushUps: return ["exdb:0662", "exdb:0259", "exdb:1311", "exdb:0283", "exdb:0279"]
        case .squats: return ["exdb:3119", "exdb:1686"]
        case .pullUps: return ["exdb:0652", "exdb:1326", "exdb:0651", "exdb:0674", "exdb:1429"]
        case .dips: return ["exdb:0814", "exdb:1430", "exdb:2462"]
        case .sitUps: return ["exdb:0001", "exdb:3679", "exdb:3202"]
        case .lunges: return ["exdb:3470"]
        case .calfRaises: return ["exdb:1490"]
        }
    }

    public func holds(_ exerciseId: String) -> Bool { exerciseId == self.exerciseId || also.contains(exerciseId) }

    /// What one tap adds before the wearer chose something else.
    public var firstAmount: Int { self == .pullUps || self == .dips ? 5 : (self == .pushUps ? 10 : 20) }
}

/// What the wearer set: which movement stands first, how much a tap adds and the daily targets.
public struct RepCounterSettings: Codable, Equatable, Sendable {
    public var move: RepMove
    /// By `RepMove.rawValue`, so an unknown movement of a newer version is kept.
    public var amounts: [String: Int]
    /// Repetitions a day; no entry: no target.
    public var targets: [String: Int]

    public init(move: RepMove = .pushUps, amounts: [String: Int] = [:], targets: [String: Int] = [:]) {
        self.move = move; self.amounts = amounts; self.targets = targets
    }

    /// A movement of a newer version in front costs its place only, never the wearer's targets and amounts.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let first: String? = try c.decodeIfPresent(String.self, forKey: .move)
        move = first.flatMap(RepMove.init(rawValue:)) ?? .pushUps
        amounts = try c.decodeIfPresent([String: Int].self, forKey: .amounts) ?? [:]
        targets = try c.decodeIfPresent([String: Int].self, forKey: .targets) ?? [:]
    }

    public static let amountRange = 1...200, targetRange = 5...2_000

    public func amount(_ m: RepMove) -> Int { min(Self.amountRange.upperBound, max(1, amounts[m.rawValue] ?? m.firstAmount)) }
    public func target(_ m: RepMove) -> Int? {
        targets[m.rawValue].flatMap { $0 > 0 ? min(Self.targetRange.upperBound, max(Self.targetRange.lowerBound, $0)) : nil }
    }
}

public enum RepCounter {
    public struct Tap: Equatable, Sendable, Identifiable {
        public var id: String, move: RepMove, day: String, ts: Int, reps: Int
        public init(id: String, move: RepMove, day: String, ts: Int, reps: Int) {
            self.id = id; self.move = move; self.day = day; self.ts = ts; self.reps = reps
        }
    }

    /// The sets of one movement in one logged workout.
    public struct Logged: Equatable, Sendable {
        public var move: RepMove, day: String, startTs: Int, endTs: Int, reps: [Int]
        public init(move: RepMove, day: String, startTs: Int, endTs: Int, reps: [Int]) {
            self.move = move; self.day = day; self.startTs = startTs; self.endTs = endTs; self.reps = reps
        }
    }

    /// One set made of taps, for the muscles.
    public struct SetCredit: Equatable, Sendable {
        public var move: RepMove, day: String, ts: Int, reps: Int
    }

    static let aroundWorkoutS = 15 * 60
    static let togetherS = 180
    static let leastReps = 5, bestShare = 0.6, mostSetsADay = 6

    /// Taps that are not the repetitions of a logged workout.
    public static func free(_ taps: [Tap], workouts: [Logged]) -> [Tap] {
        taps.filter { t in
            t.reps > 0 && !workouts.contains {
                $0.move == t.move && !$0.reps.isEmpty && t.ts >= $0.startTs - aroundWorkoutS && t.ts <= $0.endTs + aroundWorkoutS
            }
        }
    }

    /// The day's repetitions of a movement: what was tapped, and what a workout logged.
    public static func total(_ move: RepMove, day: String, taps: [Tap], workouts: [Logged]) -> Int {
        let tapped = free(taps, workouts: workouts).filter { $0.move == move && $0.day == day }.reduce(0) { $0 + $1.reps }
        let logged = workouts.filter { $0.move == move && $0.day == day }.flatMap(\.reps).reduce(0, +)
        return tapped + logged
    }

    /// `total` of every day that has repetitions, in one pass.
    public static func totals(_ move: RepMove, taps: [Tap], workouts: [Logged]) -> [String: Int] {
        let done = workouts.filter { $0.move == move }
        var out: [String: Int] = [:]
        for t in free(taps.filter { $0.move == move }, workouts: done) { out[t.day, default: 0] += t.reps }
        for w in done { out[w.day, default: 0] += w.reps.reduce(0, +) }
        return out
    }

    /// Taps of one movement that belong together, in order.
    static func bouts(_ taps: [Tap]) -> [[Tap]] {
        var out: [[Tap]] = []
        for t in taps.sorted(by: { ($0.ts, $0.id) < ($1.ts, $1.id) }) {
            if let last = out.last?.last, t.ts - last.ts <= togetherS, last.day == t.day { out[out.count - 1].append(t) } else { out.append([t]) }
        }
        return out
    }

    /// The sets the taps make. The usual best is the largest set of the four weeks up to that day, tapped or logged.
    public static func credits(_ taps: [Tap], workouts: [Logged]) -> [SetCredit] {
        let open = free(taps, workouts: workouts)
        var out: [SetCredit] = []
        for move in RepMove.allCases {
            let own = bouts(open.filter { $0.move == move }).map { b in
                SetCredit(move: move, day: b[0].day, ts: b[0].ts, reps: b.reduce(0) { $0 + $1.reps })
            }
            let logged = workouts.filter { $0.move == move }
            var perDay: [String: Int] = [:]
            for set in own where set.reps >= leastReps {
                let from = set.ts - 28 * 86_400
                let tapped = own.filter { $0.ts >= from && $0.ts <= set.ts }.map(\.reps).max() ?? 0
                let lifted = logged.filter { $0.startTs >= from && $0.startTs <= set.ts }.flatMap(\.reps).max() ?? 0
                guard Double(set.reps) >= Double(max(tapped, lifted)) * bestShare, perDay[set.day, default: 0] < mostSetsADay else { continue }
                perDay[set.day, default: 0] += 1
                out.append(set)
            }
        }
        return out.sorted { ($0.ts, $0.move.rawValue) < ($1.ts, $1.move.rawValue) }
    }

    /// Days in a row, up to today, on which the target was met; today counts once it is met and breaks nothing before.
    public static func streak(_ move: RepMove, target: Int, today: String, totals: [String: Int]) -> Int {
        guard target > 0 else { return 0 }
        var n = (totals[today] ?? 0) >= target ? 1 : 0
        var day = StudioDay.add(today, -1)
        while (totals[day] ?? 0) >= target { n += 1; day = StudioDay.add(day, -1) }
        return n
    }
}
