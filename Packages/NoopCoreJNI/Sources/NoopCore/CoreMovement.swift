import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The ready programmes and the movement check on Android, over the shared `MovementShown` and `MovementBook`.
///
/// Ops: `page` every programme with its filters; `today` what waits today; `detail` {id} one programme with its `session` for the
/// guided player; `days` {id, days} keeps weekdays (none lets it go); `check` the last check and its tests; `keepCheck` {results:
/// [{test, left?, right?, hurt?}]} and `deleteCheck` {day}, both answering the page anew. `demo` is a state for a photo round.
///
/// Analysis migration required: no.
enum CoreMovement {
    private struct Shown: Encodable { var detail: MovementShown.Detail; var session: StudioSession }
    private struct Rows: Encodable { var rows: [MovementShown.Row] }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        let today = WallClock.reading(clock.now, timeZone: clock.timeZone).day
        let person = MedalSeries.Person(sex: args["sex"] as? String ?? "", bodyFormulaSex: args["bodyFormulaSex"] as? String ?? "")
        let system: UnitSystem = args["imperial"] as? Bool == true ? .imperial : .metric
        let bad = #"{"error":"args"}"#
        do {
            switch op {
            case "plan.movement.days":
                guard let id = args["id"] as? String, MovementProgrammes.programme(id) != nil, let days = args["days"] as? [Any] else { return bad }
                let chosen = days.compactMap { ($0 as? NSNumber).flatMap { TrainingWeekday(rawValue: $0.intValue) } }
                try await MovementBook.keep(programme: id, on: Set(chosen), store: store, now: clock.now)
            case "plan.movement.keepCheck":
                let given = (args["results"] as? [[String: Any]] ?? []).compactMap { r -> MovementResult? in
                    guard let test = (r["test"] as? String).flatMap(MovementTest.init(rawValue:)) else { return nil }
                    return MovementResult(test: test, left: (r["left"] as? NSNumber)?.doubleValue, right: (r["right"] as? NSNumber)?.doubleValue,
                                          hurt: r["hurt"] as? Bool ?? false)
                }
                guard try await MovementBook.keep(MovementCheck(day: today, results: given), store: store, now: clock.now) else { return bad }
            case "plan.movement.deleteCheck":
                guard let day = args["day"] as? String else { return bad }
                try await MovementBook.delete(day: day, store: store)
            default: break
            }
        } catch { return #"{"error":"write"}"# }
        let demo = MovementShown.demo(args["demo"] as? String, today: today)
        let stored = demo == nil ? await MovementBook.read(store) : demo
        guard let book = stored else { return #"{"error":"read"}"# }
        switch op {
        case "plan.movement.page": return CoreRead.json(MovementShown.page(book, today: today, person: person))
        case "plan.movement.today": return CoreRead.json(Rows(rows: MovementShown.today(book, today: today)))
        case "plan.movement.detail", "plan.movement.days":
            guard let p = (args["id"] as? String).flatMap(MovementProgrammes.programme) else { return bad }
            let detail = MovementShown.detail(p, week: book.week, weekStart: clock.firstWeekday == 1 ? .sunday : .monday, person: person)
            return CoreRead.json(Shown(detail: detail, session: p.session(weekday: StudioDay.weekday(today) ?? .monday)))
        case "plan.movement.check", "plan.movement.keepCheck", "plan.movement.deleteCheck":
            return CoreRead.json(MovementShown.checkPage(book, today: today, person: person, system: system))
        default: return #"{"error":"unknownOp"}"#
        }
    }
}
