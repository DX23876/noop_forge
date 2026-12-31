import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics

// Analysis migration required: no. A new presentation of the same daily ratios and weekly bands the
// Training Load page already reads; nothing is computed here beyond picking the lane to draw.

/// "Last 8 weeks" in the new design (design round 2026-12-02, second pass). A native segmented control
/// picks the lane; a Health-style header carries the touched day's ratio and the band its week was judged
/// in; the chart is one plain line over quiet grid lines. The first pass (tinted lane boxes, a filled
/// area, band capsules with a legend and a caption) read as generated, so each of those is gone: the band
/// is named in words in the header instead of drawn a second time.
struct ForgeLoadHistoryCard: View {
    let points: [TrainingLoadModel.RatioPoint]
    let history: [TrainingStatusModel.WeeklyLoadBands]

    @State private var lane: TrainingLane = .strength
    @StateObject private var reader = ChartReader()

    private static let floor = 0.4
    private static let ceiling = 1.8

    private struct Sample: Equatable {
        let day: String
        let date: Date
        let value: Double
    }

    private static let parser: DateFormatter = {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        return parser
    }()

    private func samples(_ lane: TrainingLane) -> [Sample] {
        points.compactMap { point in
            guard let date = Self.parser.date(from: point.day),
                  let value = lane == .strength ? point.strength : point.cardio else { return nil }
            return Sample(day: point.day, date: date, value: value)
        }
    }

    var body: some View {
        let shown = samples(lane)
        let spots = self.spots(shown)
        return VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            ForgeSectionHeading("Last 8 weeks")
            NoopCard {
                VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                    Picker(selection: Binding(get: { lane }, set: { next in
                        withAnimation(NoopMotion.card) { lane = next }
                        reader.end()
                    })) {
                        Text(TrainingLane.strength.title).tag(TrainingLane.strength)
                        Text(TrainingLane.cardio.title).tag(TrainingLane.cardio)
                    } label: {
                        Text("Last 8 weeks")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    LoadHistoryHeader(reader: reader, spots: spots, header: { header(spots, at: $0) })
                    if shown.isEmpty {
                        Text("No comparison yet")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        chart(shown, gaps: gaps(shown), spots: spots)
                    }
                }
            }
        }
    }

    private func gaps(_ samples: [Sample]) -> [ChartGapMark] {
        ChartGaps.marks(times: samples.map { Int($0.date.timeIntervalSince1970) }, kind: .daily)
    }

    private func spots(_ samples: [Sample]) -> [ChartSpot] {
        ChartReadingMath.spots(samples.map { ($0.date.timeIntervalSince1970, $0.value) }, gaps: gaps(samples))
    }

    /// The band the day's week was judged in: the first week ending on or after that day.
    private func band(for spot: ChartSpot) -> RelativeLoadBand? {
        let day = Self.parser.string(from: Date(timeIntervalSince1970: spot.at))
        guard spot.point != nil, let week = history.first(where: { $0.day >= day }) else { return nil }
        return lane == .strength ? week.strength : week.cardio
    }

    // MARK: Header

    /// The day read, or the newest one: its date, its ratio and its band, always three lines high.
    private func header(_ spots: [ChartSpot], at index: Int?) -> some View {
        let spot = index.flatMap { spots.indices.contains($0) ? spots[$0] : nil } ?? spots.last { $0.point != nil }
        return VStack(alignment: .leading, spacing: 2) {
            if let spot {
                Text(verbatim: ChartMoment.day(spot.at))
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let value = spot.value {
                        Text(verbatim: value.formatted(.number.precision(.fractionLength(2))))
                            .font(StrandFont.number(34))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("× usual (after a ratio)")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                    } else {
                        Text(verbatim: spot.note ?? "").font(StrandFont.number(34)).foregroundStyle(StrandPalette.textSecondary)
                    }
                }
                let band = self.band(for: spot)
                Text(verbatim: band?.label ?? (spot.value == nil ? " " : spot.note ?? " "))
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(band?.color.legibleText ?? StrandPalette.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func reading(_ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        return ChartReading(value: spots[index].value.map(LoadScale.ratioText) ?? "", when: ChartMoment.day(spots[index].at),
                            note: spots[index].note ?? band(for: spots[index])?.label)
    }

    // MARK: Chart

    private func clamped(_ value: Double) -> Double { min(max(value, Self.floor), Self.ceiling) }

    private func chart(_ samples: [Sample], gaps: [ChartGapMark], spots: [ChartSpot]) -> some View {
        let tint = lane.color
        let bridges = TrendChart.bridges(samples.map { TrendPoint(date: $0.date, value: clamped($0.value)) }, over: gaps)
        return Chart {
            // Days without a comparison: a day or two in dashes, longer ones empty.
            ForEach(bridges, id: \.id) { bridge in
                ForEach(bridge.ends) { end in
                    LineMark(x: .value("Day", end.date), y: .value("Ratio", end.value), series: .value("Stretch", bridge.id))
                        .foregroundStyle(tint.opacity(0.7))
                        .lineStyle(ChartLook.estimated())
                }
            }
            ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                LineMark(x: .value("Day", sample.date), y: .value("Ratio", clamped(sample.value)),
                         series: .value("Stretch", TrendChart.stretch(sample.date, over: gaps)))
                    .foregroundStyle(ChartLook.ink(tint))
                    .lineStyle(ChartLook.line(or: 2))
                    .interpolationMethod(ChartLook.isOn ? .monotone : .linear)
            }
            if ChartLook.isOn, let last = samples.last {
                PointMark(x: .value("Day", last.date), y: .value("Ratio", clamped(last.value)))
                    .foregroundStyle(tint).symbolSize(ChartLook.endSymbol)
            }
        }
        .chartYScale(domain: Self.floor...Self.ceiling)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0.5, 1.0, 1.5]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: value.as(Double.self) == 1.0 ? 1 : 0.5))
                    .foregroundStyle(StrandPalette.textTertiary.opacity(value.as(Double.self) == 1.0 ? 0.7 : 0.3))
                AxisValueLabel {
                    if let ratio = value.as(Double.self) {
                        Text(ratio == 1.0 ? String(localized: "Usual level (chart line)")
                             : ratio.formatted(.number.precision(.fractionLength(1))))
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .chartLegend(.hidden)
        .chartOverlay { ChartReadingLayer($0, reader: reader, spots: spots) { _ in tint } }
        .animation(NoopMotion.card, value: lane)
        .frame(height: 180)
        .spokenChart(String(localized: "Load against your usual"),
                     .dated(samples.map { (date: $0.date, value: $0.value) }), as: .number(decimals: 2), reference: .usual(1),
                     steps: ChartStepSource(reader: reader, count: spots.count) { reading(spots, at: $0) })
    }
}

/// Only this follows the finger; the card and its chart stand still.
private struct LoadHistoryHeader<Header: View>: View {
    @ObservedObject var reader: ChartReader
    let spots: [ChartSpot]
    @ViewBuilder let header: (Int?) -> Header

    var body: some View { header(reader.index) }
}
