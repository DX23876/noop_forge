import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// AfterWorkout.swift: after a workout one card speaks, not three.
//
// The question whether the wearer forgot to stop comes first and alone: until it is answered, time, distance and everything that rests on
// them may be wrong, so nothing is celebrated. Then a best time, then a medal. What did not get the card is named in `also`, for a quiet
// line below it.
//
// The card speaks as the voice after a workout (`voiceId`, the one of the workout moment): while there is a card, no other card speaks
// about the same workout.
//
// Analysis migration required: no.

public enum AfterWorkout {
    /// In the order they get the card.
    public enum Card: String, Codable, CaseIterable, Sendable { case stop, bestTime, medal }

    public struct Answer: Equatable, Sendable {
        public var card: Card?
        public var stop: ForgottenStop.Suggestion?
        /// The best ever over their distances, the longest distance first. The card shows the first.
        public var bests: [BestTimes.Mark]
        public var medals: [Medals.Medal]
        public var also: [Card]
        /// The ledger's id of what the app says about this workout.
        public var voiceId: String
    }

    /// Before this many sessions have covered a distance, the fastest of them is no best time worth a card.
    static let leastSessions = 3

    /// Pure. `quiet`: the app celebrates nothing today (illness, a warning sign); the question still stands.
    public static func order(startTs: Int, stop: ForgottenStop.Suggestion?, bests: [BestTimes.Mark], medals: [Medals.Medal], quiet: Bool) -> Answer {
        let bests = quiet || stop != nil ? [] : bests.sorted { $0.distanceM > $1.distanceM }, medals = quiet || stop != nil ? [] : medals
        let cards = Card.allCases.filter { c in
            switch c {
            case .stop: return stop != nil
            case .bestTime: return !bests.isEmpty
            case .medal: return !medals.isEmpty
            }
        }
        return Answer(card: cards.first, stop: stop, bests: bests, medals: medals, also: Array(cards.dropFirst()), voiceId: "workoutMoment.\(startTs)")
    }

    /// - Parameter medals: what `Medals.sync` just returned, so that the workout of a moment ago is in it.
    public static func read(_ key: WorkoutKey, source: String, lastActionTs: Int? = nil, medals: [Medals.Medal], quiet: Bool, reader: StoreReader, dismissed: [String] = [], timeZone: TimeZone) async throws -> Answer {
        let stop: ForgottenStop.Suggestion?
        // A workout nobody can find has no question; what it earned may still be there.
        do { stop = try await StopCheck.read(startTs: key.startTs, sport: key.sport, source: source, lastActionTs: lastActionTs, reader: reader, dismissed: dismissed) } catch is SessionSpan.Refusal { stop = nil }
        guard stop == nil, !quiet else { return order(startTs: key.startTs, stop: stop, bests: [], medals: [], quiet: quiet) }
        let day = WallClock.reading(key.startTs, timeZone: timeZone).day
        let boards = try await RouteBook.bests(SessionMeasures.family(sport: key.sport), store: reader.store, timeZone: timeZone).boards
        let bests = try await RouteBook.bests(in: key, store: reader.store, timeZone: timeZone)
            .filter { b in b.place == 1 && (boards.first { $0.distanceM == b.mark.distanceM }?.sessions ?? 0) >= leastSessions }.map(\.mark)
        // A goal is closed by the wearer, not by this workout.
        return order(startTs: key.startTs, stop: nil, bests: bests, medals: medals.filter { $0.isNew && $0.group != .goals && ($0.latestDay ?? $0.earnedDay) == day }, quiet: false)
    }
}
