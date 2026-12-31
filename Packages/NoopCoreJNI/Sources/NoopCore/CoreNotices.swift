import Foundation
import StrandAnalytics
import StrandCore

/// When a suggestion of the app comes on Android (`NoticePlan.place`): the distance to the other suggestions and the end
/// of the quiet hours, as on the iPhone. Android keeps no limited number of planned notifications, so it gives no places
/// away. Kotlin keeps the times between two questions and plans the notification. Analysis migration required: no.
enum CoreNotices {
    /// `id` of the notification, `at` when it is wanted and `now` in epoch seconds, `placed` the other suggestions' times
    /// by identifier. `quietStart` and `quietEnd` are the window the wearer's notices keep, in minutes of the day
    /// (`wrist.quiet`), absent while quiet hours are off.
    static func place(_ args: [String: Any]) -> String {
        func int(_ k: String) -> Int? { (args[k] as? NSNumber)?.intValue }
        guard let id = args["id"] as? String, let at = int("at") else { return #"{"error":"args"}"# }
        let now = int("now") ?? Int(Date().timeIntervalSince1970)
        var placed: [String: Int] = [:]
        for (key, value) in args["placed"] as? [String: Any] ?? [:] {
            if let time = (value as? NSNumber)?.intValue { placed[key] = time }
        }
        let start = int("quietStart"), end = int("quietEnd")
        // Already the resolved window, so it is read as set times: no lead is added a second time.
        let quiet = QuietHours.Settings(enabled: start != nil && end != nil, times: .custom,
                                        startMinute: start ?? QuietHours.defaultStartMinute,
                                        endMinute: end ?? QuietHours.defaultEndMinute)
        let calendar = CoreRhythm.localCalendar(args)
        let placing = NoticePlan.place(id, at: at, now: now, placed: placed) { time in
            QuietHours.alertQuietEnd(at: time, settings: quiet, sleep: .standard, calendar: calendar)
        }
        struct Wire: Encodable { let at: Int; let placed: [String: Int] }
        return CoreRead.json(Wire(at: placing.at, placed: placing.placed))
    }
}
