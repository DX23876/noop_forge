import Foundation

/// The spans of the load chart on Strength and Cardio.
public enum LoadHistorySpan: String, CaseIterable, Identifiable, Sendable {
    case week, fourWeeks, twelveWeeks
    public var id: String { rawValue }
}

/// The bars a load chart draws, worked out without a screen so the windows can be tested and both phones draw the same.
public enum LoadHistoryBuckets {
    public struct Bar: Identifiable, Equatable, Sendable, Encodable {
        /// First day the bar covers.
        public let start: String
        /// Known load in the bar; nil for a day that has not happened yet.
        public let value: Double?
        /// Part of the bar is training the data could not price, so the value is a lower bound.
        public let containsUnknown: Bool
        /// The day or week the screen is reading.
        public let isSelected: Bool
        public var id: String { start }

        public init(start: String, value: Double?, containsUnknown: Bool, isSelected: Bool) {
            self.start = start
            self.value = value
            self.containsUnknown = containsUnknown
            self.isSelected = isSelected
        }
    }

    /// `.week`: the seven days of the week containing `readingDay`. The other spans: whole Monday weeks,
    /// ending with that week, summed through `readingDay` for the week still running.
    public static func bars(byDay: [String: Double], unknownDays: Set<String>, span: LoadHistorySpan,
                            readingDay: String) -> [Bar] {
        guard let monday = WeeklyDigestEngine.mondayOfWeek(containing: readingDay) else { return [] }
        switch span {
        case .week:
            return (0..<7).map { (offset: Int) -> Bar in
                let day = WeeklyDigestEngine.addDays(monday, offset)
                return Bar(start: day, value: day > readingDay ? nil : (byDay[day] ?? 0),
                           containsUnknown: unknownDays.contains(day), isSelected: day == readingDay)
            }
        case .fourWeeks, .twelveWeeks:
            let weeks = span == .fourWeeks ? 4 : 12
            return (0..<weeks).map { (index: Int) -> Bar in
                let start = WeeklyDigestEngine.addDays(monday, -7 * (weeks - 1 - index))
                var total = 0.0
                var unknown = false
                for offset in 0..<7 {
                    let day = WeeklyDigestEngine.addDays(start, offset)
                    guard day <= readingDay else { break }
                    total += byDay[day] ?? 0
                    unknown = unknown || unknownDays.contains(day)
                }
                return Bar(start: start, value: total, containsUnknown: unknown, isSelected: index == weeks - 1)
            }
        }
    }
}
