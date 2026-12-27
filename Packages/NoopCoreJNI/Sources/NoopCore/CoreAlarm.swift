import Foundation
import StrandAnalytics

/// The strap alarm that follows the phone's own alarm (`PhoneAlarmFollow`), for Android. Kotlin reads the system's
/// next alarm (`AlarmManager.getNextAlarmClock`) and the stored settings; every decision is made here, by the
/// resolver the iPhone calls. Also the one wake schedule out of the two Android once kept (`SharedWakeTimes`). Needs no store. Analysis migration required: no.
enum CoreAlarm {
    static func run(_ op: String, _ args: [String: Any]) -> String? {
        func int(_ k: String) -> Int? { (args[k] as? NSNumber)?.intValue }
        let now = int("now") ?? Int(Date().timeIntervalSince1970)
        switch op {
        case "alarm.follow.plan":
            // The strap alarm's next buzz and where its time came from; `fireEpoch` absent when nothing buzzes.
            let plan = PhoneAlarmFollow.plan(enabled: args["enabled"] as? Bool ?? false,
                                             followsPhone: args["followsPhone"] as? Bool ?? false,
                                             phoneAlarmEpoch: int("phoneAlarmEpoch"),
                                             scheduleEpoch: int("scheduleEpoch"), now: now)
            return CoreRead.json(plan)
        case "alarm.follow.remember":
            // The phone alarm to keep after the system named its next alarm; `epoch` absent when there is none.
            struct Wire: Encodable { let epoch: Int? }
            return CoreRead.json(Wire(epoch: PhoneAlarmFollow.remember(
                systemNextEpoch: int("systemNextEpoch"), systemNextIsOwn: args["systemNextIsOwn"] as? Bool ?? false,
                remembered: int("remembered"), now: now)))
        case "alarm.schedule.joined":
            // The two stored wake schedules as the one the Alarms page asks for (`SharedWakeTimes.joined`).
            func flag(_ k: String) -> Bool { args[k] as? Bool ?? false }
            func days(_ k: String) -> Set<Int> { Set((args[k] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }) }
            func times(_ minutes: String, _ overrides: String) -> SharedWakeTimes.Times {
                var own: [Int: Int] = [:]
                for (day, minute) in args[overrides] as? [String: Any] ?? [:] {
                    if let day = Int(day), let minute = (minute as? NSNumber)?.intValue { own[day] = minute }
                }
                return SharedWakeTimes.Times(minutes: int(minutes) ?? 420, overrides: own)
            }
            let result = SharedWakeTimes.joined(.init(
                phone: times("phoneMinutes", "phoneOverrides"), phoneOn: flag("phoneOn"), phoneSet: flag("phoneSet"),
                phoneDays: days("phoneDays"), strap: times("strapMinutes", "strapOverrides"), strapOn: flag("strapOn"),
                strapSet: flag("strapSet"), strapDays: days("strapDays"), strapFollowsPhone: flag("strapFollowsPhone"),
                buzzWithPhone: flag("buzzWithPhone")))
            struct Wire: Encodable {
                let times: SharedWakeTimes.Times
                let strapOn, strapFollowsPhone, buzzWithPhone, strapKeepsOwn: Bool
                let strapDays: [Int]
            }
            let alarms = result.alarms
            return CoreRead.json(Wire(times: alarms.phone, strapOn: alarms.strapOn, strapFollowsPhone: alarms.strapFollowsPhone,
                                      buzzWithPhone: alarms.buzzWithPhone, strapKeepsOwn: result.strapKeepsOwn,
                                      strapDays: alarms.strapDays.sorted()))
        default:
            return nil
        }
    }
}
