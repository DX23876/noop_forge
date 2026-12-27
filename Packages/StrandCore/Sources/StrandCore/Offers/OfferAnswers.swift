import Foundation
import WhoopStore

// OfferAnswers.swift: what the wearer answered to an offer the app makes by itself.
//
// "No, thanks" is the wearer's word, so it is kept in the store with everything else they entered and comes along in a backup. A new phone
// does not ask again. Declining only ends the asking: what was offered can still be found where it belongs.
//
// Offers with answers of their own (a suggestion of the week, a changed threshold, a trip) stay where they are.
//
// Analysis migration required: no.

public enum OfferAnswers {
    /// Which offer. A page may bring its own under a name of its own; the raw value is stored, so never change one.
    public struct Offer: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        /// Letters, digits and dots, sixty at most.
        public init?(rawValue: String) {
            guard (1...60).contains(rawValue.count), rawValue.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }) else { return nil }
            self.rawValue = rawValue
        }
        private init(_ known: String) { rawValue = known }
        /// Take the medicines of the journal into the list.
        public static let medicationJournal = Offer("medication.journal")
        public static let runWalk = Offer("runWalk")
        public static let strengthTest = Offer("strengthTest")
    }

    public enum Answer: String, Codable, CaseIterable, Sendable { case yes, no }

    struct Stored: Codable { var answer: Answer }

    /// nil: nobody has answered yet.
    public static func answer(_ o: Offer, store: WhoopStore) async throws -> Answer? {
        guard let r = try await store.raceRecord(.offerAnswer, id: o.rawValue), let s: Stored = RaceLibrary.read(r) else { return nil }
        return s.answer
    }

    /// nil takes the answer back.
    public static func set(_ a: Answer?, for o: Offer, store: WhoopStore, now: Int) async throws {
        guard let a else { return try await store.deleteRaceRecord(.offerAnswer, id: o.rawValue) }
        try await RaceLibrary.write(.offerAnswer, id: o.rawValue, Stored(answer: a), store: store, now: now)
    }
}
