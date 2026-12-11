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
    /// The chart's height; the forecast page gives it more room than the builder's review card.
    var height: CGFloat = 180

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
    /// reads. Before an event the daily values stay underneath as a faint line, so the race-day rise is still there.
    private var trend: [Point] {
        let planned = points.filter(\.planned)
        return planned.indices.map { i in
            let window = planned[max(0, i - 3)...min(planned.count - 1, i + 3)]
            return Point(id: "t" + planned[i].id, date: planned[i].date,
                         form: window.map(\.form).reduce(0, +) / Double(window.count), planned: true)
        }
    }

    /// The lines drawn under the trend: the past, and the daily values only in the three weeks before an event, where
    /// the taper's rise is the point. Elsewhere a weekly sport of ninety minutes swings the daily value so far that the
    /// faint line drowned the trend and stretched the scale (S23).
    private var drawn: [Point] {
        let past = pastShown
        guard let eventDay, let event = Self.date(eventDay) else { return past }
        let from = event.addingTimeInterval(-21 * 86_400)
        return past + points.filter { $0.planned && $0.date >= from }
    }

    /// The past only once it covers a week: a day or two of it drew a lone vertical stroke at the chart's start that
    /// read as a glitch, not as history.
    private var pastShown: [Point] {
        let past = points.filter { !$0.planned }
        guard let first = past.first?.date, let last = past.last?.date,
              last.timeIntervalSince(first) >= 6 * 86_400 else { return [] }
        return past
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
                    .foregroundStyle(LinearGradient(colors: [ForgeColor.charge.opacity(0.38),
                                                             ForgeColor.charge.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
            }
            ForEach(drawn) { point in
                LineMark(x: .value("Day", point.date), y: .value("Form", point.form),
                         series: .value("Part", point.planned ? "daily" : "past"))
                    .foregroundStyle(point.planned ? ForgeColor.charge.opacity(0.3) : ForgeColor.secondary)
                    .lineStyle(StrokeStyle(lineWidth: point.planned ? 1 : 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            ForEach(trend) { point in
                LineMark(x: .value("Day", point.date), y: .value("Form", point.form), series: .value("Part", "trend"))
                    .foregroundStyle(ForgeColor.charge)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let eventDay, let date = Self.date(eventDay) {
                RuleMark(x: .value("Event", date))
                    .foregroundStyle(ForgeColor.text.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .annotation(position: .top, alignment: .trailing, spacing: 4) {
                        HStack(spacing: 4) {
                            if let word = eventWord {
                                Text(word).font(.system(.caption2, design: .rounded, weight: .semibold))
                            }
                            Image(systemName: "flag.fill").font(.system(.caption2, weight: .bold))
                        }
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
        // The zones are named on the axis beside the chart: the line is the usual, above it fresher, below more
        // tired. A zone the plan never reaches gets no name, so no word stands where nothing is drawn.
        .chartYAxis {
            AxisMarks(position: .leading, values: zoneMarks) { value in
                AxisValueLabel {
                    if let y = value.as(Double.self) {
                        Text(y > 0 ? String(localized: "\u{2191} Fresh") : y < 0 ? String(localized: "\u{2193} Tired")
                                                                 : String(localized: "Normal"))
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(ForgeColor.secondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisGridLine().foregroundStyle(ForgeColor.separator.opacity(0.5))
                AxisValueLabel(format: .dateTime.month(.abbreviated))
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Form curve"))
        .accessibilityValue(summary)
    }

    /// Where the zone names sit: the usual line, and a point well inside each zone the curve enters.
    private var zoneMarks: [Double] {
        let forms = (drawn + trend).map(\.form)
        var marks = [0.0]
        if let top = forms.max(), top > 8 { marks.append(top * 0.7) }
        if let bottom = forms.min(), bottom < -8 { marks.append(bottom * 0.7) }
        return marks
    }

    private enum Standing { case fresher, usual, tired }

    /// The day the chart judges (the event, else the last planned day) and how it stands against the usual: the
    /// one reading behind both the word at the flag and the VoiceOver sentence.
    private var standing: Standing? {
        let target = eventDay.flatMap { day in forecast.days.first { $0.day == day } } ?? forecast.days.last
        guard let target else { return nil }
        return target.form > 5 ? .fresher : target.form < -5 ? .tired : .usual
    }

    private var eventWord: String? {
        guard eventDay != nil else { return nil }
        switch standing {
        case .fresher: return String(localized: "Fresh")
        case .tired: return String(localized: "Tired")
        case .usual, nil: return nil
        }
    }

    /// One sentence for VoiceOver: how form stands on the event day (or at the end) against the usual.
    private var summary: String {
        guard let standing else { return "" }
        let word: String
        switch standing {
        case .fresher: word = String(localized: "fresher than usual")
        case .tired: word = String(localized: "more tired than usual")
        case .usual: word = String(localized: "about as usual")
        }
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
