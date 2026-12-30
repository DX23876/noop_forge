import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// Medals and weekly suggestions on Android: every `medals.*` and `quests.*` operation over the shared `Medals` and
/// `Quests`. `medals.series` and the `quests.*` operations take the arguments of `training.guidance`, because the advice of
/// the day and the safety layer decide what may be celebrated and suggested, and that has one reader.
@MainActor
enum CoreMedals {
    struct QuestWire: Encodable { var quest: Quests.Quest; var subjectText: String?; var title: String }
    struct BoardWire: Encodable {
        var weekStart: String, weekEnd: String, quests: [QuestWire], rest: String?, restText: String?, scopeText: String
        /// The one card on My goals, or none.
        var card: WeekSuggestion?
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let clock = CoreClock(args)
        // The unit of distances lives in Kotlin's preferences; the shared words read it here.
        _ = CoreRunning.miles(args)
        let dismissed = args["dismissedWorkouts"] as? [String] ?? []
        do {
            switch op {
            case "medals.series":
                let guidance = await CoreTrainingGuidance.snapshot(args, store: store, reader: reader, now: clock.now)
                let read = try await sync(clock, dismissed: dismissed, quiet: guidance.safety.noCelebrations, store: store, reader: reader)
                return CoreRead.json(MedalCollection(read.standings, records: read.records, person: person(args)))
            case "medals.seen":
                guard let ids = args["ids"] as? [String] else { return #"{"error":"args"}"# }
                try await store.markMedalsSeen(ids, at: clock.now)
                return #"{"ok":true}"#
            case "quests.read":
                return CoreRead.json(wire(try await board(args, clock, store: store, reader: reader)))
            case "quests.choose":
                // `choice`: accepted, dismissed, or open (takes the answer back).
                guard let kind = (args["kind"] as? String).flatMap(Quests.Kind.init(rawValue:)), let word = args["choice"] as? String,
                      word == "open" || Quests.Choice(rawValue: word) != nil else { return #"{"error":"args"}"# }
                let before = try await board(args, clock, store: store, reader: reader)
                if let choice = Quests.Choice(rawValue: word) {
                    switch Quests.choose(choice, kind: kind, board: before, now: clock.now) {
                    case .failure(let refusal): return CoreRead.json(["error": refusal.rawValue])
                    case .success(let row): try await store.saveQuest(row)
                    }
                } else {
                    try await store.deleteQuest(weekStart: before.weekStart, kind: kind.rawValue)
                }
                return CoreRead.json(wire(try await board(args, clock, store: store, reader: reader)))
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch {
            return #"{"error":"write"}"#
        }
    }

    /// The person the drawings show (`MedalSeries.Person`).
    static func person(_ args: [String: Any]) -> MedalSeries.Person? {
        MedalSeries.Person(sex: args["sex"] as? String ?? "", bodyFormulaSex: args["bodyFormulaSex"] as? String ?? "")
    }

    static func sync(_ clock: CoreClock, dismissed: [String], quiet: Bool, store: WhoopStore,
                     reader: StoreReader) async throws -> (standings: [MedalSeries.Standing], records: [Medals.Medal]) {
        try await MedalSeries.sync(reader: reader, goals: try await reachedGoals(store: store, timeZone: clock.timeZone),
                                   weekGoals: try await CoreGoalState.read(store: store) { $0.periods.reachedWeeks }, dismissedDetectedSpans: dismissed,
                                   now: clock.now, timeZone: clock.timeZone, quiet: quiet, units: MedalCollection.units)
    }

    private static func board(_ args: [String: Any], _ clock: CoreClock, store: WhoopStore, reader: StoreReader) async throws -> Quests.Board {
        let s = await CoreTrainingGuidance.snapshot(args, store: store, reader: reader, now: clock.now)
        return try await Quests.read(
            reader: reader, advice: Quests.Advice(stance: s.advice.stance, noProgression: s.safety.noProgression || s.safety.stop,
                                                  comeback: s.comeback.away || s.comeback.lightWeek),
            now: clock.now, timeZone: clock.timeZone, firstWeekday: clock.firstWeekday,
            dismissedDetectedSpans: args["dismissedWorkouts"] as? [String] ?? [])
    }

    /// The goals the wearer closed as reached, from the one goal store.
    static func reachedGoals(store: WhoopStore, timeZone: TimeZone) async throws -> [TrainingFacts.Goal] {
        try await CoreGoalState.read(store: store) { context in
            context.goals.goals.compactMap { goal in
                guard let closure = goal.closure, closure.kind == .achieved else { return nil }
                return TrainingFacts.Goal(id: goal.id.uuidString, title: goal.title,
                                          day: WallClock.reading(Int(closure.date.timeIntervalSince1970), timeZone: timeZone).day,
                                          target: goal.target, unit: goal.kind.unit.isEmpty ? nil : goal.kind.unit)
            }
        }
    }

    static func wire(_ b: Quests.Board) -> BoardWire {
        BoardWire(weekStart: b.weekStart, weekEnd: b.weekEnd, quests: b.quests.map {
            QuestWire(quest: $0, subjectText: $0.subject.map(WorkoutSource.localizedDisplaySport), title: CorePhrase.text(MedalText.title($0.kind)))
        }, rest: b.rest?.rawValue, restText: b.rest.map { CorePhrase.text(MedalText.rest($0)) }, scopeText: CorePhrase.text(MedalText.scope), card: WeekSuggestion(b))
    }
}
