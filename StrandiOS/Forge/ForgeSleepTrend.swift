#if os(iOS)
import SwiftUI
import Charts
import StrandCore
import WhoopStore
import StrandDesign

/// The measure the Sleep history draws. Hours stay bars against the need; every other measure is a line on a
/// labelled scale with the wearer's usual as a dotted rule, so a drift over weeks reads at a glance. Each
/// measure keeps one colour of its own, the same in its chip, its line and its readout.
enum SleepTrendMetric: String, CaseIterable, Identifiable {
    case hours, efficiency, consistency, restorative, restingHr, hrv, breathing
    var id: String { rawValue }

    var label: String {
        switch self {
        case .hours: String(localized: "Hours")
        case .efficiency: String(localized: "Efficiency")
        case .consistency: String(localized: "Regularity")
        case .restorative: String(localized: "Restorative")
        case .restingHr: String(localized: "Resting HR")
        case .hrv: String(localized: "HRV")
        case .breathing: String(localized: "Breathing")
        }
    }

    var unit: String {
        switch self {
        case .hours, .restorative: "h"
        case .efficiency, .consistency: "%"
        case .restingHr: "bpm"
        case .hrv: "ms"
        case .breathing: String(localized: "breaths/min")
        }
    }

    var tint: Color {
        switch self {
        case .hours: ForgeColor.rest
        case .efficiency: ForgeColor.charge
        case .consistency: ForgeColor.cycleShift
        case .restorative: ForgeColor.nutrientIndigo
        case .restingHr: ForgeColor.nutrientRose
        case .hrv: ForgeColor.nutrientSea
        case .breathing: ForgeColor.nutrientSky
        }
    }

    /// Whether a higher value is the better night; the caption says which way is good.
    var higherIsBetter: Bool { self != .restingHr && self != .breathing }

    func value(_ d: DailyMetric, consistency: [String: Double]) -> Double? {
        switch self {
        case .hours: d.totalSleepMin.map { $0 / 60 }
        case .efficiency: d.efficiency.map { $0 <= 1.5 ? $0 * 100 : $0 }
        case .consistency: consistency[d.day]
        case .restorative:
            d.deepMin.flatMap { deep in d.remMin.map { (deep + $0) / 60 } }.flatMap { $0 > 0 ? $0 : nil }
        case .restingHr: d.restingHr.map(Double.init)
        case .hrv: d.avgHrv
        case .breathing: d.respRateBpm
        }
    }

    /// A total of a night has no estimate between two nights; a measure of it has.
    var gaps: ChartGapKind { self == .hours || self == .restorative ? .dailyTotal : .daily }

    /// How the measure is said aloud; hours are said from minutes (`spokenValue`).
    var figure: ChartSpeech.Figure {
        switch self {
        case .hours, .restorative: .duration
        case .efficiency, .consistency: .percent
        case .restingHr, .hrv: .number(unit: unit)
        case .breathing: .number(decimals: 1, unit: unit)
        }
    }

    func spokenValue(_ v: Double) -> Double { figure == .duration ? v * 60 : v }

    /// The value outside the chart: a length in words, which carries its own units.
    func words(_ v: Double) -> String { figure == .duration ? DurationText.words(v * 60) : format(v) }
    var wordsUnit: String { figure == .duration ? "" : unit }

    /// The value inside the chart.
    func format(_ v: Double) -> String {
        switch self {
        case .hours, .restorative: ForgeTodayView.hoursMinutes(v * 60)
        case .breathing: UnitFormatter.localizedMark(String(format: "%.1f", v))
        default: "\(Int(v.rounded()))"
        }
    }
}

/// The line and dot at the night being read.
private struct SleepTrendMark: View {
    let proxy: ChartProxy
    let reader: ChartReader
    let spots: [ChartSpot]
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            if let frame = proxy.plotFrame {
                let plot = geo[frame]
                ChartReadMark(reader, height: plot.maxY) { index in
                    guard spots.indices.contains(index),
                          let x = proxy.position(forX: Date(timeIntervalSince1970: spots[index].at)),
                          x >= 0, x <= plot.width else { return nil }
                    return (x + plot.minX, spots[index].value.flatMap { proxy.position(forY: $0) }.map { $0 + plot.minY }, tint)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The row of measures above the history chart, each chip in its measure's colour once chosen.
struct SleepTrendMetricPicker: View {
    @Binding var selection: SleepTrendMetric

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(SleepTrendMetric.allCases) { metric in
                    let on = metric == selection
                    Button { withAnimation(.snappy) { selection = metric } } label: {
                        HStack(spacing: 6) {
                            Circle().fill(metric.tint).frame(width: 7, height: 7)
                            Text(metric.label)
                                .font(.system(.subheadline, weight: on ? .semibold : .medium))
                                .foregroundStyle(on ? metric.tint : ForgeColor.text)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(on ? metric.tint.opacity(0.18) : ForgeColor.fill))
                        .overlay(Capsule().strokeBorder(on ? metric.tint.opacity(0.55) : .clear, lineWidth: 1))
                        // The row scrolls and so clips a tap: the 44 pt are real, and the padding below takes them back.
                        .frame(minHeight: NoopButtonMetrics.minHitTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, -5)
    }
}

/// One measure night by night on a time line that zooms (pinch, or the range above) and scrolls sideways.
/// Holding the chart reads out one night with its date, above it; a span wider than four months draws weekly means,
/// since single nights over a year only make noise.
struct SleepTrendChart: View {
    let metric: SleepTrendMetric
    let days: [DailyMetric]
    let consistency: [String: Double]
    /// Hours asleep the need line marks, only for `.hours`.
    let needHours: Double
    /// Days the range buttons ask for; a pinch moves away from it until the range is chosen again.
    let rangeDays: Int

    @State private var visibleDays: Double = 30
    @State private var pinchBase: Double?
    @State private var scrollStart = Date()
    @StateObject private var reader = ChartReader()

    private static let day: TimeInterval = 86_400
    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private struct Point: Identifiable { let date: Date; let value: Double; var id: Date { date } }

    /// Everything the chart derives from the nights, built once per change of its input. The chart reads it for
    /// every mark: as computed properties it parsed every night's date again for each mark, which on a history of
    /// two thousand nights was 40 % of the main thread's hang time in the iPhone trace of 2026-12-19.
    private struct Series {
        let nightly: [Point]
        /// Weekly means, each placed in the middle of its week, for a span wider than four months.
        let weeklyMeans: [Point]
        /// The usual: the median of the last 60 nights, so it holds still while the reader scrolls.
        let usual: Double?
        let domain: ClosedRange<Double>
        var firstDate: Date { nightly.first?.date ?? Date() }
        var lastDate: Date { nightly.last?.date ?? Date() }
        var maxDays: Double { max(7, lastDate.timeIntervalSince(firstDate) / SleepTrendChart.day + 1) }
    }

    /// Holds the last `Series` between renders. A class, so storing into it never asks for another render.
    private final class SeriesMemo {
        var key: Int?
        var series: Series?
    }

    @State private var memo = SeriesMemo()

    /// The series for the current input, rebuilt only when a night, its value or the need changed.
    private var series: Series {
        var hasher = Hasher()
        hasher.combine(metric)
        hasher.combine(needHours)
        for d in days {
            hasher.combine(d.day)
            hasher.combine(metric.value(d, consistency: consistency))
        }
        let key = hasher.finalize()
        if memo.key == key, let cached = memo.series { return cached }
        let built = Self.buildSeries(metric: metric, days: days, consistency: consistency, needHours: needHours)
        memo.key = key
        memo.series = built
        return built
    }

    private static func buildSeries(metric: SleepTrendMetric, days: [DailyMetric], consistency: [String: Double],
                                    needHours: Double) -> Series {
        let nightly = days.compactMap { d -> Point? in
            guard let v = metric.value(d, consistency: consistency), let date = parser.date(from: d.day) else { return nil }
            return Point(date: date, value: v)
        }
        let cal = Calendar(identifier: .iso8601)
        var weeks: [Date: (sum: Double, count: Int)] = [:]
        for p in nightly {
            let start: Date = cal.dateInterval(of: .weekOfYear, for: p.date)?.start ?? p.date
            let prior = weeks[start] ?? (0, 0)
            weeks[start] = (prior.sum + p.value, prior.count + 1)
        }
        var weeklyMeans: [Point] = []
        for (start, acc) in weeks {
            weeklyMeans.append(Point(date: start.addingTimeInterval(3.5 * day), value: acc.sum / Double(acc.count)))
        }
        weeklyMeans.sort { $0.date < $1.date }
        let recent = nightly.suffix(60).map(\.value).sorted()
        let usual = recent.isEmpty ? nil : recent[recent.count / 2]
        let values = nightly.map(\.value) + (usual.map { [$0] } ?? [])
        let domain: ClosedRange<Double>
        if metric == .hours {
            domain = 0...max((values.max() ?? 8) + 0.5, needHours + 0.5)
        } else {
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let pad = max((hi - lo) * 0.12, metric == .breathing ? 0.5 : 1)
            domain = (lo - pad)...(hi + pad)
        }
        return Series(nightly: nightly, weeklyMeans: weeklyMeans, usual: usual, domain: domain)
    }

    private var weekly: Bool { visibleDays > 120 }

    /// Nights, or weekly means once the span is wide.
    private func points(_ s: Series) -> [Point] { weekly ? s.weeklyMeans : s.nightly }

    private func spots(_ points: [Point]) -> [ChartSpot] {
        let gaps = weekly ? [] : ChartGaps.marks(times: points.map { Int($0.date.timeIntervalSince1970) }, kind: metric.gaps)
        return ChartReadingMath.spots(points.map { ($0.date.timeIntervalSince1970, $0.value) }, gaps: gaps)
    }

    private func reading(_ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index], date = Date(timeIntervalSince1970: spot.at)
        return ChartReading(value: spot.value.map { [metric.words($0), metric.wordsUnit].filter { !$0.isEmpty }.joined(separator: " ") } ?? "",
                            when: weekly
                                ? String(localized: "Week of \(date.addingTimeInterval(-3.5 * Self.day).formatted(.dateTime.day().month(.abbreviated)))")
                                : ChartMoment.day(date),
                            note: spot.note)
    }

    private func show(days: Double, keepingEnd: Bool = true) {
        let s = series
        let clamped = min(max(days, 5), s.maxDays)
        let end = keepingEnd ? scrollStart.addingTimeInterval(visibleDays * Self.day) : s.lastDate.addingTimeInterval(Self.day)
        visibleDays = clamped
        scrollStart = min(max(end.addingTimeInterval(-clamped * Self.day), s.firstDate), s.lastDate)
    }

    var body: some View {
        let s = series
        let pts = points(s)
        let places = spots(pts)
        return VStack(alignment: .leading, spacing: 10) {
            timeBar(s)
            ChartReadingSwitch(reader, reading: { reading(places, at: $0) }) { header(s) }
            chart(s, points: pts, spots: places)
            footer
        }
        .onAppear { show(days: Double(rangeDays), keepingEnd: false) }
        .onChange(of: rangeDays) { _, new in withAnimation(.snappy) { show(days: Double(new), keepingEnd: false) } }
    }

    /// The nights on screen between two arrows, each a whole span back or on, and all of them large.
    private func timeBar(_ s: Series) -> some View {
        let length = visibleDays * Self.day
        let end = min(scrollStart.addingTimeInterval(length - Self.day), s.lastDate)
        let isNewest = scrollStart.addingTimeInterval(length) >= s.lastDate
        return MetricTimeBar(window: scrollStart < end ? scrollStart...end : nil,
                             back: Binding(get: { isNewest ? 0 : 1 }, set: { new in
                                 let to = scrollStart.addingTimeInterval(new > (isNewest ? 0 : 1) ? -length : length)
                                 let newest = s.lastDate.addingTimeInterval(Self.day - length)
                                 withAnimation(.snappy) { scrollStart = max(min(to, newest), s.firstDate) }
                             }),
                             hasEarlier: scrollStart > s.firstDate) {
            if s.nightly.count > 1 {
                LargeChartButton(title: metric.label, full: s.firstDate...s.lastDate) { height, looked in
                    large(s, height: height, looked: looked)
                }
            }
        }
    }

    private func large(_ s: Series, height: CGFloat, looked: ClosedRange<Date>?) -> some View {
        let nights = s.nightly.map { TrendPoint(date: $0.date, value: $0.value) }
        return TrendChart(points: nights, gradient: Gradient(colors: [metric.tint, metric.tint]), valueRange: s.domain,
                          showsArea: true, showsBars: metric == .hours && nights.count <= 60, height: height,
                          valueFormat: { [metric.words($0), metric.wordsUnit].filter { !$0.isEmpty }.joined(separator: " ") },
                          dateFormat: { ChartMoment.day($0) }, accessibilityLabel: metric.label, yDomain: s.domain,
                          yAxisLabel: { metric.format($0) }, gaps: ChartGaps.marks(nights, kind: metric.gaps), window: looked)
    }

    private func header(_ s: Series) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let last = s.nightly.last {
                Text.forgeFigure([metric.words(last.value), metric.wordsUnit].filter { !$0.isEmpty }.joined(separator: " "), 24)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                if metric == .hours {
                    Text("need \(DurationText.words(needHours * 60))")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                } else if let usual = s.usual {
                    Text("Usually \([metric.words(usual), metric.wordsUnit].filter { !$0.isEmpty }.joined(separator: " "))")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
        }
        .frame(minHeight: 30)
    }

    private func chart(_ s: Series, points: [Point], spots: [ChartSpot]) -> some View {
        let ref = metric == .hours ? needHours : s.usual
        let base = s.domain.lowerBound
        let gaps = spots.isEmpty || weekly ? [] : ChartGaps.marks(times: points.map { Int($0.date.timeIntervalSince1970) }, kind: metric.gaps)
        // How many gaps lie before a night: its stretch of the line.
        func stretch(_ date: Date) -> Int { gaps.reduce(0) { $0 + ($1.to <= date.timeIntervalSince1970 ? 1 : 0) } }
        return Chart {
            if let ref {
                RuleMark(y: .value("Usual", ref))
                    .foregroundStyle(metric.tint.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [2, 4]))
            }
            if metric != .hours {
                ForEach(TrendChart.bridges(points.map { TrendPoint(date: $0.date, value: $0.value) }, over: gaps), id: \.id) { bridge in
                    ForEach(bridge.ends) { p in
                        LineMark(x: .value("Night", p.date), y: .value(metric.label, p.value), series: .value("Stretch", bridge.id))
                            .foregroundStyle(metric.tint.opacity(0.7)).lineStyle(ChartLook.estimated())
                    }
                }
            }
            ForEach(points) { p in
                if metric == .hours {
                    BarMark(x: .value("Night", p.date, unit: weekly ? .weekOfYear : .day), y: .value(metric.label, p.value))
                        .foregroundStyle(metric.tint.opacity(points.last?.date == p.date ? 1 : ChartLook.past))
                        .cornerRadius(visibleDays > 60 && !weekly ? 1.5 : ChartLook.barRadius(or: 4))
                } else {
                    AreaMark(x: .value("Night", p.date), yStart: .value("Base", base), yEnd: .value(metric.label, p.value),
                             series: .value("Stretch", "\(stretch(p.date))"))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [metric.tint.opacity(ChartLook.floor), metric.tint.opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Night", p.date), y: .value(metric.label, p.value), series: .value("Stretch", "\(stretch(p.date))"))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(metric.tint)
                        .lineStyle(ChartLook.line)
                    if p.date == points.last?.date {
                        PointMark(x: .value("Night", p.date), y: .value(metric.label, p.value))
                            .foregroundStyle(metric.tint).symbolSize(ChartLook.endSymbol)
                    }
                }
            }
        }
        .chartYScale(domain: s.domain)
        .chartYAxis {
            if metric == .hours {
                // The need is a mark of the scale, so the dotted line has its figure beside it.
                AxisMarks(position: .leading, values: [0, (needHours / 2).rounded(), needHours]) { scaleMark($0) }
            } else {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { scaleMark($0) }
            }
        }
        .chartXAxis {
            if visibleDays <= 10 {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow).day(), centered: true)
                }
            } else if visibleDays <= 120 {
                AxisMarks(values: weekMarks(s)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            } else {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
        }
        .chartScrollableAxes(.horizontal)
        .chartXVisibleDomain(length: visibleDays * Self.day)
        .chartScrollPosition(x: $scrollStart)
        .chartOverlay { SleepTrendMark(proxy: $0, reader: reader, spots: spots, tint: metric.tint) }
        // The chart scrolls sideways itself, so the hold is a gesture of the chart and not of a layer above it.
        .chartGesture { proxy in
            LongPressGesture(minimumDuration: 0.2, maximumDistance: 8)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { value in
                    guard case .second(true, let drag?) = value, let date: Date = proxy.value(atX: drag.location.x) else { return }
                    reader.read(ChartReadingMath.spot(at: date.timeIntervalSince1970, in: spots), count: spots.count, felt: true)
                }
                .onEnded { _ in reader.end() }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { g in
                    let base = pinchBase ?? visibleDays
                    if pinchBase == nil { pinchBase = visibleDays }
                    show(days: base / g.magnification)
                }
                .onEnded { _ in pinchBase = nil }
        )
        .frame(height: 190)
        .spokenChart(String(localized: "\(metric.label) night by night"),
                     .dated(s.nightly.suffix(Int(visibleDays.rounded())).map { (date: $0.date, value: metric.spokenValue($0.value)) }),
                     as: metric.figure,
                     reference: metric == .hours ? .need(needHours * 60) : s.usual.map { .usual(metric.spokenValue($0)) },
                     steps: ChartStepSource(reader: reader, count: spots.count) { reading(spots, at: $0) })
    }

    @AxisMarkBuilder private func scaleMark(_ value: AxisValue) -> some AxisMark {
        AxisGridLine(stroke: ChartLook.grid).foregroundStyle(ForgeColor.separator)
        AxisValueLabel {
            if let v = value.as(Double.self) { Text(metric.format(v)).font(ForgeFont.text(.caption)) }
        }
    }

    /// The dated marks of a span of weeks, counted from the first day of the newest window: the first label stands at the
    /// day the bar above names, and none hangs over the edge of the plot.
    private func weekMarks(_ s: Series) -> [Date] {
        let cal = Calendar.current
        let window = Int(visibleDays.rounded()), step = window <= 45 ? 7 : window <= 75 ? 14 : 28
        guard let first = cal.date(byAdding: .day, value: 1 - window, to: s.lastDate) else { return [] }
        let back = Int(ceil(first.timeIntervalSince(s.firstDate) / Self.day / Double(step)))
        return (-max(0, back)...(window / step)).compactMap { cal.date(byAdding: .day, value: $0 * step, to: first) }
            .filter { $0 <= s.lastDate }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(metric.tint).frame(width: 2.5, height: 2.5) }
            }
            Text(metric == .hours ? String(localized: "Your need")
                 : metric.higherIsBetter ? String(localized: "Your usual · higher is better")
                 : String(localized: "Your usual · lower is better"))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            Spacer()
            zoomButton("minus.magnifyingglass", label: "Zoom out") { show(days: visibleDays * 2) }
            zoomButton("plus.magnifyingglass", label: "Zoom in") { show(days: visibleDays / 2) }
        }
    }

    private func zoomButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Image(systemName: symbol)
                .font(ForgeFont.rowLabel)
                .foregroundStyle(ForgeColor.text)
                .frame(width: 34, height: 34)
                .background(Circle().fill(ForgeColor.fill))
                .tapArea(5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}
#endif
