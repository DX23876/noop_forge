// The heart-rate recovery trend chart of Workouts and its points, split out of WorkoutsView.swift.

import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics
import WhoopStore
import Foundation
import StrandCore

/// One workout's heart-rate recovery, a point of the trend chart.
struct WorkoutRecoveryTrendPoint: Identifiable, Equatable {
    let startTs: Int
    let result: HeartRateRecovery.Result
    var id: Int { startTs }
}

/// Three raw-bpm HRR lines on one shared axis (#516). Unlike Compare's normalized overlay, these values
/// share a unit and scale, so their vertical distance remains meaningful. Point marks keep a single eligible
/// workout visible even when there is not yet enough history to draw a line.
///
/// PERF: an active period (multiple workouts/day over the 90-day window `recoveryTrendRows` caps to) can
/// put several hundred points on this chart — up to 3 (1/2/5-min) per workout. `displayPlots` downsamples
/// EACH interval's line independently with StrandDesign's `ChartDownsample.minMaxBucketed` (the same
/// helper TrendChart/OverviewHRChart use, generalized to a date/value key-path form so it can be called
/// from here); a touch still reads the full-resolution `points`, never the downsampled draw set.
struct WorkoutRecoveryTrendChart: View {
    let points: [WorkoutRecoveryTrendPoint]

    private struct Plot: Identifiable {
        let startTs: Int
        let interval: String
        let value: Int
        var id: String { "\(interval)@\(startTs)" }
        var date: Date { Date(timeIntervalSince1970: TimeInterval(startTs)) }
    }

    private static let oneLabel = String(localized: "1 min")
    private static let twoLabel = String(localized: "2 min")
    private static let fiveLabel = String(localized: "5 min")

    private var plots: [Plot] {
        points.flatMap { point in
            var out: [Plot] = []
            if let value = point.result.after1Minute {
                out.append(Plot(startTs: point.startTs, interval: Self.oneLabel, value: value))
            }
            if let value = point.result.after2Minutes {
                out.append(Plot(startTs: point.startTs, interval: Self.twoLabel, value: value))
            }
            if let value = point.result.after5Minutes {
                out.append(Plot(startTs: point.startTs, interval: Self.fiveLabel, value: value))
            }
            return out
        }
    }

    @Environment(\.noopDifferentiateWithoutColor) private var differentiateWithoutColor

    /// `plots`, min/max-bucketed per interval so a dense line downsamples on its OWN shape rather than
    /// having one series' bucket choice clip another's peaks.
    private var displayPlots: [Plot] {
        let byInterval = Dictionary(grouping: plots, by: \.interval)
        return [Self.oneLabel, Self.twoLabel, Self.fiveLabel].flatMap { key -> [Plot] in
            let series = (byInterval[key] ?? []).sorted { $0.startTs < $1.startTs }
            return ChartDownsample.minMaxBucketed(series, threshold: ChartDownsample.markThreshold,
                                                   targetCount: ChartDownsample.targetVertices,
                                                   date: { $0.date }, value: { Double($0.value) })
        }
    }

    var body: some View {
        // Bound once: `displayPlots` groups and downsamples on every read, and this chart is the one the
        // note above calls out for putting several hundred marks on screen. The axis is derived from the
        // SAME drawn collection, so the marks cannot span days the chart is not plotting.
        let drawn = displayPlots
        let axisDays = ChartAxisDays.spanning(drawn.map(\.date), targetLabels: 4)
        Chart(drawn) { point in
            LineMark(
                x: .value("Workout", point.date),
                y: .value("Recovery", point.value)
            )
            .foregroundStyle(by: .value("Recovery interval", point.interval))
            // Three curves told apart by hue alone. When the reader has asked for a second encoding,
            // each interval also takes its own dash (`ChartDifferentiation`); the legend below shows
            // the same pattern so the two still match.
            .lineStyle(StrokeStyle(lineWidth: ChartLook.isOn ? ChartLook.line.lineWidth : 2, lineCap: .round, lineJoin: .round,
                                   dash: differentiateWithoutColor
                                       ? ChartDifferentiation.dashPattern(
                                           seriesIndex: [Self.oneLabel, Self.twoLabel, Self.fiveLabel].firstIndex(of: point.interval) ?? 0)
                                       : []))
            .interpolationMethod(.monotone)
            PointMark(
                x: .value("Workout", point.date),
                y: .value("Recovery", point.value)
            )
            .foregroundStyle(by: .value("Recovery interval", point.interval))
            .symbol(by: .value("Recovery interval", differentiateWithoutColor ? point.interval : ""))
            .symbolSize(ChartLook.isOn ? 18 : 28)
        }
        .chartForegroundStyleScale(
            domain: [Self.oneLabel, Self.twoLabel, Self.fiveLabel],
            range: [StrandPalette.metricRose, StrandPalette.metricCyan, StrandPalette.metricPurple]
        )
        .chartLegend(.hidden)
        // Day-aligned marks, not a requested count. This axis already formats day-only, so a sub-day
        // stride from `.automatic(desiredCount:)` put two marks in one day carrying the SAME string, one
        // over the other. Four labels kept, matching what the count asked for.
        .chartXAxis {
            AxisMarks(values: axisDays) { value in
                if !ChartLook.isOn { AxisGridLine().foregroundStyle(StrandPalette.hairline) }
                AxisValueLabel(format: ChartAxisDays.labelFormat(for: axisDays))
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: ChartLook.isOn ? 3 : 5)) { value in
                AxisGridLine(stroke: ChartLook.grid).foregroundStyle(StrandPalette.hairline)
                AxisValueLabel {
                    if let bpm = value.as(Int.self) { Text("\(bpm)") }
                }
                .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        // The plot's own height: the reading stands above it.
        .frame(height: NoopMetrics.chartHeight)
        .readableChart(String(localized: "Heart-rate recovery trend in beats per minute"),
                     [Self.oneLabel, Self.twoLabel, Self.fiveLabel].map { interval in
                         SpokenSeries.dated(plots.filter { $0.interval == interval }.sorted { $0.startTs < $1.startTs }
                                    .map { (date: $0.date, value: Double($0.value)) }, name: interval)
                     }, as: .number())
    }
}
