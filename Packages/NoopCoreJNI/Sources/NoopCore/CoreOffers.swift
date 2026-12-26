import Foundation
import StrandCore
import WhoopStore

/// What the wearer answered to an offer, on Android, over the shared `OfferAnswers`.
enum CoreOffers {
    /// `offers.read {offer}` and `offers.answer {offer, answer: yes | no | open}`.
    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        guard let offer = (args["offer"] as? String).flatMap(OfferAnswers.Offer.init(rawValue:)) else { return #"{"error":"args"}"# }
        do {
            switch op {
            case "offers.read": return CoreRead.json(["answer": try await OfferAnswers.answer(offer, store: store)?.rawValue])
            case "offers.answer":
                guard let word = args["answer"] as? String, word == "open" || OfferAnswers.Answer(rawValue: word) != nil else { return #"{"error":"args"}"# }
                try await OfferAnswers.set(OfferAnswers.Answer(rawValue: word), for: offer, store: store, now: CoreClock(args).now)
                return #"{"ok":true}"#
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"write"}"# }
    }
}
