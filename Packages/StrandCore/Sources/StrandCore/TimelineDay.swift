import Foundation

/// The Deep Timeline uses local day boundaries. Its caller selects the initial logical day.
public enum TimelineDay {
    public static func start(_ date: Date, offset: Int, calendar: Calendar = .current) -> Date {
        let target = calendar.date(byAdding: .day, value: offset, to: date) ?? date
        return calendar.startOfDay(for: target)
    }
}
