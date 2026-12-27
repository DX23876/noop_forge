#if !os(watchOS)
// TrendChart is a Swift Charts view with .onContinuousHover (unavailable on watchOS); the watch
// never shows it, so the whole file is excluded there. iOS/macOS unchanged.
import SwiftUI
import Charts

// MARK: - Trend Chart (§9.4 Trends)
//
// A line/area chart whose line is gradient-stroked by value — reusable for
// recovery / HRV / RHR / strain trends. The gradient defaults to the recovery
// scale (so a recovery-over-time line travels deep-gold → pale-gold by daily
// score), but any gradient + value-range can be supplied — pass the blue sleep
// ramp for sleep, the teal HRV scale for HRV, the amber strain ramp for strain.

/// The index runs that `hrGapSegments` implies: one range per unbroken stretch, in order.
///
/// Charts can hand a segment id to the plotting library and let it split the line. A hand-drawn sparkline
/// cannot, so it needs the runs themselves to know where to lift the pen. Same rule, same source of truth,
/// rather than a second walk that could disagree with the first (#2082).
///
/// An empty input yields no runs. A run of one is still a run: a lone bucket between two gaps is real data
/// and a caller that drops it would be hiding a reading rather than a gap.
public func hrGapRuns(segments: [String]) -> [ClosedRange<Int>] {
    guard !segments.isEmpty else { return [] }
    var runs: [ClosedRange<Int>] = []
    var start = 0
    for i in 1..<segments.count where segments[i] != segments[i - 1] {
        runs.append(start...(i - 1))
        start = i
    }
    runs.append(start...(segments.count - 1))
    return runs
}

/// Segment ids for a bucketed time series, changing wherever the series SKIPS a bucket.
///
/// A bucket aggregate only emits rows for buckets that had samples, so an hour the strap was off simply
/// is not in the list. Without this the line joins the two neighbours across that hour and draws a
/// steady climb the wearer never had, which is a reading invented out of an absence. Handing these to
/// `TrendPoint.segment` renders the two sides as separate lines, so a gap looks like a gap.
///
/// A step of exactly one bucket is contiguous. Anything longer means at least one bucket held nothing,
/// and that is the break. No tolerance for "just one missing": a five-minute hole is still five minutes
/// of invention, and the stress trace made the same call when it stopped drawing through unscored hours.
///
/// Byte-identical twin of the Kotlin `hrGapSegmentIds`.
public func hrGapSegments(bucketTs: [Int], bucketSeconds: Int) -> [String] {
    var segment = 0
    return bucketTs.enumerated().map { i, ts in
        if i > 0, ts - bucketTs[i - 1] > bucketSeconds { segment += 1 }
        return String(segment)
    }
}

/// One point on a trend line.
public struct TrendPoint: Identifiable, Sendable {
    public var date: Date
    public var value: Double
    /// Sequential line-segment identity. Points with different ids are rendered as separate lines, so a
    /// metric can retain history without drawing a false transition across incompatible methods.
    public var segment: String

    /// Stable, content-derived identity (one point per date in a series). A random
    /// `UUID()` defeats Swift Charts' diffing — every render re-identifies all marks
    /// and replays the draw animation; keying on the date lets Charts diff by data.
    public var id: Date { date }

    public init(date: Date, value: Double, segment: String = "default") {
        self.date = date
        self.value = value
        self.segment = segment
    }
}

private struct WorkoutTimeAxisModifier: ViewModifier {
    let range: ClosedRange<Date>?

    init(_ range: ClosedRange<Date>?) { self.range = range }

    func body(content: Content) -> some View {
        if let range {
            content
                .chartXScale(domain: range)
                .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                    if !ChartLook.isOn { AxisGridLine().foregroundStyle(StrandPalette.hairline.opacity(0.4)) }
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(elapsedLabel(date, start: range.lowerBound))
                        }
                    }
                    .foregroundStyle(ChartLook.isOn ? StrandPalette.textSecondary : StrandPalette.textTertiary)
                    .font(TrendChart.axisFont)
                }
            }
        } else {
            content
        }
    }

    private func elapsedLabel(_ date: Date, start: Date) -> String {
        let elapsed = max(0, Int(date.timeIntervalSince(start)))
        let minutes = elapsed / 60
        if minutes >= 60 { return String(format: "%d:%02d", minutes / 60, minutes % 60) }
        return String(format: String(localized: "%lld minutes"), Int64(minutes))
    }
}

/// Find a reading in the date-sorted, full-resolution series retained by both chart initializers.
/// Binary search avoids scanning every reading on each drag or hover event. Drawing may omit points,
/// but selection must still return the original reading; an equal-distance tie chooses the earlier one.
func nearestTrendPoint(to date: Date, in points: [TrendPoint]) -> TrendPoint? {
    guard !points.isEmpty else { return nil }
    var lower = 0, upper = points.count
    while lower < upper {
        let middle = (lower + upper) / 2
        if points[middle].date < date { lower = middle + 1 } else { upper = middle }
    }
    if lower == 0 { return points[0] }
    if lower == points.count { return points[lower - 1] }
    let before = points[lower - 1], after = points[lower]
    return date.timeIntervalSince(before.date) <= after.date.timeIntervalSince(date) ? before : after
}

public struct TrendChart: View {

    public var points: [TrendPoint]
    /// The gradient the line/area is stroked with (defaults to the recovery scale).
    public var gradient: Gradient
    /// The value range mapped onto the gradient (0 → bottom color, max → top color).
    public var valueRange: ClosedRange<Double>
    /// Whether to draw the soft area fill below the line.
    public var showsArea: Bool
    /// Draw vertical bars from the axis baseline instead of the line + area + points. One value-ramp-
    /// filled `BarMark` per (down-sampled) sample. Display-only — the plotted series is identical; only
    /// the mark geometry changes. Default false (the classic line). `showsArea` is ignored in bar mode.
    public var showsBars: Bool
    public var yAxisStep: Double?
    public var showsBarValues: Bool
    /// The silences of the series (`ChartGapRule` in the core): the line breaks at each, a short one is bridged in dashes.
    public var gaps: [ChartGapMark]
    /// Whose place the reading takes. A page whose headline already stands above the chart hands its own reader in and
    /// shows the reading there; without one the chart keeps a figure of its own above the plot.
    private let sharedReader: ChartReader?
    @StateObject private var ownReader = ChartReader()
    private var reader: ChartReader { sharedReader ?? ownReader }
    /// How much of the plot is drawn, left to right. The new design draws a chart in on its first appearance
    /// instead of showing it at once; everything else starts fully drawn.
    @State private var revealed: CGFloat = NoopVisualStyle.skin == .forge ? 0 : 1
    @Environment(\.accessibilityReduceMotion) private var chartReduceMotion

    /// Optional personal-baseline reference, drawn as a dashed rule UNDER the series.
    ///
    /// A reference the readings are judged against, not a second series, so it is dashed and faint. Nil
    /// (the default) draws nothing, and the rule rides the chart's own y domain, so a value outside the
    /// plotted range simply falls off it rather than being clamped to an edge it does not sit on.
    public var baselineValue: Double?
    /// The wearer's normal range, drawn as a soft area across the plot. When set it replaces the dashed
    /// baseline rule: the range already says where normal is, and a line through its middle adds nothing.
    public var normalBand: ClosedRange<Double>?
    public var height: CGFloat
    /// Whether the chart can be read: a held finger or the pointer picks a reading, named above the plot.
    public var showsHover: Bool
    /// Formats a point's value for the tooltip's bold line (default: rounded int).
    public var valueFormat: (Double) -> String
    /// Formats a point's date for the tooltip's secondary line.
    public var dateFormat: (Date) -> String
    /// Optional human-readable series name for VoiceOver (e.g. "HRV trend"). When nil the
    /// element falls back to a generic "Trend" label so it's never unlabeled.
    public var accessibilityLabel: String?
    /// When set, draws a glowing "now" end-cap on the most-recent point — IN the chart's own
    /// coordinate space (via the overlay proxy), so it sits exactly on the line. nil = no cap.
    /// (#458: an earlier sibling-overlay cap guessed the plot insets and floated off the line.)
    public var nowCapColor: Color?
    /// Y-axis domain when it should differ from `valueRange` — e.g. an axis fitted to the data
    /// window (with a little headroom) while the gradient stays anchored to the metric's full
    /// scale. nil = `valueRange`. Widening the TOP of this domain is how a caller keeps a peak
    /// curve and the top axis label clear of the plot clip (see #974); done purely in data space
    /// so it needs no macOS14/iOS17 plot-dimension padding API — works on our macOS13/iOS16 floor.
    public var yDomain: ClosedRange<Double>?
    /// A day the series changes its origin at, drawn as a thin dashed vertical rule. The caller labels it beside the
    /// chart; nil (the default) draws nothing.
    public var boundaryDate: Date?
    /// A closer look at a stretch of the series, set by the large view's zoom; nil shows all of it.
    public var window: ClosedRange<Date>?
    /// Optional elapsed time window for a workout trace, with workout-relative tick labels.
    public var workoutTimeAxis: ClosedRange<Date>?

    /// A SECOND series drawn over the first as a plain line — a baseline, a smoothed trend, a target.
    /// Empty (the default) draws nothing, so every existing caller is unchanged.
    ///
    /// It shares the primary series' axes and domain on purpose: an overlay on its own scale would
    /// invite reading two unrelated shapes as one comparison. Excluded from the hover readout, the
    /// axis domain and the accessibility summary, all of which describe the MEASURED series.
    public var overlayPoints: [TrendPoint]
    /// The overlay line's colour. Deliberately a flat colour rather than the value ramp: the ramp
    /// encodes value, and two ramped lines in one plot encode nothing distinguishable.
    public var overlayColor: Color

    /// Formats the Y-AXIS tick labels, when the raw number is not the readable form of the value.
    ///
    /// nil (the default) keeps Swift Charts' own formatting, so every existing caller is unchanged. It
    /// exists for series whose stored unit is not the unit anyone reads: a running pace is stored as
    /// seconds per kilometre, and an axis labelled "300, 400, 500" is a chart nobody can use — where
    /// "5:00, 6:40, 8:20" is immediately legible.
    public var yAxisLabel: ((Double) -> String)?

    /// A colour per `TrendPoint.segment`, for charts that draw SEVERAL series at once.
    ///
    /// nil (the default) keeps the value gradient for every line, so every existing caller is
    /// unchanged. It exists because segments already split a chart into separate lines but left them
    /// all the same colour — fine when the segments are one metric's incompatible methods, useless
    /// when they are three different measurements, where the reader cannot tell which line is which.
    /// A segment with no entry here falls back to the gradient.
    public var segmentColors: [String: Color]?

    /// Mean of all point values, computed once in `init` so the area fill's gradient
    /// stop doesn't run an O(n) reduce for every mark on every render.
    private let averageValue: Double

    /// One-line VoiceOver summary (count + mean + range), built once in `init`.
    private let a11ySummary: String

    public init(
        points: [TrendPoint],
        gradient: Gradient = StrandPalette.recoveryGradient,
        valueRange: ClosedRange<Double> = 0...100,
        showsArea: Bool = true,
        showsBars: Bool = false,
        baselineValue: Double? = nil,
        normalBand: ClosedRange<Double>? = nil,
        height: CGFloat = 220,
        showsHover: Bool = true,
        valueFormat: @escaping (Double) -> String = { String(Int($0.rounded())) },
        dateFormat: @escaping (Date) -> String = { TrendChart.defaultDateString($0) },
        accessibilityLabel: String? = nil,
        nowCapColor: Color? = nil,
        yDomain: ClosedRange<Double>? = nil,
        overlayPoints: [TrendPoint] = [],
        overlayColor: Color = StrandPalette.textSecondary,
        yAxisLabel: ((Double) -> String)? = nil,
        segmentColors: [String: Color]? = nil,
        workoutTimeAxis: ClosedRange<Date>? = nil,
        yAxisStep: Double? = nil,
        showsBarValues: Bool = false,
        boundaryDate: Date? = nil,
        gaps: [ChartGapMark] = [],
        reader: ChartReader? = nil,
        window: ClosedRange<Date>? = nil
    ) {
        self.yAxisLabel = yAxisLabel
        self.segmentColors = segmentColors
        let sorted = points.sorted { $0.date < $1.date }
        self.overlayPoints = overlayPoints.sorted { $0.date < $1.date }
        self.overlayColor = overlayColor
        self.points = sorted
        self.gradient = gradient
        self.valueRange = valueRange
        self.showsArea = showsArea
        self.showsBars = showsBars
        self.baselineValue = baselineValue
        self.normalBand = normalBand
        self.height = height
        self.showsHover = showsHover
        self.valueFormat = valueFormat
        self.dateFormat = dateFormat
        self.accessibilityLabel = accessibilityLabel
        self.nowCapColor = nowCapColor
        self.yDomain = yDomain
        self.workoutTimeAxis = workoutTimeAxis
        self.yAxisStep = yAxisStep
        self.showsBarValues = showsBarValues
        self.gaps = gaps
        self.sharedReader = reader
        self.window = window
        self.boundaryDate = boundaryDate
        let avg = sorted.isEmpty
            ? valueRange.lowerBound
            : sorted.map(\.value).reduce(0, +) / Double(sorted.count)
        self.averageValue = avg

        // The point set handed to the marks: full resolution up to the threshold, else min/max-bucketed
        // to ~the plot pixel width (pixel-identical line, far fewer GPU vertices). Computed once here.
        self.displayPoints = Self.broken(ChartDownsample.minMaxBucketed(sorted, threshold: ChartDownsample.markThreshold,
                                                                        targetCount: ChartDownsample.targetVertices), at: gaps)
        self.bridges = Self.bridges(sorted, over: gaps)
        // Several lines measured on one day are one place, read together.
        let read = segmentColors == nil ? sorted : sorted.enumerated().filter { $0.offset == 0 || sorted[$0.offset - 1].date < $0.element.date }.map(\.element)
        self.spots = showsHover ? ChartReadingMath.spots(read.map { ($0.date.timeIntervalSince1970, $0.value) }, gaps: gaps) : []

        // VoiceOver one-liner: count + mean + range — formatted with the SAME valueFormat the
        // tooltip uses, so units match. Computed once here, not per render.
        if sorted.isEmpty {
            self.a11ySummary = String(localized: "No data", bundle: .module)
        } else {
            let vals = sorted.map(\.value)
            let lo = vals.min()!, hi = vals.max()!
            self.a11ySummary = String(localized: "\(sorted.count) points, mean \(valueFormat(avg)), range \(valueFormat(lo)) to \(valueFormat(hi))", bundle: .module)
        }
    }

    /// The series as the audio graph sees it: x is the point's time, so the tones are spaced by the
    /// real gaps in the data (a missing week sounds like a missing week), and each point speaks the
    /// same date string the hover tooltip shows.
    private var audioGraphPlan: AudioGraphPlan {
        AudioGraphPlan.series(
            title: accessibilityLabel ?? String(localized: "Trend", bundle: .module),
            xLabel: String(localized: "Date", bundle: .module),
            yLabel: accessibilityLabel ?? String(localized: "Value", bundle: .module),
            points: points.map {
                AudioGraphPoint(x: $0.date.timeIntervalSince1970,
                                y: $0.value,
                                label: "\(dateFormat($0.date)), \(valueFormat($0.value))")
            }
        )
    }

    /// The places a finger can stop at: every reading, and the gaps between them.
    private let spots: [ChartSpot]
    /// The dashed stretches across the short gaps, two ends each.
    private let bridges: [(id: String, ends: [TrendPoint])]

    /// The series with a new segment after every gap, so no line runs across one. The segment keeps its own name before
    /// the mark, which is what its colour goes by.
    public static func broken(_ points: [TrendPoint], at gaps: [ChartGapMark]) -> [TrendPoint] {
        guard !gaps.isEmpty else { return points }
        let ends = gaps.map(\.to).sorted()
        var passed = 0
        return points.map { p in
            while passed < ends.count, ends[passed] <= p.date.timeIntervalSince1970 { passed += 1 }
            return passed == 0 ? p : TrendPoint(date: p.date, value: p.value, segment: "\(p.segment)\(gapMark)\(passed)")
        }
    }

    private static let gapMark: Character = "\u{1F}"

    private static func base(_ segment: String) -> String { segment.split(separator: gapMark).first.map(String.init) ?? segment }

    /// The short gaps of a series as the two readings each lies between, for the dashes across them.
    public static func bridges(_ points: [TrendPoint], over gaps: [ChartGapMark]) -> [(id: String, ends: [TrendPoint])] {
        gaps.filter(\.isEstimated).compactMap { gap in
            guard let a = points.last(where: { $0.date.timeIntervalSince1970 <= gap.from }),
                  let b = points.first(where: { $0.date.timeIntervalSince1970 >= gap.to }), a.segment == b.segment else { return nil }
            return (id: "gap \(gap.from)", ends: [a, b])
        }
    }

    /// The unbroken run of readings a moment belongs to, as a line's series: how many gaps lie before it.
    public static func stretch(_ date: Date, over gaps: [ChartGapMark]) -> String {
        "\(gaps.reduce(0) { $0 + ($1.to <= date.timeIntervalSince1970 ? 1 : 0) })"
    }

    /// What is said about a place: every line's value where several share the plot.
    private func reading(at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index]
        let when = dateFormat(Date(timeIntervalSince1970: spot.at))
        guard let value = spot.value else { return ChartReading(value: "", when: when, note: spot.note) }
        if segmentColors != nil, spot.point != nil {
            let shared = points.filter { $0.date.timeIntervalSince1970 == spot.at }
            return ChartReading(value: shared.map { valueFormat($0.value) }.joined(separator: " · "), when: when, note: spot.note)
        }
        return ChartReading(value: valueFormat(value), when: when, note: spot.note)
    }

    /// PERF: a 365-day (or longer) series feeds Swift Charts hundreds of LineMark/AreaMark vertices, each
    /// catmullRom-interpolated — far more than the ~360pt plot has pixels, so most are sub-pixel and pure
    /// draw cost. `displayPoints` is the point set actually handed to the marks: full resolution up to a
    /// threshold, else min/max-per-bucket down to roughly the plot pixel width. Min/max bucketing keeps
    /// every visible peak and trough, so the rendered line is pixel-identical on a normal-width chart.
    /// Computed ONCE in `init` (not per body/hover eval), so it's memoized on `points`; hover / now-cap /
    /// accessibility stay on the full-resolution `points` so those readouts are unchanged.
    private let displayPoints: [TrendPoint]

    private static let sharedDateFormatter: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEdMMM"); return f
    }()

    /// Default tooltip date format (weekday, day and month in the reader's order), exposed so it can seed the
    /// `dateFormat` default argument.
    public static func defaultDateString(_ date: Date) -> String {
        sharedDateFormatter.string(from: date)
    }

    /// Axis text: 12 points in the new design, so four values stay legible beside a plot.
    static var axisFont: Font { ChartLook.isOn ? StrandFont.caption : StrandFont.footnote }
    private static var axisInk: Color { ChartLook.isOn ? StrandPalette.textSecondary : StrandPalette.textTertiary }

    private static func axisNumberLabel(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    /// The place under a chart-local x, using the proxy to map back.
    private func place(toX x: CGFloat, proxy: ChartProxy, plot: CGRect) -> Int? {
        guard let date: Date = proxy.value(atX: min(max(x - plot.minX, 0), plot.width)) else { return nil }
        return ChartReadingMath.spot(at: date.timeIntervalSince1970, in: spots)
    }

    /// The days the x-axis marks, so the marks and their label format agree about which days are shown.
    ///
    /// Spans `displayPoints`, the set the marks are actually built from, rather than `points`. Bucketing
    /// keeps the extremes, so the two agree today; deriving the axis from a collection the chart is not
    /// drawing is the kind of thing that stops being true quietly.
    private var axisDays: [Date] {
        let days = displayPoints.map(\.date)
        guard let window else { return ChartAxisDays.spanning(days) }
        return ChartAxisDays.spanning([window.lowerBound] + days.filter(window.contains) + [window.upperBound])
    }

    // Map data values onto the unit interval for gradient stops.
    private func unit(_ value: Double) -> Double {
        let lo = valueRange.lowerBound, hi = valueRange.upperBound
        guard hi > lo else { return 0 }
        return min(max((value - lo) / (hi - lo), 0), 1)
    }

    // A vertical gradient keyed to the value axis so the stroke color tracks value.
    /// This segment's stroke: its own colour when the caller named one, the value gradient otherwise.
    /// Returning `AnyShapeStyle` keeps both branches assignable to one `foregroundStyle`.
    private func color(for segment: String) -> AnyShapeStyle {
        if let color = segmentColors?[Self.base(segment)] { return AnyShapeStyle(color) }
        // One tone carries no value, so in the new design it tells the time instead: light then, full now.
        if let singleTone { return AnyShapeStyle(ChartLook.overTime(singleTone)) }
        return AnyShapeStyle(valueGradient)
    }

    private var singleTone: Color? { ChartLook.isOn ? ChartLook.singleTone(gradient) : nil }

    /// The colour of a reading: its place on the value scale, or the series' one tone.
    private func ink(at value: Double) -> Color {
        singleTone ?? StrandPalette.sample(stops: gradient.toStops(), at: unit(value))
    }

    /// The readings a line cannot show because no neighbour joins them. The new design marks only these and the newest.
    private var loneReadings: [TrendPoint] {
        hrGapRuns(segments: displayPoints.map(\.segment)).filter { $0.count == 1 }.map { displayPoints[$0.lowerBound] }
    }

    /// The newest reading of the chart, or of each measurement where several share the plot.
    private var newestReadings: [TrendPoint] {
        guard let segmentColors else { return points.last.map { [$0] } ?? [] }
        return segmentColors.keys.sorted().compactMap { key in points.last { $0.segment == key } }
    }

    /// A bar's strength: the newest day in full, the days before it quieter.
    private func barOpacity(_ p: TrendPoint) -> Double {
        !ChartLook.isOn || p.date == displayPoints.last?.date ? 1 : ChartLook.past
    }

    private var valueGradient: LinearGradient {
        LinearGradient(gradient: gradient, startPoint: .bottom, endPoint: .top)
    }

    /// The Y domain actually applied to the axis + plot clip: the explicit `yDomain` when a caller
    /// supplied one (e.g. a data-fitted axis with top headroom), else the gradient's `valueRange`.
    /// Exposed internally so a unit test can pin the resolution without rendering the chart.
    var resolvedYDomain: ClosedRange<Double> { yDomain ?? valueRange }

    /// Headroom above the top grid line when bar values are shown: enough for a 9 pt label over a bar
    /// that reaches the top line at the steps chart's height.
    static let barValueHeadroom = 1.12

    /// `resolvedYDomain`, floored at (or below) 0 in bar mode so a `BarMark`'s length stays
    /// proportional to its value — see the `.chartYScale` comment in `body` for why. Line mode is
    /// unaffected. Exposed internally alongside `resolvedYDomain` for the same test-without-rendering
    /// reason.
    var plotYDomain: ClosedRange<Double> {
        if let step = yAxisStep, step > 0 {
            let top = max(step, ceil((points.map(\.value).max() ?? 0) / step) * step)
            // Bar values are drawn above their bars, so the tallest one needs room inside the plot.
            // That room is data-space headroom, not a resized plot area: see `.chartPlotStyle` in `body`.
            return 0...(showsBarValues ? top * Self.barValueHeadroom : top)
        }
        return showsBars ? min(0, resolvedYDomain.lowerBound)...resolvedYDomain.upperBound : resolvedYDomain
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
        if showsHover, sharedReader == nil {
            ChartReadout(reader, rest: spots.lastIndex { $0.point != nil }, reading: reading(at:))
        }
        Chart {
            if let normalBand {
                RectangleMark(yStart: .value("Normal low", normalBand.lowerBound),
                              yEnd: .value("Normal high", normalBand.upperBound))
                    // Chrome behind the line: the theme's chart range tint (`palette.chartRange`) where it has one.
                    .foregroundStyle(ThemePalette.chartRange(or: StrandPalette.statusPositive).opacity(ChartLook.isOn ? ChartLook.range : 0.12))
            } else if let baselineValue {
                RuleMark(y: .value("Baseline", baselineValue))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(.secondary.opacity(0.45))
            }
            if let boundaryDate {
                RuleMark(x: .value("Date", boundaryDate))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .foregroundStyle(StrandPalette.textSecondary)
            }
            if showsBars {
                // Bar mode: one BarMark per (down-sampled) sample, from the baseline, coloured by SAMPLING
                // the ramp at the bar's own value — so the colour ENCODES the value (a low bar reads red, a
                // high bar green), the same rule the point marks use. A vertical bottom→top gradient per bar
                // looked identical on every bar and encoded nothing (redesign bug §1). The line, area and
                // point marks are all replaced. The same `displayPoints` feed it, so a dense window is
                // min/max-bucketed to the vertex budget exactly as the line is; the reading, the axes, the domain
                // and accessibility are unchanged (they read the full `points`).
                ForEach(displayPoints) { p in
                    BarMark(
                        x: .value("Date", p.date),
                        y: .value("Value", p.value)
                    )
                    // Colour ENCODES the value, sampled at the bar's own height — see the comment above.
                    .foregroundStyle(ink(at: p.value))
                    .cornerRadius(min(ChartLook.barRadius(or: 2), max(0, CGFloat(p.value / max(1, plotYDomain.upperBound)) * height * 0.2)))
                    .opacity(barOpacity(p))
                    .annotation(position: .top, spacing: 3) {
                        if showsBarValues {
                            Text(p.value.formatted(.number.precision(.fractionLength(0))))
                                .font(.system(size: 9, weight: .medium)).monospacedDigit()
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                }
            } else {
                if showsArea {
                    ForEach(displayPoints) { p in
                        AreaMark(
                            x: .value("Date", p.date),
                            y: .value("Value", p.value),
                            series: .value("Segment", p.segment)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    (segmentColors?[Self.base(p.segment)] ?? ink(at: averageValue))
                                        .opacity(ChartLook.isOn ? ChartLook.floor : 0.28),
                                    Color.clear
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                    }
                }
                ForEach(displayPoints) { p in
                    LineMark(
                        x: .value("Date", p.date),
                        y: .value("Value", p.value),
                        series: .value("Segment", p.segment)
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(ChartLook.line(or: 2.5))
                    .foregroundStyle(color(for: p.segment))
                    .alignsMarkStylesWithPlotArea(singleTone != nil)
                }
                // A short gap, from reading to reading in the theme's mark for an estimate. A longer one stays empty.
                ForEach(bridges, id: \.id) { bridge in
                    ForEach(bridge.ends) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Value", p.value), series: .value("Segment", bridge.id))
                            .lineStyle(ChartLook.isOn ? ChartLook.estimated() : StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 5]))
                            .foregroundStyle((segmentColors?[p.segment] ?? ink(at: p.value)).opacity(0.7))
                    }
                }
                // The overlay line. `series:` is LOAD-BEARING: Swift Charts groups marks by their
                // series identity, and without a distinct one it would join the last primary point to
                // the first overlay point and draw a single zig-zag through both. Dashed and flat-
                // coloured so it reads as a derived line over the measurements, not a second metric.
                ForEach(overlayPoints) { p in
                    LineMark(
                        x: .value("Date", p.date),
                        y: .value("Value", p.value),
                        series: .value("Series", "overlay")
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 3]))
                    .foregroundStyle(overlayColor)
                }
                // 18pt dots are invisible on dense series (e.g. a 365-day year) but still cost the
                // GPU a mark each — hide them past a threshold; the line carries the data there. The gate
                // stays on the full `points.count` (≤60 is never downsampled, so displayPoints == points).
                if ChartLook.isOn {
                    ForEach(loneReadings) { p in
                        PointMark(x: .value("Date", p.date), y: .value("Value", p.value))
                            .symbolSize(18)
                            .foregroundStyle(segmentColors?[Self.base(p.segment)] ?? ink(at: p.value))
                    }
                } else if points.count <= 60 {
                    ForEach(displayPoints) { p in
                        PointMark(
                            x: .value("Date", p.date),
                            y: .value("Value", p.value)
                        )
                        .symbolSize(18)
                        .foregroundStyle(StrandPalette.sample(stops: gradient.toStops(), at: unit(p.value)))
                    }
                }
            }
        }
        // Domain drives BOTH the axis extent and the plot clip. A caller that wants a top-of-range
        // peak (and the top axis label) to clear the clip passes a `yDomain` whose upper bound sits a
        // little above the data — pure data-space headroom, so no macOS14/iOS17 plot-dimension endPadding
        // API is needed (#974). The value→color gradient still keys off `valueRange`, unchanged.
        // Bars must read from a zero baseline to be truthful: a BarMark's length is only proportional to
        // its value when 0 is in the domain. The LINE uses a data-FITTED domain (often non-zero — e.g. an
        // RHR window of ~48…61) to show variation; reusing that for bars would float every bar near full
        // height with the real differences squashed into the top. So in bar mode we drop the floor to 0
        // (or below, should a caller ever plot negatives), matching Android's zero-based BarChart. The
        // upper bound (with the caller's headroom) is unchanged, so the line's domain is untouched.
        .chartYScale(domain: plotYDomain)
        // Clip the plot to its own bounds. The curves are monotone since 2026-11: a catmullRom line rose
        // above two weigh-ins and fell below the next, drawing a weight nobody had. The clip stays, because
        // an extreme can still sit on the edge, and it once guarded that overshoot on sharp turns, and the AreaMark gradient is drawn UNCLIPPED — so on a spiky HR curve the
        // rose fill bled down the page behind the cards below the chart. Clipping the plot area bounds
        // every mark (line, area, points, overshoot) to the chart rectangle.
        //
        // The plot area is never resized for bar values. Padding it for them sent Swift Charts into an
        // endless layout pass inside the steps detail's scroll view on iPhone: choosing W, the one range
        // that shows bar values there, froze the app at full CPU. `plotYDomain` makes the room instead.
        .chartPlotStyle { plotArea in
            plotArea.clipped()
                // Drawn in from the left on first appearance (new design): the line reads as time passing.
                .mask(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().frame(width: geo.size.width * revealed)
                    }
                }
        }
        .onAppear {
            guard revealed < 1 else { return }
            if chartReduceMotion { revealed = 1 } else {
                withAnimation(.easeOut(duration: 0.75)) { revealed = 1 }
            }
        }
        // Marks are pinned to WHOLE DAYS, not asked for by count (#2431-style label smear on Trends).
        //
        // `.automatic(desiredCount: 5)` is free to choose the stride that best fits the count, and over a
        // short window the best fit is sub-day: several marks then land inside one calendar day, the label
        // formats each to a date, and the axis prints "Sep 21" twice over itself. What the screenshot
        // shows is not crowding but DUPLICATION, which is why more room would not have helped.
        //
        // Naming the days outright makes a duplicate structurally impossible: the marks are distinct
        // start-of-day instants, so no two can format to the same date, whatever the window. The explicit
        // day-only format keeps a mark from ever printing a time as well.
        .chartXAxis {
            AxisMarks(values: axisDays) { _ in
                if !ChartLook.isOn { AxisGridLine().foregroundStyle(StrandPalette.hairline.opacity(0.4)) }
                AxisValueLabel(format: ChartAxisDays.labelFormat(for: axisDays))
                    .foregroundStyle(Self.axisInk)
                    .font(Self.axisFont)
            }
        }
        .modifier(WorkoutTimeAxisModifier(workoutTimeAxis))
        .modifier(WindowScale(window: window))
        .chartYAxis {
            if let step = yAxisStep, step > 0 {
                AxisMarks(position: .leading, values: Array(stride(from: 0.0, through: plotYDomain.upperBound, by: step))) { value in
                    if let number = value.as(Double.self), number > 0, number < plotYDomain.upperBound {
                        AxisGridLine(stroke: ChartLook.isOn ? ChartLook.grid : StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            .foregroundStyle(ChartLook.isOn ? StrandPalette.hairline : StrandPalette.textSecondary.opacity(0.45))
                    }
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(TrendChart.axisNumberLabel(number))
                                .font(Self.axisFont).foregroundStyle(Self.axisInk)
                        }
                    }
                }
            } else {
            AxisMarks(position: .leading, values: .automatic(desiredCount: ChartLook.isOn ? 3 : 4)) { value in
                AxisGridLine(stroke: ChartLook.grid)
                    .foregroundStyle(StrandPalette.hairline.opacity(ChartLook.isOn ? 1 : 0.4))
                if let yAxisLabel, let raw = value.as(Double.self) {
                    AxisValueLabel {
                        Text(verbatim: yAxisLabel(raw))
                    }
                    .foregroundStyle(Self.axisInk)
                    .font(Self.axisFont)
                } else {
                    AxisValueLabel().foregroundStyle(Self.axisInk)
                        .font(Self.axisFont)
                }
            }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotRectCompat(in: geo)
                ZStack(alignment: .topLeading) {
                    if showsHover {
                        ChartReadMark(reader, height: plot.maxY) { index in
                            guard spots.indices.contains(index),
                                  let px = proxy.position(forX: Date(timeIntervalSince1970: spots[index].at)) else { return nil }
                            let value = spots[index].value
                            return (px + plot.minX, value.flatMap { proxy.position(forY: $0) }.map { $0 + plot.minY },
                                    value.map(ink(at:)) ?? .clear)
                        }
                    }

                    // "Now" end-cap on the latest point (#458). Positioned with the SAME proxy mapping the
                    // line uses (position(forX:/forY:) + plot origin), so it lands exactly on the curve —
                    // not via a sibling overlay guessing the axis insets, which floated it left/below.
                    if ChartLook.isOn {
                        if !showsBars {
                            ForEach(newestReadings, id: \.segment) { last in
                                if let px = proxy.position(forX: last.date), let py = proxy.position(forY: last.value),
                                   py >= 0, py <= plot.height {
                                    let at = CGPoint(x: px + plot.minX, y: py + plot.minY)
                                    ChartEndDot(color: segmentColors?[last.segment] ?? nowCapColor ?? ink(at: last.value))
                                        .position(at)
                                }
                            }
                            .opacity(revealed)
                        }
                    } else if !showsBars, let capColor = nowCapColor, let last = points.last,
                       let px = proxy.position(forX: last.date),
                       let py = proxy.position(forY: last.value) {
                        NowCapDot(color: capColor)
                            .position(x: px + plot.minX, y: py + plot.minY)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .modifier(ReadableIf(on: showsHover, reader: reader, count: spots.count) {
                    place(toX: $0.x, proxy: proxy, plot: plot)
                })
            }
        }
        .frame(height: height)
        // NOTE: no outer `.clipped()` here. The PLOT is already clipped to its own bounds by
        // `.chartPlotStyle { plotArea.clipped() }` above (that's what contains the catmullRom overshoot +
        // the unclipped AreaMark bleed). An additional clip on the WHOLE chart also cropped the axis-label
        // gutter — cutting the top y-axis value (e.g. "90") in half and clipping the first/last x-axis
        // labels ("Apr 19"…"May") at the frame edges (#1019). Dropping it lets Swift Charts render the
        // reserved label regions in full; the marks stay contained by the plot clip, so nothing bleeds.
        // Collapse the Charts marks (line/area/points) into ONE meaningful VoiceOver element instead
        // of letting VoiceOver walk raw per-mark axis values with no series context. The decorative
        // stacked under-glow copy (showsHover:false, no label) is hidden so the same series isn't
        // double-announced; the crisp interactive copy passes showsHover:true (default) and speaks.
        // Swiping up and down on it steps through the readings one by one, in the words the figure above uses.
        .chartSteps(reader, count: spots.count, summary: a11ySummary, reading: reading(at:))
        .accessibilityLabel(accessibilityLabel.map(Text.init) ?? Text("Trend", bundle: .module))
        .accessibilityHidden(!showsHover && accessibilityLabel == nil)
        // …and, past the one-line summary, the series itself: VoiceOver's rotor gains an Audio Graph
        // that plays the trend as pitch over time and steps point by point. Built from the full-
        // resolution `points`, not `displayPoints` — the downsample exists to spare the GPU vertices
        // it cannot resolve, which is no reason to hide readings from someone listening to them.
        .audioGraph(audioGraphPlan)
        }
        .onChangeCompat(of: points.map(\.date)) { _ in reader.end() }
    }
}

/// The x scale of the large view's closer look.
private struct WindowScale: ViewModifier {
    let window: ClosedRange<Date>?

    func body(content: Content) -> some View {
        if let window { content.chartXScale(domain: window) } else { content }
    }
}

/// A chart that only decorates (`showsHover` off) takes no touches at all.
struct ReadableIf: ViewModifier {
    let on: Bool
    let reader: ChartReader
    let count: Int
    let place: (CGPoint) -> Int?

    func body(content: Content) -> some View {
        if on { content.chartReadable(reader, count: count, place: place) } else { content }
    }
}

// MARK: - Chart downsampling (pure)
//
// Reduces a dense point series to roughly the plot's pixel width BEFORE it reaches Swift Charts, so the
// GPU draws ~one vertex per pixel instead of hundreds it can't resolve. Uses MIN/MAX-per-bucket: each
// bucket contributes its lowest and highest sample (in time order), so every visible peak and trough
// survives and the rendered envelope is identical at normal chart widths. First and last points are
// always kept so the line spans the full domain. Pure + deterministic — same input → same output.

public enum ChartDownsample {
    /// Above this many points we downsample; at or below it the series is passed through untouched (so
    /// the common 7/30/90-day trends and the ≤60-point dotted series are byte-for-byte unchanged).
    public static let markThreshold = 120
    /// Target drawn-vertex budget — a touch above a typical ~360pt plot so the line stays crisp.
    public static let targetVertices = 400

    /// Min/max-bucketed copy of `points` when it exceeds `threshold`, else `points` unchanged.
    /// Assumes `points` is already sorted by date (both chart callers sort in their init).
    public static func minMaxBucketed(_ points: [TrendPoint], threshold: Int, targetCount: Int) -> [TrendPoint] {
        minMaxBucketed(points, threshold: threshold, targetCount: targetCount,
                       date: { $0.date }, value: { $0.value })
    }

    /// Generic form of the same algorithm, keyed by caller-supplied `date`/`value` accessors instead of
    /// `TrendPoint`'s own properties. `ChartDownsample` used to be internal-by-default and `TrendPoint`-only,
    /// so a chart type living outside this package (an app-target screen) couldn't call it and instead
    /// hand-duplicated the algorithm for its own point type (see `CompareView.Model.minMaxBucketed`, which
    /// predates this generic form and documents the mirroring). This overload is `public` and generic so
    /// new app-target chart types can share the ONE implementation instead of adding a third copy.
    /// Pure + deterministic; identical behaviour to the `TrendPoint` overload when `date`/`value` project
    /// the same fields it does.
    public static func minMaxBucketed<Point>(
        _ points: [Point],
        threshold: Int,
        targetCount: Int,
        date: (Point) -> Date,
        value: (Point) -> Double
    ) -> [Point] {
        let n = points.count
        guard n > threshold, n > 2, targetCount >= 4 else { return points }

        // Reserve the first and last; bucket the interior. Each bucket yields up to 2 vertices (min+max),
        // so aim for ~targetCount/2 buckets to land near the vertex budget.
        let first = points[0]
        let last = points[n - 1]
        let interior = n - 2
        let bucketCount = max(1, (targetCount - 2) / 2)
        guard bucketCount < interior else { return points }

        var out: [Point] = []
        out.reserveCapacity(targetCount)
        out.append(first)

        var lastEmittedDate = date(first)
        for b in 0..<bucketCount {
            // Interior indices [1 ... n-2] split into `bucketCount` contiguous ranges.
            let lo = 1 + (b * interior) / bucketCount
            let hi = 1 + ((b + 1) * interior) / bucketCount // exclusive
            guard lo < hi else { continue }

            // Find the min-value and max-value samples in this bucket.
            var minIdx = lo, maxIdx = lo
            var i = lo + 1
            while i < hi {
                if value(points[i]) < value(points[minIdx]) { minIdx = i }
                if value(points[i]) > value(points[maxIdx]) { maxIdx = i }
                i += 1
            }

            // Emit the two extremes in chronological order, skipping duplicates (monotone bucket → one
            // point) and any whose date would not advance (keeps `id: Date` unique for ForEach).
            let lowFirst = minIdx <= maxIdx
            let aIdx = lowFirst ? minIdx : maxIdx
            let bIdx = lowFirst ? maxIdx : minIdx
            for idx in [aIdx, bIdx] {
                let p = points[idx]
                let d = date(p)
                if d > lastEmittedDate {
                    out.append(p)
                    lastEmittedDate = d
                }
            }
        }

        if date(last) > lastEmittedDate { out.append(last) }
        return out
    }
}

// MARK: - Gradient → stops bridge

extension Gradient {
    /// Reconstruct ordered stops from a Gradient. SwiftUI does not expose `.stops`
    /// directly on all paths, so we use the public `stops` mirror when present.
    func toStops() -> [Gradient.Stop] {
        // `Gradient.stops` is public on macOS 13+; expose for our sampler.
        self.stops
    }
}

#if DEBUG
private func sampleTrend(days: Int, base: Double, swing: Double) -> [TrendPoint] {
    let cal = Calendar.current
    let today = Date()
    return (0..<days).map { i in
        let date = cal.date(byAdding: .day, value: -(days - 1 - i), to: today)!
        let v = base + swing * sin(Double(i) / 3.0) + Double((i * 17) % 9) - 4
        return TrendPoint(date: date, value: max(0, v))
    }
}

#Preview("TrendChart — recovery") {
    VStack(alignment: .leading, spacing: 12) {
        Text("Recovery — 30 days").strandOverline()
        Text("Hover the line: crosshair + dot + date/value tooltip.")
            .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
        TrendChart(points: sampleTrend(days: 30, base: 62, swing: 22))
    }
    .padding(28)
    .frame(width: 720, height: 340)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}

#Preview("TrendChart — HRV") {
    VStack(alignment: .leading, spacing: 12) {
        Text("HRV (ms) — 30 days").strandOverline()
        Text("Hover to read each day's HRV in ms.")
            .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
        TrendChart(
            points: sampleTrend(days: 30, base: 58, swing: 14),
            gradient: StrandPalette.recoveryGradient,
            valueRange: 20...100,
            showsArea: true,
            valueFormat: { "\(Int($0.rounded())) ms" }
        )
    }
    .padding(28)
    .frame(width: 720, height: 340)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}
#endif

// MARK: - Draw-in

/// A chart's plot drawn in from the left on its first appearance under the new design, the motion every
/// trend line there shares. Fully drawn at once in the shipped design and under Reduce Motion.
public struct ChartDrawIn: ViewModifier {
    @State private var revealed: CGFloat = NoopVisualStyle.skin == .forge ? 0 : 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func body(content: Content) -> some View {
        content
            .mask(alignment: .leading) {
                GeometryReader { geo in Rectangle().frame(width: geo.size.width * revealed) }
            }
            .onAppear {
                guard revealed < 1 else { return }
                if reduceMotion { revealed = 1 } else {
                    withAnimation(.easeOut(duration: 0.75)) { revealed = 1 }
                }
            }
    }
}
#endif
