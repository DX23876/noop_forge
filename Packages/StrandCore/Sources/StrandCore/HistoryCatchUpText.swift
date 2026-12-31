// i18n: data (catalogue phrases; the translations come with the next round of texts)
import Foundation

/// The words for a longer backlog on its way. One place, so Today, the devices page, the Live Activity and Android's
/// notification cannot state different things about one download.
public enum HistoryCatchUpText {
    /// "40 % loaded". nil without a trustworthy figure: the page then says only that it is syncing.
    public static func progress(_ r: HistoryCatchUp.Readout) -> CatalogPhrase? {
        r.percent.map { CatalogPhrase("catchUp.progress", "%lld %% loaded", [.int($0)]) }
    }

    /// `moment` is the time as the page writes it, "3:10 AM" or "Mon 3:10 AM".
    public static func reached(_ moment: String) -> CatalogPhrase {
        CatalogPhrase("catchUp.reached", "Loaded up to %@", [.text(moment)])
    }

    public static func remaining(_ r: HistoryCatchUp.Readout) -> CatalogPhrase? {
        guard let minutes = r.minutesLeft else { return nil }
        if minutes >= 120 { return CatalogPhrase("catchUp.hours", "About %lld hours to go", [.int(minutes / 60)]) }
        return CatalogPhrase("catchUp.minutes", "About %lld minutes to go", [.int(minutes)])
    }

    /// How a moment has to be written so that it cannot be taken for another day's.
    public enum Style: Equatable, Sendable { case time, weekday, date }

    public static func style(_ unix: Int, now: Date, calendar: Calendar = .current) -> Style {
        let then = Date(timeIntervalSince1970: TimeInterval(unix))
        if calendar.isDate(then, inSameDayAs: now) { return .time }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: then), to: calendar.startOfDay(for: now)).day ?? 0
        return (1...6).contains(days) ? .weekday : .date
    }
}
