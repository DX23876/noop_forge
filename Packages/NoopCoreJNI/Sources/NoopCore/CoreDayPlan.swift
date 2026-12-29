import Foundation
import StrandCore
import WhoopStore

/// What the wearer plans for a day, on Android: every `dayplan.*` operation over the shared `DayPlan`. A refusal answers
/// `{"error": "<DayPlan.Refusal>"}`. Args every operation takes: `now` (unix seconds) and `timeZone` (IANA id).
enum CoreDayPlan {
    struct Saved: Encodable { var ok = true; var id: String }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        let today = WallClock.reading(clock.now, timeZone: clock.timeZone).day
        func string(_ key: String) -> String? { args[key] as? String }
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        func on(_ key: String) -> Bool { (args[key] as? NSNumber)?.boolValue ?? false }
        do {
            switch op {
            case "dayplan.get":
                guard let id = string("id") else { return #"{"error":"args"}"# }
                guard let plan = try await store.dayPlan(id: id) else { throw DayPlan.Refusal.notFound }
                return CoreRead.json(plan)
            case "dayplan.upcoming":
                return CoreRead.json(try await DayPlan.upcoming(after: string("today") ?? today, store: store, timeZone: clock.timeZone))
            case "dayplan.reminders":
                // `after`: everything up to here was said already.
                return CoreRead.json(try await DayPlan.reminders(after: int("after") ?? clock.now, now: clock.now, store: store, timeZone: clock.timeZone))
            case "dayplan.save":
                // With `id` the plan is changed from `from` on; without, a new one.
                guard let title = string("title"), let day = string("day"), let minute = int("minute") else { return #"{"error":"args"}"# }
                let entry = DayPlan.Entry(title: title, day: day, minute: minute, durationMin: int("durationMin"),
                                          weekdays: (args["weekdays"] as? [NSNumber])?.map(\.intValue) ?? [], endDay: string("endDay"), remindBefore: int("remindBefore"))
                return CoreRead.json(Saved(id: try await DayPlan.save(entry, id: string("id"), from: string("from"), store: store, now: clock.now).id))
            case "dayplan.done":
                guard let id = string("id"), let day = string("day") else { return #"{"error":"args"}"# }
                try await DayPlan.setDone(on("done"), planId: id, day: day, store: store, now: clock.now)
                return CoreRead.json(["ok": true])
            case "dayplan.remove":
                guard let id = string("id"), let day = string("day") else { return #"{"error":"args"}"# }
                try await DayPlan.remove(planId: id, day: day, onlyThisDay: on("onlyThisDay"), store: store, now: clock.now)
                return CoreRead.json(["ok": true])
            default: return #"{"error":"unknown"}"#
            }
        } catch let refusal as DayPlan.Refusal {
            return CoreRead.json(["error": refusal.rawValue])
        } catch {
            return #"{"error":"store"}"#
        }
    }
}
