import Foundation

/// Whether last night is missing from the store (messages page plan, B1). Pure: the caller hands in the sleep blocks
/// of the last two weeks and the wearer's usual wake time (`SleepWindow.wakeMinute`), and gets back what the page
/// should say, if anything.
///
/// - Two hours after the usual wake time with no main night ending since a little after midnight, the night is
///   missing: one urgent message for the day, while the night may still be on the strap and can be handed over.
/// - When the night before was missing too, it is not one lost night but a strap that is not being worn: one quieter
///   message for the whole gap, not one every morning.
/// - Nothing when the store has had no night for two weeks (the strap is put away, or there never was one): the page
///   has nothing useful to say then.
public enum MissingNightRule {
    public enum Finding: Equatable, Sendable {
        /// Last night alone is missing.
        case nightMissing
        /// Several nights in a row are missing; `lastNightEnd` names the gap, `nights` how many wake times passed.
        case notWorn(lastNightEnd: Int, nights: Int)
    }

    /// A sleep block this long counts as a night; a nap does not.
    public static let mainNightSeconds = 3 * 3600
    /// How long after the usual wake time the night may still be on its way from the strap.
    public static let graceAfterWake = 2 * 3600
    /// A night that ends this long before the usual wake time or later belongs to last night.
    public static let lastNightReach = 6 * 3600
    /// Beyond this, silence: nobody is wearing the strap.
    public static let lookback = 14 * 86_400

    public static func evaluate(nights: [(start: Int, end: Int)], now: Int, wakeMinute: Int,
                                calendar: Calendar = .current) -> Finding? {
        let ends = nights.filter { $0.end - $0.start >= mainNightSeconds && $0.end <= now }.map(\.end)
        guard let latest = ends.max(), now - latest <= lookback else { return nil }
        let midnight = Int(calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(now))).timeIntervalSince1970)
        let wake = midnight + max(0, min(wakeMinute, 24 * 60 - 1)) * 60
        guard now >= wake + graceAfterWake else { return nil }
        let reach = wake - lastNightReach
        guard latest < reach else { return nil }
        let nights = (reach - latest) / 86_400 + 1
        return nights == 1 ? .nightMissing : .notWorn(lastNightEnd: latest, nights: nights)
    }
}
