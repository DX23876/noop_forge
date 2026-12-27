import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The year in sport on Android: `year.read` and `year.entry` over the shared `YearInSport`.
@MainActor
enum CoreYear {
    struct ItemWire: Encodable {
        var item: YearInSport.Item
        /// The sport or part of the day in the app's language, the exercise or the goal.
        var nameText: String?
        /// A best time's distance or a medal's title.
        var title: String?
    }
    struct ChapterWire: Encodable {
        var chapter: YearInSport.Chapter
        var title: String
        var line: String
        var nameText: String?
        var items: [ItemWire]
    }
    struct DoorWire: Encodable { var door: YearSportDoor? }
    struct Wire: Encodable {
        var page: YearInSport
        /// The cards the page and its pictures draw, words and units written (`YearSportDeck`, the same on the iPhone).
        var deck: YearSportDeck
        var title: String
        var chapters: [ChapterWire]
        var beforeText: String
        var bestEverText = CorePhrase.text(YearText.bestEver)
        var emptyText: String?
        var undecidedText: String?
        var shareNoteText = CorePhrase.text(YearText.shareNote)
        var shareHealthText = CorePhrase.text(YearText.shareHealth)
    }

    /// `year.entry`: the way to the page (`door`), or none while no year has enough. `year.read`: `year` (without one the year the
    /// page opens with), `forSharing`, `includeHealth`. Both with `dismissedWorkouts` and the common ones.
    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        guard op == "year.read" || op == "year.entry" else { return #"{"error":"unknownOp"}"# }
        let clock = CoreClock(args), dismissed = args["dismissedWorkouts"] as? [String] ?? []
        // The unit of distances lives in Kotlin's preferences; the shared words read it here.
        _ = CoreRunning.miles(args)
        do {
            if op == "year.entry" {
                let entry = try await YearInSport.entry(reader: reader, dismissedDetectedSpans: dismissed, now: clock.now, timeZone: clock.timeZone)
                return CoreRead.json(DoorWire(door: entry.map(YearSportDoor.init)))
            }
            let source = try await YearInSport.source(reader: reader, goals: try await CoreMedals.reachedGoals(store: store, timeZone: clock.timeZone),
                                                      dismissedDetectedSpans: dismissed, now: clock.now, timeZone: clock.timeZone)
            let year = (args["year"] as? NSNumber)?.intValue ?? source.openingYear
            guard (1...9_999).contains(year) else { return #"{"error":"args"}"# }
            let page = await YearInSport.read(source, year: year, reader: reader)
            return CoreRead.json(wire(args["forSharing"] as? Bool ?? false ? page.forSharing(includeHealth: args["includeHealth"] as? Bool ?? false) : page, sex: args["sex"] as? String))
        } catch {
            return #"{"error":"read"}"#
        }
    }

    static func wire(_ y: YearInSport, sex: String?) -> Wire {
        Wire(page: y, deck: YearSportDeck(y, sex: sex), title: CorePhrase.text(YearText.title(y)), chapters: y.chapters.map { c in
            ChapterWire(chapter: c, title: CorePhrase.text(YearText.title(c.kind)), line: CorePhrase.text(YearText.line(c)), nameText: text(c.name),
                        items: c.items.map { i in
                            ItemWire(item: i, nameText: text(i.name),
                                     title: i.distanceM.map { CorePhrase.text(RouteText.distance($0)) }
                                         ?? i.medalKind.map { CorePhrase.text(MedalText.title($0, count: Int(i.value ?? 0))) })
                        })
        }, beforeText: CorePhrase.text(YearText.before(y)), emptyText: y.chapters.isEmpty ? CorePhrase.text(YearText.empty(y.year)) : nil,
           undecidedText: YearText.undecided(y.undecided).map(CorePhrase.text))
    }

    private static func text(_ name: YearInSport.Name?) -> String? {
        guard let name else { return nil }
        guard let raw = name.text else { return CorePhrase.text(YearText.hidden(name.kind)) }
        switch name.kind {
        case .sport: return WorkoutSource.localizedDisplaySport(raw)
        case .exercise: return name.id.map { ExerciseTitles.title(id: $0, english: raw) } ?? raw
        case .partOfDay: return CorePhrase.text(YearText.partOfDay(raw))
        case .goal: return raw
        }
    }
}
