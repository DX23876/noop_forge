import Foundation
import WhoopStore

/// The food log arranged by day once, for everything that asks for many windows of it: the page's notes, the
/// eight-week trend and the badges, which look at every logged day. Reading each window out of the whole log made the
/// badges cost the square of its length, after every saved meal.
///
/// Its answers are those of `FoodQuality`'s functions over the plain log, entry for entry in the log's own order, so
/// no figure depends on which of the two a screen used.
public struct FoodDayIndex: Sendable {
    public let entries: [FoodLogEntry]
    /// The logged days, oldest first.
    public let days: [String]
    /// Positions in `entries` per day of `days`, ascending.
    private let positions: [[Int]]
    /// Energy per day of `days`.
    private let kcal: [Double]

    public init(_ entries: [FoodLogEntry]) {
        self.entries = entries
        var byDay: [String: [Int]] = [:]
        for (index, entry) in entries.enumerated() { byDay[entry.day, default: []].append(index) }
        days = byDay.keys.sorted()
        positions = days.map { byDay[$0]! }
        kcal = positions.map { $0.reduce(0) { $0 + (entries[$1].totals["energy_kcal"] ?? 0) } }
    }

    /// The first position in `days` not before `day`.
    private func lowerBound(_ day: String) -> Int {
        var low = 0, high = days.count
        while low < high {
            let mid = (low + high) / 2
            if days[mid] < day { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// The entries on days in [first, last], in the log's order.
    public func entries(from first: String, to last: String) -> [FoodLogEntry] {
        var found: [Int] = []
        var index = lowerBound(first)
        while index < days.count, days[index] <= last {
            found += positions[index]
            index += 1
        }
        // An entry keeps the day it was written under, so two neighbouring days can overlap in time.
        return found.sorted().map { entries[$0] }
    }

    /// `FoodQuality.usualKcal(entries:before:)`.
    public func usualKcal(before day: String) -> Double? {
        let end = lowerBound(day)
        let recent = kcal[max(0, end - FoodQuality.usualDays)..<end]
        guard recent.count >= FoodQuality.usualMinimumDays else { return nil }
        let sorted = recent.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    /// `FoodQuality.day` over the seven days it reads.
    public func day(_ day: String, facts: [String: FoodScore.FoodFacts] = [:], male: Bool?,
                    options: FoodScore.Options = .init(), usualKcal: Double?, today: String,
                    calendar: Calendar = .current) -> Result<FoodQuality.Note, FoodQuality.MissingError> {
        let first = FoodQuality.shifted(day, by: -(FoodQuality.weekSpan - 1), calendar: calendar) ?? day
        return FoodQuality.day(day, entries: entries(from: first, to: day), facts: facts, male: male, options: options,
                               usualKcal: usualKcal, today: today, calendar: calendar)
    }

    /// `FoodQuality.period` over the days it reads.
    public func period(span: Int, lastDay: String, facts: [String: FoodScore.FoodFacts] = [:], male: Bool?,
                       options: FoodScore.Options = .init(), today: String,
                       calendar: Calendar = .current) -> FoodQuality.Note? {
        guard let first = FoodQuality.shifted(lastDay, by: -(span - 1), calendar: calendar) else { return nil }
        return FoodQuality.period(span: span, lastDay: lastDay, entries: entries(from: first, to: lastDay), facts: facts,
                                  male: male, options: options, today: today, calendar: calendar)
    }
}
