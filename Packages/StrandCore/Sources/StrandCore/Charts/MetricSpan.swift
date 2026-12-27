import Foundation

// Analysis migration required: no. Which days a metric page shows; nothing is computed or stored.

/// The spans every metric page offers, in one order and under one name on both phones. The first four stand on the page;
/// the longer ones lie behind the year.
public enum MetricSpan: String, CaseIterable, Sendable {
    case day, week, fourWeeks, year
    case twoWeeks, threeWeeks, quarter, half, all

    /// The spans of the switch. A value without a curve through the day has no day.
    public static func main(hasDay: Bool) -> [MetricSpan] { hasDay ? [.day, .week, .fourWeeks, .year] : [.week, .fourWeeks, .year] }

    /// What the menu behind the year holds.
    public static let more: [MetricSpan] = [.twoWeeks, .threeWeeks, .quarter, .half, .year, .all]

    /// The button of the switch that is lit while this span shows. Nil for the spans of the menu, whose own label is lit
    /// then: "Year" lit beside "3 months" named two spans for one chart.
    public var lit: MetricSpan? { MetricSpan.main(hasDay: true).contains(self) ? self : nil }

    /// The span's length in days; nil for everything there is.
    public var days: Int? {
        switch self {
        case .day: return 1
        case .week: return 7
        case .twoWeeks: return 14
        case .threeWeeks: return 21
        case .fourWeeks: return 28
        case .quarter: return 90
        case .half: return 180
        case .year: return 365
        case .all: return nil
        }
    }

    /// The days this span covers, `back` whole spans before the one that ends on `last`. Counted in calendar days, so
    /// the hour a clock change adds or takes never moves a day, and the end of a month or a year is no border.
    /// Nil for `.all`, which has no time before it.
    public func window(endingOn last: Date, back: Int = 0, calendar: Calendar = .current) -> ClosedRange<Date>? {
        guard let days, back >= 0 else { return nil }
        let end = calendar.startOfDay(for: last)
        guard let to = calendar.date(byAdding: .day, value: -days * back, to: end),
              let from = calendar.date(byAdding: .day, value: 1 - days, to: to) else { return nil }
        return calendar.startOfDay(for: from)...calendar.startOfDay(for: to)
    }

    /// Whether there is anything before the window `back`: a reading older than its first day.
    public func hasEarlier(oldest: Date?, endingOn last: Date, back: Int, calendar: Calendar = .current) -> Bool {
        guard let oldest, let window = window(endingOn: last, back: back, calendar: calendar) else { return false }
        return calendar.startOfDay(for: oldest) < window.lowerBound
    }

    /// The page a finished sideways drag of `dx`, `dy` points asks for: to the right the time before, to the left the
    /// time after. Nil when it was no page turn.
    public static func back(_ back: Int, dx: Double, dy: Double, hasEarlier: Bool) -> Int? {
        guard abs(dx) >= 50, abs(dx) >= abs(dy) * 1.5 else { return nil }
        if dx > 0 { return hasEarlier ? back + 1 : nil }
        return back > 0 ? back - 1 : nil
    }
}
