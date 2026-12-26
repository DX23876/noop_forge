import Foundation

/// Date words and day keys through formatters that are built once. A `DateFormatter` is costly to build and a list
/// of days asks for one per label, on every redraw. The formatters are kept by what shapes their output: the
/// language, the time zone and the pattern, so a changed language or a journey asks for another one.
public enum CachedDateText {
    private struct Key: Hashable {
        let locale: Locale
        let zone: TimeZone
        let pattern: String
        let isTemplate: Bool
    }

    /// The lock is held while a formatter works, so no two threads ever use one at the same time.
    private final class Shelf: @unchecked Sendable {
        private let lock = NSLock()
        private var formatters: [Key: DateFormatter] = [:]

        func use<T>(_ key: Key, _ work: (DateFormatter) -> T) -> T {
            lock.lock()
            defer { lock.unlock() }
            if let known = formatters[key] { return work(known) }
            let f = DateFormatter()
            f.locale = key.locale
            f.timeZone = key.zone
            if key.isTemplate {
                f.setLocalizedDateFormatFromTemplate(key.pattern)
            } else {
                f.calendar = Calendar(identifier: .gregorian)
                f.dateFormat = key.pattern
            }
            formatters[key] = f
            return work(f)
        }
    }

    private static let shelf = Shelf()
    private static let fixed = Locale(identifier: "en_US_POSIX")

    /// `date` in the fields `template` names ("dMMM"), ordered and worded as `locale` does.
    public static func string(_ date: Date, template: String, locale: Locale, timeZone: TimeZone = .current) -> String {
        shelf.use(Key(locale: locale, zone: timeZone, pattern: template, isTemplate: true)) { $0.string(from: date) }
    }

    /// The start of a stored day ("yyyy-MM-dd") in `timeZone`.
    public static func day(_ key: String, timeZone: TimeZone = .current) -> Date? {
        shelf.use(Key(locale: fixed, zone: timeZone, pattern: "yyyy-MM-dd", isTemplate: false)) { $0.date(from: key) }
    }
}
