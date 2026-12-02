import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics

// Analysis migration required: no. A new presentation of the same daily ratios and weekly bands the
// Training Load page already reads; nothing is computed here beyond picking the lane to draw.

/// "Last 8 weeks" in the new design (design round 2026-12-02). Two lane chips carry each lane's latest
/// ratio and choose the line; the chart keeps one line in the lane's own colour against a quiet "usual"
/// rule; below it, each week's band is a slim bar per lane, without symbols. It replaces a segmented
/// picker over an amber line and a grid of symbol tiles, which the owner found ugly.
struct ForgeLoadHistoryCard: View {
    let points: [TrainingLoadModel.RatioPoint]
    let history: [TrainingStatusModel.WeeklyLoadBands]

    @State private var lane: TrainingLane = .strength
    @State private var selection: Date?

    private static let floor = 0.4
    private static let ceiling = 1.8

    private struct Sample: Equatable {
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
            return Sample(date: date, value: value)
        }
    }

    var body: some View {
        let shown = samples(lane)
        let focus = focusSample(in: shown)
        return VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            ForgeSectionHeading("Last 8 weeks")
            NoopCard {
                VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                    HStack(spacing: NoopMetrics.space2) {
                        chip(.strength, focus: lane == .strength ? focus : samples(.strength).last)
                        chip(.cardio, focus: lane == .cardio ? focus : samples(.cardio).last)
                    }
                    chart(shown, focus: focus)
                    if !history.isEmpty {
                        weeks
                    }
                    Text("Each week is judged with that week's own data, as the screen would have shown it then.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func focusSample(in samples: [Sample]) -> Sample? {
        guard let selection else { return samples.last }
        return samples.min { abs($0.date.timeIntervalSince(selection)) < abs($1.date.timeIntervalSince(selection)) }
    }

    // MARK: Lane chips

    /// One lane's latest ratio (or the touched day's, for the drawn lane). Tapping it draws that lane.
    private func chip(_ chipLane: TrainingLane, focus: Sample?) -> some View {
        let selected = lane == chipLane
        return Button {
            withAnimation(NoopMotion.card) { lane = chipLane; selection = nil }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(chipLane.color).frame(width: 8, height: 8)
                    Text(chipLane.title)
                        .font(StrandFont.caption.weight(.semibold))
                        .foregroundStyle(selected ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                }
                if let focus {
                    Text(verbatim: LoadScale.ratioText(focus.value))
                        .font(StrandFont.number(20, weight: .bold))
                        .foregroundStyle(selected ? chipLane.color : StrandPalette.textSecondary)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // The date once, on the drawn lane: both chips show the same day.
                    Text(focus.date, format: .dateTime.day().month(.abbreviated))
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .opacity(selected ? 1 : 0)
                } else {
                    Text("No comparison yet")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(NoopMetrics.space3)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? chipLane.color.opacity(0.14) : StrandPalette.surfaceInset))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? chipLane.color.opacity(0.55) : Color.clear, lineWidth: 1))
            .animation(NoopMotion.value, value: focus?.date)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Chart

    private func clamped(_ value: Double) -> Double { min(max(value, Self.floor), Self.ceiling) }

    private func chart(_ samples: [Sample], focus: Sample?) -> some View {
        let tint = lane.color
        return Chart {
            RuleMark(y: .value("Usual", 1.0))
                .foregroundStyle(StrandPalette.textTertiary.opacity(0.8))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
            ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                AreaMark(x: .value("Day", sample.date), yStart: .value("Floor", Self.floor),
                         yEnd: .value("Ratio", clamped(sample.value)))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.32), tint.opacity(0)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
            }
            ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                LineMark(x: .value("Day", sample.date), y: .value("Ratio", clamped(sample.value)))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let focus {
                if selection != nil {
                    RuleMark(x: .value("Day", focus.date))
                        .foregroundStyle(StrandPalette.textTertiary)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
                PointMark(x: .value("Day", focus.date), y: .value("Ratio", clamped(focus.value)))
                    .symbol {
                        Circle()
                            .fill(tint)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(StrandPalette.surfaceRaised, lineWidth: 2.5))
                    }
            }
        }
        .chartYScale(domain: Self.floor...Self.ceiling)
        .chartXScale(range: .plotDimension(startPadding: 2, endPadding: 10))
        // The one reference the line needs, named outside the plot so no lane's line can run through it.
        .chartYAxis {
            AxisMarks(position: .trailing, values: [1.0]) { _ in
                AxisValueLabel {
                    Text("Usual level (chart line)")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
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
        .trainingChartSelection($selection)
        .liquidSelectionHaptic(trigger: focus?.date)
        .animation(NoopMotion.card, value: lane)
        .frame(height: 170)
        .accessibilityLabel(Text("Load against your usual"))
    }

    // MARK: Weekly bands

    /// Each week's band per lane as one slim bar; this week at full strength, the bands named once below.
    private var weeks: some View {
        let seen = Self.bandOrder.filter { band in
            history.contains { $0.strength == band || $0.cardio == band }
        }
        return VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            weekRow(.strength) { $0.strength }
            weekRow(.cardio) { $0.cardio }
            if !seen.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: NoopMetrics.space1) {
                    ForEach(seen, id: \.self) { band in
                        HStack(spacing: 4) {
                            Capsule().fill(band.color).frame(width: 12, height: 6)
                            Text(band.label)
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, NoopMetrics.space1)
            }
        }
    }

    private static let bandOrder: [RelativeLoadBand] = [.below, .usual, .higher, .muchHigher]

    private func weekRow(_ rowLane: TrainingLane,
                         band: @escaping (TrainingStatusModel.WeeklyLoadBands) -> RelativeLoadBand?) -> some View {
        HStack(spacing: NoopMetrics.space2) {
            Text(rowLane.title)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textSecondary)
                .frame(width: 52, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 4) {
                ForEach(Array(history.enumerated()), id: \.offset) { index, week in
                    let isCurrent = index == history.count - 1
                    Capsule()
                        .fill(band(week)?.color ?? StrandPalette.surfaceInset)
                        .opacity(band(week) == nil ? 1 : (isCurrent ? 1 : 0.55))
                        .frame(maxWidth: .infinity)
                        .frame(height: isCurrent ? 10 : 6)
                }
            }
            .frame(height: 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(rowLane.title))
        .accessibilityValue(Text(history.map { band($0)?.label ?? "—" }.joined(separator: ", ")))
    }
}
