import Foundation

// WhatWorksFeed.swift — the first pairs of "What works for you" (Training Load plan §9.3 Paket 5, Q50), built from
// the wearer's own data for `WhatWorks.evaluate`. Every outcome is against the wearer's own course, every factor is
// from before the morning or session it is paired with, and days the journal names being unwell are left out.
//
//   - `alcohol.recovery`: alcohol logged on the evening before (journal day D − 1) against the morning's Charge on
//     day D minus the mean of the 28 days before it (at least 14 of them).
//   - `sleepDebt.strength`: the three nights up to the session averaging under seven hours, against the session's
//     strength: each lift's best estimated maximum against the median of that lift's sessions in the 56 days
//     before (at least three, the session itself never part of its own course), in percent, averaged over the
//     session's lifts.
//   - `sleep.effort`: a night under seven hours before the session, against how hard the sets felt: the wearer's
//     own mean effort rating of the 56 days before minus this session's (so a set that felt easier is positive).
//
// Seven hours is the adult minimum of the AASM/SRS consensus (Watson et al. 2015). Lighter weeks are not yet left
// out (no stored mark says which weeks were lighter); the four-week hold in `WhatWorks` is what guards against a
// one-off week.
//
// Analysis migration required: no. Nothing is stored; the finding is worked out from stored inputs when read.

public enum WhatWorksFeed {

    public enum PairId: String, CaseIterable, Sendable {
        case alcoholRecovery = "alcohol.recovery"
        case sleepDebtStrength = "sleepDebt.strength"
        case sleepEffort = "sleep.effort"
    }

    /// A night under this many minutes counts as short.
    public static let shortNightMinutes = 420.0

    public struct Day: Sendable {
        public let day: String
        public let recovery: Double?
        public let sleepMinutes: Double?
        public init(day: String, recovery: Double?, sleepMinutes: Double?) {
            self.day = day; self.recovery = recovery; self.sleepMinutes = sleepMinutes
        }
    }

    static func add(_ day: String, _ n: Int) -> String { WeeklyDigestEngine.addDays(day, n) }

    /// Every pair from the wearer's days, yes-answers of the journal and lift histories (one list per exercise).
    public static func pairs(days: [Day], journal: [(day: String, question: String, notes: String?)],
                             lifts: [[ExercisePerformancePoint]]) -> [WhatWorks.Pair] {
        let alcohol = JournalCauseMatch.days(of: .alcohol, in: journal)
        let unwell = JournalCauseMatch.days(of: .sick, in: journal)
        func ill(_ d: String) -> Bool { unwell.contains(d) || unwell.contains(add(d, -1)) }
        let byDay = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })

        // Alcohol the evening before and the morning's Charge against its own month.
        var recoverySessions: [WhatWorks.Session] = []
        var alcoholMornings = Set<String>()
        for d in days.map(\.day).sorted() where !ill(d) {
            guard let r = byDay[d]?.recovery else { continue }
            let prior = (1...28).compactMap { byDay[add(d, -$0)]?.recovery }
            guard prior.count >= 14 else { continue }
            recoverySessions.append(.init(day: d, value: r - prior.reduce(0, +) / Double(prior.count)))
            if alcohol.contains(add(d, -1)) { alcoholMornings.insert(d) }
        }

        // Strength sessions: one value per session day, from each lift against its own course.
        var strength: [String: [Double]] = [:]
        var effort: [String: [Double]] = [:]
        for points in lifts {
            for p in points {
                let before = points.filter { $0.day < p.day && $0.day >= add(p.day, -56) }
                if let e = p.bestE1RMKg {
                    let course = before.compactMap(\.bestE1RMKg).sorted()
                    if course.count >= 3 {
                        let median = course.count % 2 == 0
                            ? (course[course.count / 2 - 1] + course[course.count / 2]) / 2 : course[course.count / 2]
                        if median > 0 { strength[p.day, default: []].append(100 * (e / median - 1)) }
                    }
                }
                if let rpe = p.meanRpe {
                    let course = before.compactMap(\.meanRpe)
                    if course.count >= 3 { effort[p.day, default: []].append(course.reduce(0, +) / Double(course.count) - rpe) }
                }
            }
        }
        func sessions(_ m: [String: [Double]]) -> [WhatWorks.Session] {
            m.keys.sorted().filter { !ill($0) }.map { .init(day: $0, value: m[$0]!.reduce(0, +) / Double(m[$0]!.count)) }
        }
        let strengthSessions = sessions(strength), effortSessions = sessions(effort)

        let debtDays = Set(strengthSessions.map(\.day).filter { d in
            let nights = (0...2).compactMap { byDay[add(d, -$0)]?.sleepMinutes }
            return nights.count == 3 && nights.reduce(0, +) / 3 < shortNightMinutes
        })
        let shortDays = Set(effortSessions.map(\.day).filter { (byDay[$0]?.sleepMinutes ?? .infinity) < shortNightMinutes })
        // A session without a known night cannot sit on either side.
        let knownNight = effortSessions.filter { byDay[$0.day]?.sleepMinutes != nil }
        let knownThree = strengthSessions.filter { d in (0...2).allSatisfy { byDay[add(d.day, -$0)]?.sleepMinutes != nil } }

        return [
            .init(id: PairId.alcoholRecovery.rawValue, factorDays: alcoholMornings, sessions: recoverySessions),
            .init(id: PairId.sleepDebtStrength.rawValue, factorDays: debtDays, sessions: knownThree),
            .init(id: PairId.sleepEffort.rawValue, factorDays: shortDays, sessions: knownNight),
        ]
    }

    /// The findings on `today`, in the order of `PairId`.
    public static func findings(days: [Day], journal: [(day: String, question: String, notes: String?)],
                                lifts: [[ExercisePerformancePoint]], today: String) -> [WhatWorks.Finding] {
        WhatWorks.evaluate(pairs(days: days, journal: journal, lifts: lifts), today: today)
    }
}
