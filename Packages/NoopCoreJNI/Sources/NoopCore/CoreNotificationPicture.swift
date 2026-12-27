import Foundation
import StrandCore
import WhoopStore

/// The small picture beside a notification, on Android, over the shared `NotificationPicture`: `picture.night {voice, privacyLock,
/// weekNotifies}` right before a morning voice posts, `picture.week {privacyLock}` right before the weekly review posts, `picture.shown` when
/// it went out. Without a picture the answer says why in `nothing`, and the notification goes out with its words alone.
@MainActor
enum CoreNotificationPicture {
    struct Row: Encodable { var phase: String, row: Int }
    struct Wire: Encodable {
        var night: NotificationPicture.Night?, week: NotificationPicture.Week?
        var rows: [Row]?
        var nothing: String?
        /// For a screen reader; with the privacy lock on the words of the notification itself.
        var text: String?
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let clock = CoreClock(args)
        // A phone that does not say so gets the careful answer.
        let lock = args["privacyLock"] as? Bool ?? true
        do {
            switch op {
            case "picture.night":
                guard let voice = (args["voice"] as? String).flatMap(NotificationVoice.init(rawValue:)) else { return #"{"error":"args"}"# }
                switch try await NotificationPicture.morning(for: voice, reader: reader, now: clock.now, calendar: clock.calendar, privacyLock: lock, weekNotifies: args["weekNotifies"] as? Bool ?? false) {
                case .success(let n): return CoreRead.json(Wire(night: n, rows: NotificationPicture.Phase.allCases.map { Row(phase: $0.rawValue, row: $0.row) }, text: CorePhrase.text(NotificationPictureText.night(n))))
                case .failure(let why): return CoreRead.json(Wire(nothing: why.rawValue, text: why == .privacyLock ? CorePhrase.text(NotificationPictureText.lockedNight) : nil))
                }
            case "picture.week":
                switch try await NotificationPicture.week(reader: reader, now: clock.now, calendar: clock.calendar, privacyLock: lock, dismissedDetectedSpans: args["dismissedWorkouts"] as? [String] ?? []) {
                case .success(let w): return CoreRead.json(Wire(week: w, text: CorePhrase.text(NotificationPictureText.week(w))))
                case .failure(let why): return CoreRead.json(Wire(nothing: why.rawValue, text: why == .privacyLock ? CorePhrase.text(NotificationPictureText.lockedWeek) : nil))
                }
            case "picture.shown":
                try await NotificationPicture.markShown(store: store, now: clock.now, timeZone: clock.timeZone)
                return #"{"ok":true}"#
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"read"}"# }
    }
}
