import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The small figure on Today, on Android, over the shared `Figure`. `figure.read` takes the arguments of `training.guidance` (the advice and
/// the safety layer decide what it may say) and `poseOnly` when the app already says something at that place; `figure.choice` says who can
/// be chosen and who is; `figure.choose` keeps the choice; `figure.answer` with "open" takes it back. `figure.next` says which of `gestures` it
/// plays after the `last` one seen, by itself or `tapped`. `play` in `figure.read` names the one gesture a photo wants everywhere.
@MainActor
enum CoreFigure {
    struct Wire: Encodable {
        /// "yes", "no" or null while nobody was asked. Only with a yes there is a figure.
        var answer: String?
        var person: String?
        /// The picture for the pose or the outfit.
        var still: String?
        /// The pictures a tap goes through, today's first.
        var stills: [String]?
        /// A few words of its own under a message it says, by the kind of the message (`Figure.remark`).
        var remarks: [String: String]?
        /// Standing at rest in the clothes of the hour, where a figure has clips (`Figure.Person.standing`).
        var standing: String?
        /// The clips of the way in and out, where a figure has them (`Figure.Person.entering`, `leaving`).
        var enter: [String]?, leave: [String]?
        var pose: String?
        /// What it does at every place it may stand (`Figure.Spot`), in the order it is played. Nothing without a figure.
        var spots: [String: [Figure.Scene]]?
        var text: String?
        /// For `conversation.*`: tapped or put away.
        var entryId: String?
        /// Only while Today may ask (`Figure.offerDue`).
        var askTitle: String?, askText: String?, askNo: String?
    }
    struct Person: Encodable { var person: String, name: String, still: String }
    /// The place in the list, or nil for an empty one.
    struct Next: Encodable { var at: Int? }
    /// `chosen` is nil for nobody, and `answered` tells whether that was somebody's answer; `last` is who comes when it is turned on again.
    struct Choice: Encodable { var people: [Person], chosen: String?, answered: Bool, last: String, askNo: String }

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
                let given = try await Figure.answer(store)
                return CoreRead.json(Choice(people: Figure.Person.allCases.map { Person(person: $0.rawValue, name: $0.name, still: $0.still(.calm)) },
                                            chosen: try await Figure.person(store)?.rawValue, answered: given == .yes || given == .no, last: try await Figure.lastPerson(store).rawValue, askNo: CorePhrase.text(Figure.askNo)))
            case "figure.next":
                guard let names = args["gestures"] as? [String] else { return #"{"error":"args"}"# }
                let last = args["last"] as? String
                let at = args["tapped"] as? Bool == true ? Figure.next(names, last: last) : Figure.arrival(names, last: last)
                return CoreRead.json(Next(at: at))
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
                let wanted = (args["play"] as? String).flatMap(Figure.Gesture.init(rawValue:))
                var spots: [String: [Figure.Scene]] = [:]
                for spot in Figure.Spot.allCases {
                    spots[spot.rawValue] = wanted.map { [person.scene($0)] } ?? Figure.scenes(facts, at: spot, by: person, turn: turn)
                }
                let stills = shown.map { s in person.stills(s.pose, s.outfit).indices.map { person.still(s.pose, s.outfit, turn: turn + $0) } }
                return CoreRead.json(Wire(answer: "yes", person: person.rawValue, still: stills?.first, stills: stills,
                                          remarks: shown.flatMap { $0.quiet ? nil : Figure.remarks(by: person, on: today).mapValues(CorePhrase.text) },
                                          standing: shown.flatMap { person.standing($0.outfit) },
                                          enter: shown.map { person.entering($0.outfit) }, leave: shown.map { person.leaving($0.outfit) },
                                          pose: shown?.pose.rawValue, spots: spots, text: shown?.sentence.map(CorePhrase.text), entryId: shown?.entryId))
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"read"}"# }
    }
}
