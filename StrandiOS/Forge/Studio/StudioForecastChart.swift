#if os(iOS)
import SwiftUI
import Charts
import StrandDesign
import StrandTraining

// "If you train like this" (ui-brief.md §6): the form curve from the wearer's real past (the core's `forecast.past`)
// into the plan, the past quiet and the planned future in the training colour over a soft area, recovery valleys as
// shaded dips, the event day flagged. The curve continues the
// Training Load screen's own model with its fixed time constants; it is a picture of the planned load against the
// wearer's usual, never a prediction of performance (science.md finding 1), and the page says so in one line.
//
// Analysis migration required: no.

struct StudioForecastChart: View {
    let forecast: StudioForecast
    /// The leading goal's event day, if it has one.
    let eventDay: String?

    private struct Point: Identifiable {
        let id: String
        let date: Date
        let form: Double
        let planned: Bool
    }

    private var points: [Point] {
        forecast.past.compactMap { day in Self.date(day.day).map { Point(id: "p" + day.day, date: $0, form: day.form, planned: false) } }
            // The plan ends at its event: the days after it only show the event's own load and say nothing.
            + forecast.days.filter { day in eventDay.map { day.day <= $0 } ?? true }.compactMap { day in
                Self.date(day.day).map { Point(id: "f" + day.day, date: $0, form: day.form, planned: true) }
            }
    }

    /// The planned curve as a seven-day centred mean: one hard day is a spike of a day, the week is what the wearer
    /// reads. The daily values stay underneath as a faint line, so the race-day rise is still there to see.
    private var trend: [Point] {
        let planned = points.filter(\.planned)
        return planned.indices.map { i in
            let window = planned[max(0, i - 3)...min(planned.count - 1, i + 3)]
            return Point(id: "t" + planned[i].id, date: planned[i].date,
                         form: window.map(\.form).reduce(0, +) / Double(window.count), planned: true)
        }
    }

    private var domain: ClosedRange<Date> {
        let dates = points.map(\.date)
        guard let first = dates.min(), let last = dates.max(), first < last else {
            let now = Date()
            return now...now.addingTimeInterval(86_400)
        }
        return first...last
    }

    var body: some View {
        Chart {
            ForEach(forecast.valleys, id: \.self) { valley in
                if let date = Self.date(valley) {
                    RectangleMark(xStart: .value("Start", date.addingTimeInterval(-2 * 86_400)),
                                  xEnd: .value("End", date.addingTimeInterval(2 * 86_400)))
                        .foregroundStyle(ForgeColor.rest.opacity(ForgeOpacity.wash))
                }
            }
            RuleMark(y: .value("Usual", 0))
                .foregroundStyle(ForgeColor.separator)
                .lineStyle(StrokeStyle(lineWidth: 1))
            ForEach(trend) { point in
                AreaMark(x: .value("Day", point.date), yStart: .value("Usual", 0), yEnd: .value("Form", point.form),
                         series: .value("Part", "trend"))
                    .foregroundStyle(ForgeColor.tabTint(.training).opacity(ForgeOpacity.wash))
                    .interpolationMethod(.monotone)
            }
            ForEach(points) { point in
                LineMark(x: .value("Day", point.date), y: .value("Form", point.form),
                         series: .value("Part", point.planned ? "daily" : "past"))
                    .foregroundStyle(point.planned ? ForgeColor.tabTint(.training).opacity(0.3) : ForgeColor.secondary)
                    .lineStyle(StrokeStyle(lineWidth: point.planned ? 1 : 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            ForEach(trend) { point in
                LineMark(x: .value("Day", point.date), y: .value("Form", point.form), series: .value("Part", "trend"))
                    .foregroundStyle(ForgeColor.tabTint(.training))
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let eventDay, let date = Self.date(eventDay) {
                RuleMark(x: .value("Event", date))
                    .foregroundStyle(ForgeColor.text.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .annotation(position: .top, alignment: .center) {
                        Image(systemName: "flag.fill")
                            .font(.system(.caption2, weight: .bold))
                            .foregroundStyle(ForgeColor.text)
                    }
            }
            if let today = trend.first {
                PointMark(x: .value("Today", today.date), y: .value("Form", today.form))
                    .foregroundStyle(ForgeColor.text)
                    .symbolSize(30)
            }
        }
        .chartXScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0]) { _ in
                AxisValueLabel { Text(String(localized: "Usual")) }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisGridLine().foregroundStyle(ForgeColor.separator.opacity(0.5))
                AxisValueLabel(format: .dateTime.month(.abbreviated))
            }
        }
        .frame(height: 180)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Form curve"))
        .accessibilityValue(summary)
    }

    /// One sentence for VoiceOver: how form stands on the event day (or at the end) against the usual.
    private var summary: String {
        let target = eventDay.flatMap { day in forecast.days.first { $0.day == day } } ?? forecast.days.last
        guard let target else { return "" }
        let word = target.form > 5 ? String(localized: "fresher than usual")
            : target.form < -5 ? String(localized: "more tired than usual") : String(localized: "about as usual")
        let valleys = forecast.valleys.count
        return String(localized: "On the last day: \(word). \(valleys) recovery valleys on the way.")
    }

    static func date(_ day: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: day)
    }
}
#endif
