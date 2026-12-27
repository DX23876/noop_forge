import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Moving a day of the plan on Android, over the shared `PlanMove`: `studio.plan.moveDayPreview` and `studio.plan.moveDay` for a Training
/// Studio plan, `plan.day.movePreview` and `plan.day.move` for the entries of the run and walk plan.
enum CorePlanMove {
    struct WarningWire: Encodable { var kind: PlanMove.Warning.Kind; var days: [String]; var dayText: String; var text: String }
    /// What moves, with its name where the plan knows one and the two days in words.
    struct StepWire: Encodable { var id: String; var from: String; var to: String; var title: String?; var fromText: String; var toText: String }
    struct OptionWire: Encodable { var way: PlanMove.Way; var wayText: String; var steps: [StepWire]; var warnings: [WarningWire]; var nothingText: String? }
    struct Wire: Encodable {
        var options: [OptionWire] = []
        var refusal: PlanMove.Refusal?
        var refusalText: String?
        var title = CorePhrase.text(PlanMoveText.title), noteText = CorePhrase.text(PlanMoveText.onlyThisWeek)
    }

    static func wire(_ plan: StudioPlan? = nil, _ make: () throws -> [PlanMove.Option]) -> Wire {
        do {
            return Wire(options: try make().map { o in
                OptionWire(way: o.way, wayText: CorePhrase.text(PlanMoveText.way(o.way)), steps: o.steps.map { s in
                               let session = plan.flatMap { p in p.weekIndex(of: s.from).flatMap { p.week($0).first { $0.id == s.id } } }
                               return StepWire(id: s.id, from: s.from, to: s.to, title: session.map(StudioSessionText.title),
                                               fromText: StudioDateText.weekday(s.from), toText: StudioDateText.weekday(s.to))
                           },
                           warnings: o.warnings.map { WarningWire(kind: $0.kind, days: $0.days, dayText: $0.days.map(StudioDateText.weekday).joined(separator: ", "), text: CorePhrase.text(PlanMoveText.warning($0.kind))) },
                           nothingText: o.warnings.isEmpty ? CorePhrase.text(PlanMoveText.nothingFollows) : nil)
            })
        } catch {
            let r = error as? PlanMove.Refusal ?? .nothingToMove
            return Wire(refusal: r, refusalText: CorePhrase.text(PlanMoveText.refusal(r)))
        }
    }

    struct Request {
        var from: String, to: String, today: String, id: String?, way: PlanMove.Way?, done: Set<String>, races: Set<String>
        init?(_ args: [String: Any], today: String) {
            guard let from = args["from"] as? String, let to = args["to"] as? String, PlannedDay.dayIsValid(from), PlannedDay.dayIsValid(to) else { return nil }
            self.from = from; self.to = to; self.today = args["today"] as? String ?? today; id = args["sessionId"] as? String
            way = (args["way"] as? String).flatMap(PlanMove.Way.init(rawValue:)); done = Set(args["doneIds"] as? [String] ?? [])
            races = Set((args["raceDays"] as? [String] ?? []).filter(PlannedDay.dayIsValid))
        }
    }

    /// The sessions of the week around `day` that are done, by their ids in the plan: what the phone does not say is read here.
    static func done(_ plan: StudioPlan, around day: String, store: WhoopStore) async throws -> Set<String> {
        try await StudioPlanSync.doneSessions(store: store, plan: plan, around: day)
    }

    static func options(_ plan: StudioPlan, _ r: Request, library: [TrainingExercise]) throws -> [PlanMove.Option] {
        try PlanMove.options(plan, from: r.from, to: r.to, sessionId: r.id, today: r.today, done: r.done, raceDays: r.races,
                             library: Dictionary(library.map { ($0.id, $0) }) { a, _ in a })
    }

    /// The entries of the week around `from` (`weekStart` as `plan.week` takes it); the way that was chosen is written when `save` is set.
    static func dated(_ args: [String: Any], save: Bool, store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        guard let r = Request(args, today: WallClock.reading(clock.now, timeZone: clock.timeZone).day), !save || r.way != nil else { return #"{"error":"args"}"# }
        let start = PlannedWeek.weekStart(containing: r.from, weekStart: (args["weekStart"] as? String).flatMap(TrainingWeekStart.init(rawValue:)) ?? .monday)
        let end = PlannedWeek.addDays(start, 6)
        guard let entries = try? await store.plannedDays(from: PlannedWeek.addDays(start, -3), to: PlannedWeek.addDays(end, 3), source: nil) else { return #"{"error":"read"}"# }
        func make() throws -> [PlanMove.Option] { try PlanMove.options(entries, from: r.from, to: r.to, id: r.id, week: start...end, today: r.today) }
        guard save else { return CoreRead.json(wire(nil, make)) }
        guard let option = (try? make())?.first(where: { $0.way == r.way }) else { return CoreRead.json(wire(nil, make)) }
        guard (try? await store.upsertPlannedDays(PlanMove.apply(option, to: entries, now: clock.now))) != nil else { return #"{"error":"write"}"# }
        return #"{"ok":true}"#
    }
}
