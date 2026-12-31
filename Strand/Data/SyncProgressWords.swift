import Foundation
import StrandCore

/// What a longer strap sync says about itself, in the app's language: "40 % loaded", "Loaded up to 3:10 AM" and "About
/// 25 minutes to go". Both apps and every place that shows a sync read it here (Android through `strap.catchUp`),
/// so two of them cannot state different things about one download.
///
/// Analysis migration required: no. Words only.
struct SyncProgressWords: Codable, Equatable {
    /// 0 to 99, nil while nothing trustworthy says how far it is.
    let percent: Int?
    /// How far, or that it is syncing when there is no figure.
    let status: String
    let reached: String?
    let remaining: String?
    /// The second line: what is known of `reached` and `remaining`.
    let detail: String?
    /// For VoiceOver and TalkBack, where a bare percentage would not say of what.
    let spoken: String

    init(_ r: HistoryCatchUp.Readout, now: Date = Date(), calendar: Calendar = .current) {
        let syncing = String(localized: "Syncing strap history")
        percent = r.percent
        let progress = HistoryCatchUpText.progress(r)?.words
        status = progress ?? syncing
        reached = r.reachedUnix.map { HistoryCatchUpText.reached(Self.moment($0, now: now, calendar: calendar)).words }
        remaining = HistoryCatchUpText.remaining(r)?.words
        let more = [reached, remaining].compactMap { $0 }
        detail = more.isEmpty ? nil : more.joined(separator: " · ")
        let all = [syncing, progress].compactMap { $0 } + more
        spoken = all.joined(separator: ", ")
    }

    /// `line` with the figure behind it, for a row that names the sync itself: "Syncing · 40 % loaded".
    static func line(_ line: String, _ r: HistoryCatchUp.Readout?) -> String {
        guard let progress = r.flatMap(HistoryCatchUpText.progress) else { return line }
        return line + " · " + progress.words
    }

    /// "3:10 AM" today, "Mon 3:10 AM" within the last days, "3 Dec, 3:10 AM" before.
    static func moment(_ unix: Int, now: Date, calendar: Calendar) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(unix))
        let time = AppClock.hourMinute(date)
        let day = DateFormatter()
        day.locale = AppClock.formattingLocale
        day.calendar = calendar
        day.timeZone = calendar.timeZone
        switch HistoryCatchUpText.style(unix, now: now, calendar: calendar) {
        case .time: return time
        case .weekday:
            day.setLocalizedDateFormatFromTemplate("EEE")
            return "\(day.string(from: date)) \(time)"
        case .date:
            day.setLocalizedDateFormatFromTemplate("dMMM")
            return "\(day.string(from: date)), \(time)"
        }
    }
}
