import Foundation
import StrandCore
import WhoopStore

/// Records from before a strap was paired, for Android: the question with its words, Keep, Delete and what an
/// interrupted Keep still has to do (`OlderStrapRecords`). The scoring of filled days is a pass with the app's own
/// choices, so Kotlin starts it when `older.toScore` says so; the pass itself notes them (`CoreAnalysis.run`).
enum CoreOlderStrapData {
    struct Question: Encodable {
        let id: Int64
        let phase: String
        let words: OlderStrapRecordsText.Words
    }

    private struct Answer: Encodable {
        let questions: [Question]
        let confirm: OlderStrapRecordsText.Confirm
        /// Keeps that were said and not finished, for the app to carry on.
        let unfinished: [Int64]
    }

    static func run(_ op: String, _ args: [String: Any]) async -> String? {
        guard let store = ShadowSession.storeAndPath?.store else { return #"{"error":"noStore"}"# }
        let id = (args["id"] as? NSNumber)?.int64Value
        switch op {
        case "older.status":
            guard let statuses = try? await OlderStrapRecords.status(store: store),
                  let unfinished = try? await OlderStrapRecords.unfinishedKeeps(store: store) else { return #"{"error":"readFailed"}"# }
            return CoreRead.json(Answer(questions: statuses.map {
                Question(id: $0.pairingId, phase: $0.phase.rawValue, words: OlderStrapRecordsText.words($0))
            }, confirm: .current, unfinished: unfinished))
        case "older.keep":
            guard let id else { return #"{"error":"invalid"}"# }
            // Records no decoder reads yet are in the app's own archive already: Kotlin puts them there before the ack.
            do {
                let result = try await OlderStrapRecords.keep(pairingId: id, store: store,
                                                              subLagInterp: args["subLagInterp"] as? Bool ?? false)
                return CoreRead.json(["text": OlderStrapRecordsText.kept(result)])
            } catch { return CoreRead.json(["error": "keepFailed", "text": OlderStrapRecordsText.keepFailed]) }
        case "older.delete":
            guard let id else { return #"{"error":"invalid"}"# }
            do {
                try await OlderStrapRecords.delete(pairingId: id, store: store)
                return CoreRead.json(["text": OlderStrapRecordsText.deleted])
            } catch { return CoreRead.json(["error": "deleteFailed", "text": OlderStrapRecordsText.deleteFailed]) }
        case "older.toScore":
            // Whether filled days wait for a pass over the whole history.
            let due = (try? await OlderStrapRecords.scoreDue(store: store)) != nil
            return CoreRead.json(["due": due])
        case "older.pairedAt":
            // When this strap was paired, 0 for one that nothing is set aside for. The app's archive of undecodable
            // records asks before it writes any of them back.
            do {
                let pairing = try await store.strapPairing(strapId: args["deviceId"] as? String ?? "")
                return CoreRead.json(["at": pairing?.pairedAt ?? 0])
            } catch { return #"{"error":"readFailed"}"# }
        default:
            return nil
        }
    }
}
