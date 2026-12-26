#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// The chart of a score's page with the switch every page about one value has: week, four weeks, year and the longer
/// ones, arrows and a swipe to the time before, and the chart large. Up to four weeks each day is a mark of its own, with
/// Effort's target behind it (`ForgeDailyChart`); longer spans are a line.
struct ForgeScoreTrend: View {
    let title: String
    /// Every day with a value, oldest first.
    let points: [(String, Double)]
    let maxValue: Double
    let tint: Color
    var bars = true
    var history: TabRoute?
    /// A band per point, the same order as `points`.
    var bands: [ClosedRange<Double>?] = []
    var caption: String?
    var loading = false

    @State private var span: MetricSpan = .fourWeeks
    @State private var back = 0

    private struct Row { let key: String, date: Date, value: Double, band: ClosedRange<Double>? }

    var body: some View {
        let all = points.enumerated().compactMap { index, point in
            StoreReader.localDay(fromKey: point.0).map {
                Row(key: point.0, date: $0, value: point.1, band: bands.indices.contains(index) ? bands[index] : nil)
            }
        }
        let cut = MetricWindow.cut(all.map { TrendPoint(date: $0.date, value: $0.value) }, span: span, back: back)
        let kept = Set(cut.points.map(\.date))
        let shown = all.filter { kept.contains($0.date) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let history {
                    NavigationLink(value: history) { Text("History").font(ForgeFont.body).foregroundStyle(ForgeColor.accent) }
                }
            }
            MetricSpanSwitch(span: Binding(get: { span }, set: { span = $0; back = 0 }))
            VStack(alignment: .leading, spacing: 8) {
                MetricTimeBar(window: cut.window, back: $back, hasEarlier: cut.hasEarlier) {
                    if let first = shown.first?.date, let last = shown.last?.date, last > first {
                        LargeChartButton(title: title, full: first...last) { height, looked in line(cut.points, height: height, looked: looked) }
                    }
                }
                if shown.count == 1, let only = shown.first {
                    MetricOneReading(value: ChartSpeech.Figure.number(decimals: maxValue <= 21 ? 1 : 0).text(only.value),
                                     when: ChartMoment.day(only.date))
                } else if shown.isEmpty, !all.isEmpty {
                    Text(verbatim: ChartWords.reason(nil)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                } else if (span.days ?? .max) <= 28 {
                    ForgeDailyChart(title: title, points: shown.map { ($0.key, $0.value) }, maxValue: maxValue, tint: tint,
                                    bars: bars, bands: shown.map(\.band), caption: caption, loading: loading, isBare: true)
                } else {
                    line(cut.points, height: 180, looked: nil)
                }
            }
            .metricTurns($back, hasEarlier: cut.hasEarlier)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private func line(_ points: [TrendPoint], height: CGFloat, looked: ClosedRange<Date>?) -> some View {
        TrendChart(points: points, gradient: Gradient(colors: [tint, tint]), valueRange: 0...maxValue, showsArea: true,
                   showsBars: bars && points.count <= 31, height: height,
                   valueFormat: { ChartSpeech.Figure.number(decimals: maxValue <= 21 ? 1 : 0).text($0) },
                   dateFormat: { ChartMoment.day($0) }, accessibilityLabel: title, yDomain: 0...maxValue,
                   gaps: ChartGaps.marks(points, kind: bars ? .dailyTotal : .daily), window: looked)
    }
}
#endif
