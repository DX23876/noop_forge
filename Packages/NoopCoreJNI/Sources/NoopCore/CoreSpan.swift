import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// A shortened workout on Android: `span.read`, `span.preview`, `span.set` `span.restore` and `span.edit` over `SessionSpan`, and the question
/// whether the stop was forgotten: `span.stop` and `span.keepEnd` over `StopCheck`.
@MainActor
enum CoreSpan {
    struct StateWire: Encodable {
        var state: SessionSpan.State
        var refusalText: String?
        var shortenedText: String?
        var title = CorePhrase.text(SpanText.title), explainText = CorePhrase.text(SpanText.explain), restoreText = CorePhrase.text(SpanText.restore)
    }
    struct ValuesWire: Encodable { var values: SessionSpan.Values; var unknownTexts: [String]; var typedTexts: [String] }
    /// `edited` false: the times stand as they were, the phone saves the edit as ever.
    struct EditWire: Encodable { var edited: Bool; var edit: SessionSpan.Edit? }
    struct RefusalWire: Encodable { var error = "refused"; var refusal: SessionSpan.Refusal; var refusalText: String }

    struct StopWire: Encodable {
        var suggestion: ForgottenStop.Suggestion?
        var title = CorePhrase.text(StopText.title), endText = CorePhrase.text(StopText.end)
        var line: String?
        /// Only when the pulse alone tells it.
        var unsureText: String?
        var shortenText = CorePhrase.text(StopText.shorten), chooseText = CorePhrase.text(StopText.choose), keepText = CorePhrase.text(StopText.keep)
    }

    /// `startTs`, `sport` and `source` of the shown row; `from` and `to` for a preview or a cut; `energyProfile` as elsewhere.
    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let ops = ["span.read", "span.preview", "span.set", "span.restore", "span.stop", "span.keepEnd", "span.edit"]
        guard ops.contains(op) else { return #"{"error":"unknownOp"}"# }
        guard let start = (args["startTs"] as? NSNumber)?.intValue, let sport = args["sport"] as? String, let source = args["source"] as? String else {
            return #"{"error":"args"}"#
        }
        let now = Int(CoreClock(args).now), dismissed = args["dismissedWorkouts"] as? [String] ?? []
        do {
            if op == "span.read" {
                let s = try await SessionSpan.state(startTs: start, sport: sport, source: source, reader: reader, dismissed: dismissed)
                return CoreRead.json(StateWire(state: s, refusalText: s.refusal.map { CorePhrase.text(SpanText.refusal($0)) },
                                                 shortenedText: s.isShortened ? CorePhrase.text(SpanText.shortened) : nil))
            }
            if op == "span.stop" {
                let found = try await StopCheck.read(startTs: start, sport: sport, source: source, lastActionTs: (args["lastActionTs"] as? NSNumber)?.intValue, reader: reader,
                                                     dismissed: dismissed)
                return CoreRead.json(StopWire(suggestion: found, line: found.map { CorePhrase.text(StopText.line($0)) },
                                              unsureText: found.flatMap { $0.motionKnown ? nil : CorePhrase.text(StopText.unsure) }))
            }
            if op == "span.keepEnd" {
                try await StopCheck.keep(startTs: start, sport: sport, source: source, reader: reader, dismissed: dismissed, now: now)
                return #"{"ok":true}"#
            }
            if op == "span.restore" {
                return CoreRead.json(try await SessionSpan.restore(startTs: start, sport: sport, source: source, reader: reader, dismissed: dismissed, now: now))
            }
            // `edited` and `old` are whole rows, as `read.workouts` gives them.
            if op == "span.edit" {
                func row(_ k: String) -> WorkoutRow? { (args[k] as? [String: Any]).flatMap { try? JSONDecoder().decode(WorkoutRow.self, from: JSONSerialization.data(withJSONObject: $0)) } }
                guard let edited = row("edited"), let old = row("old"), let profile = CoreGoalEnergy.settings(args).energyProfile else { return #"{"error":"args"}"# }
                let done = try await SessionSpan.edit(edited, of: old, profile: profile, reader: reader, dismissed: dismissed, now: now)
                return CoreRead.json(EditWire(edited: done != nil, edit: done))
            }
            guard let from = (args["from"] as? NSNumber)?.intValue, let to = (args["to"] as? NSNumber)?.intValue,
                  let profile = CoreGoalEnergy.settings(args).energyProfile else { return #"{"error":"args"}"# }
            if op == "span.preview" {
                let v = try await SessionSpan.preview(startTs: start, sport: sport, source: source, from: from, to: to, profile: profile, reader: reader, dismissed: dismissed)
                return CoreRead.json(ValuesWire(values: v, unknownTexts: v.unknown.map { CorePhrase.text(SpanText.unknown($0)) },
                                                typedTexts: v.typed.compactMap { SpanText.typed($0).map(CorePhrase.text) }))
            }
            // Named, so that `Tools/core_op_names.py` finds Android's call.
            if op == "span.set" {
                return CoreRead.json(try await SessionSpan.set(startTs: start, sport: sport, source: source, from: from, to: to, profile: profile, reader: reader,
                                                               dismissed: dismissed, now: now))
            }
            return #"{"error":"unknownOp"}"#
        } catch let r as SessionSpan.Refusal {
            return CoreRead.json(RefusalWire(refusal: r, refusalText: CorePhrase.text(SpanText.refusal(r))))
        } catch {
            return ["span.read", "span.preview", "span.stop"].contains(op) ? #"{"error":"read"}"# : #"{"error":"write"}"#
        }
    }
}
