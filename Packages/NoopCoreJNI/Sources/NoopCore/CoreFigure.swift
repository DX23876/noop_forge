import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The small figure on Today, on Android, over the shared `Figure`. `figure.read` takes the arguments of `training.guidance` (the advice and
/// the safety layer decide what it may say) and `poseOnly` when the app already says something at that place; `figure.choice` says who can
/// be chosen and who is; `figure.choose` keeps the choice; `figure.answer` with "open" takes it back.
@MainActor
enum CoreFigure {
    struct Wire: Encodable {
        /// "yes", "no" or null while nobody was asked. Only with a yes there is a figure.
        var answer: String?
        var person: String?
        /// The picture for the pose or the outfit, and the clip that belongs to the pose; an outfit has none.
        var still: String?, gesture: String?
        /// The pictures a tap goes through, today's first.
        var stills: [String]?
        /// A few words of its own under a message it says, by the kind of the message (`Figure.remark`).
        var remarks: [String: String]?
        /// The clips of the way in and out, where a figure has them (`Figure.Person.entering`, `leaving`).
        var enter: [String]?, leave: [String]?
        var pose: String?
        var text: String?
        /// For `conversation.*`: tapped or put away.
        var entryId: String?
        /// Only while Today may ask (`Figure.offerDue`).
        var askTitle: String?, askText: String?, askNo: String?
    }
    struct Person: Encodable { var person: String, name: String, still: String }
    struct Choice: Encodable { var people: [Person], chosen: String?, askNo: String }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let clock = CoreClock(args)
        do {
            switch op {
            case "figure.answer":
                guard let raw = args["answer"] as? String, raw == "open" || Figure.Answer(rawValue: raw) != nil else { return #"{"error":"args"}"# }
                try await Figure.setAnswer(Figure.Answer(rawValue: raw), store: store)
                return #"{"ok":true}"#
            case "figure.choose":
                guard let raw = args["person"] as? String, raw == "none" || Figure.Person(rawValue: raw) != nil else { return #"{"error":"args"}"# }
                try await Figure.choose(Figure.Person(rawValue: raw), store: store)
                return #"{"ok":true}"#
            case "figure.choice":
                return CoreRead.json(Choice(people: Figure.Person.allCases.map { Person(person: $0.rawValue, name: $0.name, still: $0.still(.calm)) },
                                            chosen: try await Figure.person(store)?.rawValue, askNo: CorePhrase.text(Figure.askNo)))
            case "figure.read":
                let today = WallClock.reading(clock.now, timeZone: clock.timeZone).day
                let answer = try await Figure.answer(store)
                guard let person = try await Figure.person(store) else {
                    let ask = try await Figure.offerDue(reader: reader, today: today)
                    func t(_ p: CatalogPhrase) -> String? { ask ? CorePhrase.text(p) : nil }
                    return CoreRead.json(Wire(answer: answer?.rawValue, askTitle: t(Figure.askTitle), askText: t(Figure.askText), askNo: t(Figure.askNo)))
                }
                let guidance = await CoreTrainingGuidance.snapshot(args, store: store, reader: reader, now: clock.now)
                let facts = try await Figure.facts(reader: reader, advice: guidance.forFigure,
                                                   now: clock.now, calendar: clock.calendar, dismissedDetectedSpans: args["dismissedWorkouts"] as? [String] ?? [])
                let shown = try await Figure.now(facts, store: store, today: today, now: clock.now,
                                                 poseOnly: args["poseOnly"] as? Bool ?? false)
                let turn = Figure.turn(on: today)
                let stills = shown.map { s in person.stills(s.pose, s.outfit).indices.map { person.still(s.pose, s.outfit, turn: turn + $0) } }
                return CoreRead.json(Wire(answer: "yes", person: person.rawValue, still: stills?.first, gesture: shown.flatMap { $0.outfit == nil ? $0.pose.gesture : nil },
                                          stills: stills, remarks: shown.flatMap { $0.quiet ? nil : Figure.remarks(by: person, on: today).mapValues(CorePhrase.text) },
                                          enter: shown.map { person.entering($0.pose, $0.outfit) }, leave: shown.map { person.leaving($0.pose, $0.outfit) },
                                          pose: shown?.pose.rawValue, text: shown?.sentence.map(CorePhrase.text), entryId: shown?.entryId))
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"read"}"# }
    }
}
