import Foundation
import WhoopStore

/// The Food page's figures that read more than the shown day: its note, the week's and the month's, eight weeks of
/// week notes and the badges. Worked out in one go from one read of the log, away from the main thread, by the same
/// function on both phones.
public struct FoodPageNotes: Sendable {
    public static let trendWeeks = 8

    public var day: Result<FoodQuality.Note, FoodQuality.MissingError>
    public var week: FoodQuality.Note?
    public var month: FoodQuality.Note?
    /// Week notes of the last eight weeks ending on the shown weekday, oldest first; weeks without a note are left out.
    public var trend: [FoodQuality.Note]
    /// Energy of the finished logged days in the week ending on the shown day.
    public var finishedWeekKcal: [Double]
    public var badges: FoodBadges.Summary

    /// `usualFallbackKcal`, the calorie goal, stands in while fewer than three days are logged.
    public static func read(_ entries: [FoodLogEntry], day: String, facts: [String: FoodScore.FoodFacts], male: Bool?,
                            options: FoodScore.Options, usualFallbackKcal: Double?, today: String,
                            calendar: Calendar = .current) async -> FoodPageNotes {
        let log = FoodDayIndex(entries)
        func week(endingOn last: String) -> FoodQuality.Note? {
            log.period(span: FoodQuality.weekSpan, lastDay: last, facts: facts, male: male, options: options, today: today,
                       calendar: calendar)
        }
        let first = FoodQuality.shifted(day, by: -(FoodQuality.weekSpan - 1), calendar: calendar)
        let shownWeek = first.map { log.entries(from: $0, to: day) } ?? []
        return FoodPageNotes(
            day: log.day(day, facts: facts, male: male, options: options,
                         usualKcal: log.usualKcal(before: day) ?? usualFallbackKcal, today: today, calendar: calendar),
            week: week(endingOn: day),
            month: log.period(span: FoodQuality.monthSpan, lastDay: day, facts: facts, male: male, options: options,
                              today: today, calendar: calendar),
            trend: (0..<trendWeeks).reversed().compactMap { back in
                FoodQuality.shifted(day, by: -FoodQuality.weekSpan * back, calendar: calendar).flatMap(week(endingOn:))
            },
            finishedWeekKcal: Dictionary(grouping: shownWeek.filter { $0.day < today }, by: \.day).values.map {
                $0.reduce(0) { $0 + ($1.totals["energy_kcal"] ?? 0) }
            },
            badges: FoodBadges.summary(log: log, facts: facts, male: male, options: options,
                                       usualFallbackKcal: usualFallbackKcal, today: today))
    }
}
