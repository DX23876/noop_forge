// i18n: data
import Foundation
import StrandAnalytics
import WhoopStore

/// The words for the next period and for the question before a reminder of fertile days, and where the answer to that
/// question is kept. The rules are `CyclePhaseEngine.forecast` and `FertileReminderRule`.
public enum CycleForecastText {
    /// The line for `forecast`. The two days are written by the caller in the app's date format.
    public static func line(_ forecast: CyclePhaseEngine.Forecast, day: (String) -> String) -> CatalogPhrase {
        switch forecast {
        case .learning:
            return CatalogPhrase("cycle.forecast.learning", "Log the start of two periods in a row to see when the next one is likely.")
        case .expected(let w):
            return CatalogPhrase("cycle.forecast.expected", "Next period likely between %@ and %@",
                                 [.text(day(w.earliestDay)), .text(day(w.latestDay))])
        case .late(let days, _, let maybeNotLogged):
            return maybeNotLogged
                ? CatalogPhrase("cycle.forecast.maybeNotLogged", "Late by %lld days. If it already came, add the day.", [.int(days)])
                : CatalogPhrase("cycle.forecast.late", "Late by %lld days", [.int(days)])
        case .paused(let spread):
            return CatalogPhrase("cycle.forecast.paused",
                                 "No prediction for now: your last cycles were up to %lld days apart in length.", [.int(spread)])
        }
    }

    /// The question before the first reminder of fertile days.
    public static let confirmTitle = CatalogPhrase("cycle.fertile.confirm.title", "Not for contraception")
    public static let confirmBody = CatalogPhrase(
        "cycle.fertile.confirm.body", "These days are a rough estimate and can be wrong. They do not protect against pregnancy.")
    public static let confirmButton = CatalogPhrase("cycle.fertile.confirm.button", "I do not use this for contraception")
}

/// The wearer's confirmation that the reminder of fertile days is not for contraception. Kept in the store
/// (`coreSetting`), so both phones and a backup share it.
public enum FertileReminderConsent {
    static let key = "cycle.fertileReminder.notForContraceptionAt"

    /// When it was confirmed, unix seconds; nil while it was not.
    public static func confirmedAt(store: WhoopStore) async -> Int? {
        ((try? await store.coreSetting(key)) ?? nil).flatMap { $0 > 0 ? Int($0) : nil }
    }

    /// Records the confirmation, or takes it back.
    public static func set(_ confirmed: Bool, store: WhoopStore, now: Int) async throws {
        try await store.setCoreSetting(key, confirmed ? Double(now) : 0)
    }
}
