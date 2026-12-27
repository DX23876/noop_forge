import Foundation
import StrandAnalytics
import WhoopStore

/// Suggestions for the running week from the wearer's own usual week (round B, 2026-12-26): a little above it, never a
/// jump, and only while the advice of the app leaves room for more. The wearer takes one or leaves it. A week that ends
/// without it ends without a word; nothing is counted, lost or caught up.
public enum Quests {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Minutes of training, kilometres in the most used sport, working sets of strength training.
        case trainingMinutes, distance, strengthSets
    }
    public enum Choice: String, Codable, Sendable, CaseIterable { case accepted, dismissed }

    public enum State: String, Codable, Sendable { case offered, accepted, done }

    public struct Quest: Equatable, Codable, Sendable {
        public let kind: Kind
        /// The sport as stored, for a distance.
        public let subject: String?
        public let usual: Double
        public let target: Double
        /// "min", "km" or "sets".
        public let unit: String
        public let have: Double
        public let state: State
    }

    /// Why nothing new is suggested.
    public enum Rest: String, Codable, Sendable, CaseIterable {
        /// Today's advice is to rest or to take it easy.
        case advice
        /// Away on a break, or in the light week after one.
        case comeback
        /// The safety layer holds every increase back (illness, warning signs, pregnancy, too little food).
        case noProgression
        /// Fewer than three of the last four weeks with training.
        case learning
        /// Last week was well below the usual one: the usual week comes first.
        case belowUsual
        /// The week is too far along for a new one.
        case lateInWeek
    }

    public struct Board: Equatable, Codable, Sendable {
        public let weekStart: String
        /// The last day of the week.
        public let weekEnd: String
        /// Accepted ones always, with their progress; offers only when `rest` is nil.
        public let quests: [Quest]
        public let rest: Rest?
        /// The wearer took or left one this week already.
        public let answered: Bool
        /// The days on which a week still offers something (`offerDays`).
        public let isEarly: Bool
        /// How many of the usual weeks had training, of `weeksNeeded`.
        public let weeksSeen: Int
    }

    /// What My goals shows of a board. One card at most, so nobody has to choose between three suggestions.
    public enum Card: Equatable, Sendable {
        case offer(Quest)
        /// With the reason to go easy now, when there is one: what was taken is no order.
        case taken([Quest], rest: Rest?)
        case rest(Rest)
        /// Weeks with training so far, and how many it takes.
        case learning(have: Int, need: Int)
    }

    /// What the training advice says today, from the one guidance read of the app (`TrainingGuidanceReader.Snapshot`).
    public struct Advice: Equatable, Sendable {
        public var stance: AdviceStance?
        public var noProgression: Bool
        public var comeback: Bool

        public init(stance: AdviceStance?, noProgression: Bool, comeback: Bool) {
            self.stance = stance; self.noProgression = noProgression; self.comeback = comeback
        }
    }

    static let usualWeeks = 4
    static let weeksNeeded = 3
    /// The target lies between these shares of the usual week, or there is none.
    static let stepUp = 1.05
    static let mostUp = 1.10
    /// Below this share of the usual week, last week was no usual week.
    static let usualFloor = 0.7
    /// Offers are made on the first days of a week only; a target offered late would be a jump for the days left.
    static let offerDays = 3

    /// The usual amount and the target; nil when a step in whole units would be more than a tenth.
    static func target(usual: Double, kind: Kind) -> Double? {
        let step: Double
        switch kind {
        case .trainingMinutes: step = usual >= 50 ? 5 : 1
        case .distance: step = usual >= 10 ? 0.5 : 0.1
        case .strengthSets: step = 1
        }
        func units(_ share: Double) -> Double { (usual * share / step * 1000).rounded() / 1000 }
        let up = units(stepUp).rounded(.up), most = units(mostUp).rounded(.down)
        let value = min(up, most) * step
        return value > usual * 1.001 ? (value * 10).rounded() / 10 : nil
    }

    public static func board(_ facts: TrainingFacts, advice: Advice, chosen: [QuestRow], today: String,
                             firstWeekday: Int) -> Board {
        let start = TrainingFacts.weekStart(today, firstWeekday: firstWeekday)
        let end = WallClock.shift(start, by: 6)
        func week(_ back: Int) -> ClosedRange<String> {
            let first = WallClock.shift(start, by: -7 * back)
            return first...WallClock.shift(first, by: 6)
        }
        func amount(_ kind: Kind, _ subject: String?, in days: ClosedRange<String>) -> Double {
            switch kind {
            case .trainingMinutes: return facts.sessions.filter { days.contains($0.day) }.reduce(0) { $0 + $1.minutes }.rounded()
            case .distance:
                let key = subject.map(Medals.sportKey)
                let km = facts.sessions.filter { days.contains($0.day) && $0.kind == .endurance && Medals.sportKey($0.sport) == key }
                    .reduce(0) { $0 + ($1.distanceKm ?? 0) }
                return (km * 10).rounded() / 10
            case .strengthSets: return Double(facts.lifts.filter { days.contains($0.day) }.reduce(0) { $0 + $1.sets })
            }
        }
        func unit(_ kind: Kind) -> String {
            switch kind { case .trainingMinutes: return "min"; case .distance: return "km"; case .strengthSets: return "sets" }
        }

        let mine = chosen.filter { $0.weekStart == start }
        var quests: [Quest] = mine.compactMap { row in
            guard row.choice == Choice.accepted.rawValue, let kind = Kind(rawValue: row.kind) else { return nil }
            let have = amount(kind, row.subject, in: start...end)
            return Quest(kind: kind, subject: row.subject, usual: row.usual, target: row.target, unit: unit(kind), have: have,
                         state: have >= row.target ? .done : .accepted)
        }

        // The most used sport by distance over the usual weeks.
        let span = week(usualWeeks).lowerBound...week(1).upperBound
        let bySport = Dictionary(grouping: facts.sessions.filter { span.contains($0.day) && $0.kind == .endurance && ($0.distanceKm ?? 0) > 0 },
                                 by: { Medals.sportKey($0.sport) })
        let sport = bySport.max { a, b in
            (a.value.reduce(0) { $0 + ($1.distanceKm ?? 0) }, b.key) < (b.value.reduce(0) { $0 + ($1.distanceKm ?? 0) }, a.key)
        }?.value.max { $0.startTs < $1.startTs }?.sport

        var offers: [Quest] = [], known = false, low = false
        for kind in Kind.allCases {
            let subject = kind == .distance ? sport : nil
            if kind == .distance, subject == nil { continue }
            let weeks = (1...usualWeeks).map { amount(kind, subject, in: week($0)) }
            guard weeks.filter({ $0 > 0 }).count >= weeksNeeded else { continue }
            known = true
            let sorted = weeks.sorted()
            let usual = (sorted[usualWeeks / 2 - 1] + sorted[usualWeeks / 2]) / 2
            guard weeks[0] >= usual * usualFloor else { low = true; continue }
            guard !mine.contains(where: { $0.kind == kind.rawValue }), let target = target(usual: usual, kind: kind) else { continue }
            let have = amount(kind, subject, in: start...end)
            // Reached before it was offered: nothing to suggest.
            guard have < target else { continue }
            offers.append(Quest(kind: kind, subject: subject, usual: usual, target: target, unit: unit(kind), have: have, state: .offered))
        }

        let rest: Rest?
        if advice.noProgression { rest = .noProgression }
        else if advice.comeback { rest = .comeback }
        else if advice.stance == .rest || advice.stance == .easy { rest = .advice }
        else if !known { rest = .learning }
        else if low, offers.isEmpty { rest = .belowUsual }
        else if today >= WallClock.shift(start, by: offerDays) { rest = .lateInWeek }
        else { rest = nil }
        if rest == nil { quests += offers }
        return Board(weekStart: start, weekEnd: end, quests: quests, rest: rest, answered: !mine.isEmpty,
                     isEarly: today < WallClock.shift(start, by: offerDays),
                     weeksSeen: (1...usualWeeks).filter { amount(.trainingMinutes, nil, in: week($0)) > 0 }.count)
    }

    /// The one card, or none. A taken suggestion stays to the end of its week. Everything else speaks on the first days of a
    /// week only, one suggestion at a time and none after an answer, and it says nothing to somebody without any training.
    public static func card(_ b: Board) -> Card? {
        let taken = b.quests.filter { $0.state != .offered }
        if !taken.isEmpty {
            let holds = b.rest.flatMap { [.advice, .comeback, .noProgression].contains($0) ? $0 : nil }
            return .taken(taken, rest: taken.allSatisfy { $0.state == .done } ? nil : holds)
        }
        guard b.isEarly, !b.answered, b.weeksSeen > 0 else { return nil }
        if let offer = b.quests.first { return .offer(offer) }
        switch b.rest {
        case nil, .lateInWeek: return nil
        case .learning: return .learning(have: min(b.weeksSeen, weeksNeeded), need: weeksNeeded)
        case let rest?: return .rest(rest)
        }
    }

    public enum Refusal: String, Error, Codable, Sendable {
        /// Not on the board as an offer (any more).
        case notOffered
    }

    /// The row for the wearer's answer to an offer on `board`. An accepted one can still be dismissed.
    public static func choose(_ choice: Choice, kind: Kind, board: Board, now: Int) -> Result<QuestRow, Refusal> {
        guard let q = board.quests.first(where: { $0.kind == kind }), choice == .dismissed || q.state == .offered
        else { return .failure(.notOffered) }
        return .success(QuestRow(weekStart: board.weekStart, kind: kind.rawValue, subject: q.subject, usual: q.usual,
                                 target: q.target, choice: choice.rawValue, decidedTs: now))
    }

    /// The board from the stored training and the wearer's answers.
    public static func read(reader: StoreReader, advice: Advice, now: Int, timeZone: TimeZone, firstWeekday: Int,
                            dismissedDetectedSpans: [String]) async throws -> Board {
        let today = WallClock.reading(now, timeZone: timeZone).day
        let start = TrainingFacts.weekStart(today, firstWeekday: firstWeekday)
        // A pause of the plans and its easier days, which can last longer than the light week of the advice.
        var advice = advice
        if try await PlanPauseBook.pauses(reader.store).contains(where: { $0.rounds(on: today) > 0 || $0.covers(today) }) { advice.comeback = true }
        let facts = try await TrainingFacts.read(reader: reader, from: now - (usualWeeks + 2) * 7 * 86_400, now: now,
                                                 timeZone: timeZone, dismissedDetectedSpans: dismissedDetectedSpans)
        return board(facts, advice: advice, chosen: try await reader.store.quests(weekStart: start), today: today,
                     firstWeekday: firstWeekday)
    }
}
