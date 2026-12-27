import Foundation
import StrandCore
import WhoopStore

/// The moments marked with a double tap on Android: every `moments.*` operation over the shared `MarkedMoments`, so the
/// timeline, the full day and the settings show the same moments, notes and pulse the iPhone shows.
enum CoreMoments {
    static func run(_ op: String, _ args: [String: Any], reader: StoreReader) async -> String {
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        do {
            switch op {
            case "moments.list":
                guard let from = int("from"), let to = int("to") else { return #"{"error":"args"}"# }
                return CoreRead.json(await MarkedMoments.lines(reader: reader, from: from, to: to, limit: int("limit") ?? 100))
            case "moments.add":
                let seconds = (args["seconds"] as? [NSNumber] ?? []).map(\.doubleValue)
                try await MarkedMoments.add(store: reader.store, seconds: seconds)
                return CoreRead.json(["ok": true])
            case "moments.setNote":
                guard let ts = int("ts") else { return #"{"error":"args"}"# }
                return CoreRead.json(["ok": try await MarkedMoments.setNote(store: reader.store, ts: ts, note: args["note"] as? String)])
            case "moments.delete":
                guard let ts = int("ts") else { return #"{"error":"args"}"# }
                return CoreRead.json(["ok": await MarkedMoments.delete(store: reader.store, ts: ts)])
            case "moments.deleteAll":
                try await reader.store.deleteAllMarkedMoments()
                return CoreRead.json(["ok": true])
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch {
            return #"{"error":"write"}"#
        }
    }
}
