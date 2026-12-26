import SwiftUI
import StrandCore
import StrandDesign

// Analysis migration required: no.

/// The switch and the chart of a page about one value, for a page that keeps its own hero: day, week, four weeks and
/// year, arrows and a swipe to the time before, the reading, honest gaps, and the chart large.
struct MetricTrendCard<Day: View>: View {
    let title: String
    /// Every reading there is, oldest first.
    let points: [TrendPoint]
    let kind: ChartGapKind
    let format: (Double) -> String
    var tint: Color = StrandPalette.accent
    var gradient: Gradient = StrandPalette.recoveryGradient
    /// The scale the colours run over.
    var valueRange: ClosedRange<Double> = 0...100
    /// The axis for the readings shown; nil lets the chart find its own.
    var yDomain: (([Double]) -> ClosedRange<Double>)?
    var bars = false
    var calendar = Calendar.current
    var hasDay = false
    /// What the day shows; only asked for with `hasDay`.
    @ViewBuilder var day: () -> Day

    @State private var span: MetricSpan
    @State private var back = 0

    init(title: String, points: [TrendPoint], kind: ChartGapKind, format: @escaping (Double) -> String,
         tint: Color = StrandPalette.accent, gradient: Gradient = StrandPalette.recoveryGradient,
         valueRange: ClosedRange<Double> = 0...100, yDomain: (([Double]) -> ClosedRange<Double>)? = nil,
         bars: Bool = false, calendar: Calendar = .current, hasDay: Bool = false, @ViewBuilder day: @escaping () -> Day) {
        self.title = title
        self.points = points
        self.kind = kind
        self.format = format
        self.tint = tint
        self.gradient = gradient
        self.valueRange = valueRange
        self.yDomain = yDomain
        self.bars = bars
        self.calendar = calendar
        self.hasDay = hasDay
        self.day = day
        _span = State(initialValue: hasDay ? .day : .fourWeeks)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            MetricSpanSwitch(span: Binding(get: { span }, set: { span = $0; back = 0 }), hasDay: hasDay)
            if span == .day { day() } else { trend }
        }
    }

    private var trend: some View {
        let cut = MetricWindow.cut(points, span: span, back: back, calendar: calendar)
        let shown = cut.points
        let gaps = ChartGaps.marks(shown, kind: kind, window: shown.isEmpty ? nil : cut.window)
        let chart = { (height: CGFloat, looked: ClosedRange<Date>?) in
            TrendChart(points: shown, gradient: gradient, valueRange: valueRange, showsArea: true, showsBars: bars,
                       height: height, valueFormat: format, dateFormat: { ChartMoment.day($0, calendar: calendar) },
                       accessibilityLabel: title, yDomain: yDomain?(shown.map(\.value)), gaps: gaps, window: looked)
        }
        return ChartCard(title: LocalizedStringKey("Historical trend"), height: NoopMetrics.chartHeight + 52, tint: tint) {
            VStack(spacing: 8) {
                MetricTimeBar(window: cut.window, back: $back, hasEarlier: cut.hasEarlier, calendar: calendar) {
                    if let first = shown.first?.date, let last = shown.last?.date, last > first {
                        LargeChartButton(title: title, full: first...last) { chart($0, $1) }
                    }
                }
                if shown.count >= 2 {
                    chart(NoopMetrics.chartHeight, nil)
                } else if back == 0, let missing = MissingValue.resolve(.days(have: points.count, need: 2)) {
                    MetricMissing(missing: missing).frame(minHeight: NoopMetrics.chartHeight, alignment: .center)
                } else if let only = shown.first {
                    MetricOneReading(value: format(only.value), when: ChartMoment.day(only.date, calendar: calendar))
                        .frame(minHeight: NoopMetrics.chartHeight, alignment: .center)
                } else {
                    Text(verbatim: ChartWords.reason(nil)).font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: NoopMetrics.chartHeight)
                }
            }
            .metricTurns($back, hasEarlier: cut.hasEarlier)
        } footer: {
            if let low = shown.map(\.value).min(), let high = shown.map(\.value).max(), shown.count > 1 {
                ChartFooter([("Average", format(shown.map(\.value).reduce(0, +) / Double(shown.count))),
                             ("Lowest", format(low)), ("Highest", format(high)), ("Days", "\(shown.count)")])
            }
        }
    }
}

extension MetricTrendCard where Day == EmptyView {
    init(title: String, points: [TrendPoint], kind: ChartGapKind, format: @escaping (Double) -> String,
         tint: Color = StrandPalette.accent, gradient: Gradient = StrandPalette.recoveryGradient,
         valueRange: ClosedRange<Double> = 0...100, yDomain: (([Double]) -> ClosedRange<Double>)? = nil,
         bars: Bool = false, calendar: Calendar = .current) {
        self.init(title: title, points: points, kind: kind, format: format, tint: tint, gradient: gradient,
                  valueRange: valueRange, yDomain: yDomain, bars: bars, calendar: calendar, hasDay: false) { EmptyView() }
    }
}

/// A stretch with a single reading: a line through one point says nothing, the figure does.
struct MetricOneReading: View {
    let value: String
    let when: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value).font(StrandFont.rounded(28, weight: .semibold)).monospacedDigit()
                .foregroundStyle(StrandPalette.textPrimary)
            Text(verbatim: when).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The readings of the shown days.
enum MetricWindow {
    static func cut(_ points: [TrendPoint], span: MetricSpan, back: Int, calendar: Calendar = .current)
        -> (points: [TrendPoint], window: ClosedRange<Date>?, hasEarlier: Bool) {
        guard let last = points.last?.date, let window = span.window(endingOn: last, back: back, calendar: calendar),
              let end = calendar.date(byAdding: .day, value: 1, to: window.upperBound) else { return (points, nil, false) }
        return (points.filter { $0.date >= window.lowerBound && $0.date < end }, window,
                span.hasEarlier(oldest: points.first?.date, endingOn: last, back: back, calendar: calendar))
    }
}
