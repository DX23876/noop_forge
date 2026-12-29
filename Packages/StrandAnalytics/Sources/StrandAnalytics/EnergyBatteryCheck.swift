import Foundation

// EnergyBatteryCheck.swift: does the energy battery say more about one person than simple rules do?
//
// Prepared, not claimed: nobody has been asked yet and nothing is stored. The wearer would answer "How much energy do you
// have right now?" from 0 to 100 BEFORE the value is on the screen; an answer given after seeing it is left out, because
// it only repeats what was read. Everything is worked out per person. The rivals are what could make the battery look
// good without being good:
//
// - the time of day alone
// - the time of day, the hours awake and the length of the night
// - the same person's answer a day earlier at the same time
// - Charge, falling in a straight line while awake
//
// The battery and the rivals each get a straight fit to the person's scale from all OTHER days and are judged on the day
// left out, so a rival with more inputs is not rewarded for bending to the answers it is judged by. The unit is the day,
// because answers of one day hang together.
//
// Analysis migration required: no.
public enum EnergyBatteryCheck {
    /// ASSUMPTION: fewer days or answers than this say nothing about one person.
    public static let minDays = 14, minAnswers = 30
    /// ASSUMPTION: "a day earlier at the same time" allows this much apart.
    static let sameTimeMinutes = 90

    public struct Answer: Equatable, Sendable {
        /// The logical day, "yyyy-MM-dd", and the moment on the wearer's clock.
        public var day: String
        public var ts: Int
        public var minuteOfDay: Int
        /// 0 to 100.
        public var felt: Double
        public var askedBeforeValue: Bool
        /// What the battery said at that moment.
        public var battery: Double
        public var hoursAwake: Double
        public var asleepMinutes: Double
        public var charge: Double
        public init(day: String, ts: Int, minuteOfDay: Int, felt: Double, askedBeforeValue: Bool, battery: Double, hoursAwake: Double, asleepMinutes: Double, charge: Double) {
            self.day = day; self.ts = ts; self.minuteOfDay = minuteOfDay; self.felt = felt; self.askedBeforeValue = askedBeforeValue
            self.battery = battery; self.hoursAwake = hoursAwake; self.asleepMinutes = asleepMinutes; self.charge = charge
        }
    }

    public enum Rival: String, CaseIterable, Codable, Sendable { case clock, clockAwakeSleep, dayBefore, chargeLine }

    public enum Verdict: String, Codable, Sendable {
        /// The battery is closer to the answers, by more than chance between days explains.
        case better
        /// The rival is.
        case worse
        /// No difference that would hold.
        case same
        /// Too few days on which both could be judged.
        case tooFew
    }

    public struct Comparison: Equatable, Sendable {
        public var rival: Rival
        /// The mean distance to the answer in points, on the days both could be judged.
        public var batteryError: Double
        public var rivalError: Double
        public var days: Int
        public var verdict: Verdict
    }

    public struct Report: Equatable, Sendable {
        public var days: Int
        public var answers: Int
        public var comparisons: [Comparison]
        /// Only then may the app say that the battery helps this person.
        public var beatsAll: Bool { comparisons.allSatisfy { $0.verdict == .better } }
    }

    public enum Result: Equatable, Sendable {
        case notEnough(days: Int, answers: Int)
        case report(Report)
    }

    public static func run(_ all: [Answer]) -> Result {
        let answers = all.filter { a in
            a.askedBeforeValue && (0...100).contains(a.felt) && [a.battery, a.hoursAwake, a.asleepMinutes, a.charge].allSatisfy(\.isFinite)
        }.sorted { ($0.ts, $0.day) < ($1.ts, $1.day) }
        let days = Set(answers.map(\.day)).sorted()
        guard days.count >= minDays, answers.count >= minAnswers else { return .notEnough(days: days.count, answers: answers.count) }

        func clock(_ a: Answer) -> [Double] { let t = 2 * Double.pi * Double(a.minuteOfDay) / 1_440; return [cos(t), sin(t)] }
        let battery = leaveOneDayOut(answers, days: days) { [$0.battery] }
        let comparisons = Rival.allCases.map { rival -> Comparison in
            let other: [Double?]
            switch rival {
            case .clock: other = leaveOneDayOut(answers, days: days, clock)
            case .clockAwakeSleep: other = leaveOneDayOut(answers, days: days) { clock($0) + [$0.hoursAwake, $0.asleepMinutes / 60] }
            case .chargeLine: other = leaveOneDayOut(answers, days: days) { [$0.charge, $0.hoursAwake] }
            case .dayBefore:
                other = answers.map { a in
                    answers.filter { abs(a.ts - 86_400 - $0.ts) <= sameTimeMinutes * 60 }.min { abs(a.ts - 86_400 - $0.ts) < abs(a.ts - 86_400 - $1.ts) }?.felt
                }
            }
            return compare(rival, answers, battery, other)
        }
        return .report(Report(days: days.count, answers: answers.count, comparisons: comparisons))
    }

    private static func compare(_ rival: Rival, _ answers: [Answer], _ battery: [Double?], _ other: [Double?]) -> Comparison {
        var byDay: [String: [(Double, Double)]] = [:]
        for (n, a) in answers.enumerated() {
            if let b = battery[n], let o = other[n] { byDay[a.day, default: []].append((abs(b - a.felt), abs(o - a.felt))) }
        }
        let days = byDay.sorted { $0.key < $1.key }.map { _, v in
            (battery: v.reduce(0) { $0 + $1.0 } / Double(v.count), rival: v.reduce(0) { $0 + $1.1 } / Double(v.count))
        }
        let n = Double(max(1, days.count)), errors = (days.reduce(0) { $0 + $1.battery } / n, days.reduce(0) { $0 + $1.rival } / n)
        var verdict = Verdict.tooFew
        if days.count >= minDays {
            // The paired difference per day against twice its standard error, near enough to a t test from 14 days up.
            let gains = days.map { $0.rival - $0.battery }, mean = errors.1 - errors.0
            let spread: Double = gains.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
            let error = (spread / (n - 1) / n).squareRoot()
            verdict = abs(mean) <= max(1e-9, 2.2 * error) ? .same : mean > 0 ? .better : .worse
        }
        return Comparison(rival: rival, batteryError: errors.0, rivalError: errors.1, days: days.count, verdict: verdict)
    }

    /// For each answer what a straight fit from all other days says, held on the scale.
    private static func leaveOneDayOut(_ answers: [Answer], days: [String], _ features: (Answer) -> [Double]) -> [Double?] {
        let rows = answers.map { [1] + features($0) }
        let fits = Dictionary(uniqueKeysWithValues: days.map { day -> (String, [Double]?) in
            let kept = answers.indices.filter { answers[$0].day != day }
            return (day, fit(kept.map { rows[$0] }, kept.map { answers[$0].felt }))
        })
        return answers.indices.map { n in
            fits[answers[n].day].flatMap { $0 }.map { w in min(100, max(0, zip(w, rows[n]).reduce(0) { $0 + $1.0 * $1.1 })) }
        }
    }

    /// Least squares over the normal equations. A column that never changes is held near zero instead of failing.
    static func fit(_ x: [[Double]], _ y: [Double]) -> [Double]? {
        guard let k = x.first?.count, x.count > k else { return nil }
        // Centred, so holding back the weights never holds back the level.
        // Written as loops: the older compiler that builds the release gives up on these sums as one expression.
        let n = Double(x.count), my: Double = y.reduce(0, +) / n
        let mx: [Double] = (0..<k).map { c in
            var sum = 0.0
            for row in x { sum += row[c] }
            return sum / n
        }
        var a = [[Double]](repeating: [Double](repeating: 0, count: k - 1), count: k - 1)
        var b = [Double](repeating: 0, count: k - 1)
        for r in 1..<k {
            for c in 1..<k {
                var sum = 0.0
                for row in x { sum += (row[r] - mx[r]) * (row[c] - mx[c]) }
                a[r - 1][c - 1] = r == c ? sum + 1e-6 * n : sum
            }
            for (row, value) in zip(x, y) { b[r - 1] += (row[r] - mx[r]) * (value - my) }
        }
        for p in 0..<(k - 1) {
            let best = (p..<(k - 1)).max { abs(a[$0][p]) < abs(a[$1][p]) }!
            a.swapAt(p, best); b.swapAt(p, best)
            guard abs(a[p][p]) > 1e-12 else { return nil }
            for r in (p + 1)..<max(p + 1, k - 1) {
                let f = a[r][p] / a[p][p]
                for c in p..<(k - 1) { a[r][c] -= f * a[p][c] }
                b[r] -= f * b[p]
            }
        }
        var w = [Double](repeating: 0, count: k - 1)
        for p in stride(from: k - 2, through: 0, by: -1) {
            var known = 0.0
            for c in (p + 1)..<max(p + 1, k - 1) { known += a[p][c] * w[c] }
            w[p] = (b[p] - known) / a[p][p]
        }
        var shift = 0.0
        for (weight, mean) in zip(w, mx.dropFirst()) { shift += weight * mean }
        return [my - shift] + w
    }
}
