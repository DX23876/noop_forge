import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// A shortened workout on Android: `span.read`, `span.preview`, `span.set` and `span.restore` over `SessionSpan`.
@MainActor
enum CoreSpan {
    struct StateWire: Encodable { var state: SessionSpan.State; var refusalText: String? }
    struct ValuesWire: Encodable { var values: SessionSpan.Values; var unknownTexts: [String]; var typedTexts: [String] }
    struct RefusalWire: Encodable { var error = "refused"; var refusal: SessionSpan.Refusal; var refusalText: String }

    /// `startTs`, `sport` and `source` of the shown row; `from` and `to` for a preview or a cut; `energyProfile` as elsewhere.
    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let ops = ["span.read", "span.preview", "span.set", "span.restore"]
        guard ops.contains(op) else { return #"{"error":"unknownOp"}"# }
        guard let start = (args["startTs"] as? NSNumber)?.intValue, let sport = args["sport"] as? String, let source = args["source"] as? String else {
            return #"{"error":"args"}"#
        }
        let now = Int(CoreClock(args).now), dismissed = args["dismissedWorkouts"] as? [String] ?? []
        do {
            if op == "span.read" {
                let s = try await SessionSpan.state(startTs: start, sport: sport, source: source, reader: reader, dismissed: dismissed)
                return CoreRead.json(StateWire(state: s, refusalText: s.refusal.map { CorePhrase.text(SpanText.refusal($0)) }))
            }
            if op == "span.restore" {
                return CoreRead.json(try await SessionSpan.restore(startTs: start, sport: sport, source: source, reader: reader, dismissed: dismissed, now: now))
            }
            guard let from = (args["from"] as? NSNumber)?.intValue, let to = (args["to"] as? NSNumber)?.intValue,
                  let profile = CoreGoalEnergy.settings(args).energyProfile else { return #"{"error":"args"}"# }
            if op == "span.preview" {
                let v = try await SessionSpan.preview(startTs: start, sport: sport, source: source, from: from, to: to, profile: profile, reader: reader, dismissed: dismissed)
                return CoreRead.json(ValuesWire(values: v, unknownTexts: v.unknown.map { CorePhrase.text(SpanText.unknown($0)) },
                                                typedTexts: v.typed.compactMap { SpanText.typed($0).map(CorePhrase.text) }))
            }
            return CoreRead.json(try await SessionSpan.set(startTs: start, sport: sport, source: source, from: from, to: to, profile: profile, reader: reader,
                                                           dismissed: dismissed, now: now))
        } catch let r as SessionSpan.Refusal {
            return CoreRead.json(RefusalWire(refusal: r, refusalText: CorePhrase.text(SpanText.refusal(r))))
        } catch {
            return op == "span.read" || op == "span.preview" ? #"{"error":"read"}"# : #"{"error":"write"}"#
        }
    }
}
