import Foundation
import StrandAnalytics

/// Where a page's value lies against the wearer's own usual, for every page on both phones.
///
/// Usual is what the last `days` calendar days show, counted back from the day the value is from, so a pause leaves fewer
/// readings and never reaches further back. A value that only its whole day decides (steps, Effort, energy) is not judged
/// while its day runs, and the running day is no part of the range either: 600 steps at eight in the morning are not
/// "below your usual", they are what there is so far.
public enum UsualRange {
    /// Four weeks, today included.
    public static let days = 28

    public enum Place: Equatable, Sendable {
        case judged(MetricDetailTrend.RangeVerdict, ClosedRange<Double>)
        /// The day still runs. The range is a finished day's, where there are enough of them.
        case running(ClosedRange<Double>?)
        /// Too few readings for a range of one's own.
        case missing(MissingValue)
    }

    /// Whether a stored daily value grows, or keeps moving with the waking hours, until its day is over. A night's
    /// length, a score of the night and a measurement stand once they are there.
    public static func needsWholeDay(_ key: String) -> Bool {
        switch key {
        case "steps", "steps_est", "strain", "active_kcal", "basal_kcal", "total_kcal", "energy", "energy_kcal",
             "energy_total", "avg_hr", "max_hr", "hr_zones13_min", "hr_zones45_min", "hr_zones_all_min", "strength_min",
             "calories_in", "protein_g", "carbs_g", "fat_g": return true
        default: return false
        }
    }

    /// `readings` in any order; `day` is the day `latest` is from, the newest reading's where it is nil. `band` is the
    /// trusted range a page draws where it has one, which then decides alone. Nil where nothing can be said, which is
    /// a window without any spread.
    public static func place(latest: Double, on day: String? = nil, readings: [(day: String, value: Double)], key: String,
                             today: String, band: ClosedRange<Double>? = nil) -> Place? {
        let runs = needsWholeDay(key)
        let last = day ?? readings.map(\.day).max() ?? today
        let isRunning = runs && last >= today
        let from = JournalDayProgress.shift(last, by: 1 - days) ?? ""
        let window = readings.filter { $0.day >= from && $0.day <= last && !(runs && $0.day >= today) && $0.value.isFinite }.map(\.value)
        if band == nil, let missing = MissingValue.resolve(.days(have: window.count, need: MetricDetailTrend.verdictDays)) {
            return .missing(missing)
        }
        let range = band ?? MetricDetailTrend.usualSpread(window)
        if isRunning { return .running(range) }
        guard let range else { return nil }
        return .judged(MetricDetailTrend.verdict(latest, against: range), range)
    }
}
