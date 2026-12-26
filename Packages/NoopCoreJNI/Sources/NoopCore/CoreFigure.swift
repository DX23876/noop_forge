import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The small figure on Today, on Android, over the shared `Figure`. `figure.read` takes the arguments of `training.guidance` (the advice and
/// the safety layer decide what it may say) and `poseOnly` when the app already says something at that place; `figure.answer` keeps the
/// wearer's yes or no.
@MainActor
enum CoreFigure {
    struct Wire: Encodable {
        /// "yes", "no" or null while nobody was asked. Only with a yes there is a pose.
        var answer: String?
        var pose: String?
        var text: String?
        /// For `conversation.*`: tapped or put away.
        var entryId: String?
        var askTitle: String?, askText: String?, askYes: String?, askNo: String?
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let clock = CoreClock(args)
        do {
            switch op {
            case "figure.answer":
                guard let raw = args["answer"] as? String, raw == "open" || Figure.Answer(rawValue: raw) != nil else { return #"{"error":"args"}"# }
                try await Figure.setAnswer(Figure.Answer(rawValue: raw), store: store)
                return #"{"ok":true}"#
            case "figure.read":
                let answer = try await Figure.answer(store)
                guard answer == .yes else {
                    let ask = answer == nil
                    func t(_ p: CatalogPhrase) -> String? { ask ? CorePhrase.text(p) : nil }
                    return CoreRead.json(Wire(answer: answer?.rawValue, askTitle: t(Figure.askTitle), askText: t(Figure.askText), askYes: t(Figure.askYes), askNo: t(Figure.askNo)))
                }
                let guidance = await CoreTrainingGuidance.snapshot(args, store: store, reader: reader, now: clock.now)
                let facts = try await Figure.facts(reader: reader, quiet: guidance.safety.noCelebrations || guidance.safety.stop || guidance.comeback.away, stance: guidance.advice.stance,
                                                   now: clock.now, calendar: clock.calendar, dismissedDetectedSpans: args["dismissedWorkouts"] as? [String] ?? [])
                let shown = try await Figure.now(facts, store: store, today: WallClock.reading(clock.now, timeZone: clock.timeZone).day, now: clock.now,
                                                 poseOnly: args["poseOnly"] as? Bool ?? false)
                return CoreRead.json(Wire(answer: "yes", pose: shown?.pose.rawValue, text: shown?.sentence.map(CorePhrase.text), entryId: shown?.entryId))
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"read"}"# }
    }
}
