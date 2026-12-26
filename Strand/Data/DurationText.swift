import Foundation

/// A length of time, written the same way on every page of the app and in the core that Android reads.
///
/// `words` is the form for people: "45 min", "7 h", "7 h 21 min". `clock` ("7:21") is only for charts, where a column
/// or an axis has no room for words. Until 2026-12 four spellings stood beside each other, so one night read
/// "7:21 h" in the head of the Sleep page and "7h 21m" three cards further down.
enum DurationText {
    static func words(_ minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return String(localized: "\(m) min") }
        return m % 60 == 0 ? String(localized: "\(m / 60) h") : String(localized: "\(m / 60) h \(m % 60) min")
    }

    /// Rounded to whole minutes; a dash for a length that is not a number.
    static func words(_ minutes: Double) -> String {
        guard minutes.isFinite else { return "–" }
        return words(Int(minutes.rounded()))
    }

    /// "7:21", for the inside of a chart.
    static func clock(_ minutes: Double) -> String {
        guard minutes.isFinite else { return "–" }
        let m = max(0, Int(minutes.rounded()))
        return "\(m / 60):\(m % 60 < 10 ? "0" : "")\(m % 60)"
    }
}
