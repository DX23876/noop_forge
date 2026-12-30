#if !os(watchOS)
// OverviewHRChart is a Swift Charts view with .onContinuousHover / MagnificationGesture pan-zoom
// (none available on watchOS); the watch never shows it, so the whole file is excluded there.
import SwiftUI
import Charts

// MARK: - Overview HR Chart (§ Today — day-in-review)
//
// The Today screen's 24h heart-rate line, annotated like WHOOP's "Overview HR":
// the warm HR curve overlaid with a sleep band, a recovery marker at wake, a
// strain marker at "now", and a sport glyph at each workout's HR peak. The line +
// hover affordance mirror `TrendChart`; this view adds the marker layers and pins
// the x-axis to the HR window so markers never stretch the timeline.
//
// Colours stay in NOOP's Titanium & Gold language (burnt-orange HR line, gold
// recovery, amber strain, blue sleep) rather than copying WHOOP's blue. Tokens
// only — never hardcode hex.

public struct OverviewHRChart: View {

    /// The sleep period to shade as a band, with an optional corner label (e.g. duration "6:06").
    public struct SleepSpan: Sendable {
        public var start: Date
        public var end: Date
        public var label: String?
        public init(start: Date, end: Date, label: String? = nil) {
            self.start = start; self.end = end; self.label = label
        }
    }

    /// A workout window; the sport glyph is placed at the HR peak inside [start, end].
    public struct WorkoutSpan: Identifiable, Sendable {
        public let id = UUID()
        public var start: Date
        public var end: Date
        public var symbol: String          // SF Symbol (see `sportSymbol`)
        public init(start: Date, end: Date, symbol: String) {
            self.start = start; self.end = end; self.symbol = symbol
        }
    }

    /// A labelled vertical marker pinned to a moment in the day (recovery at wake, strain at now).
    public struct EdgeMarker: Sendable {
        public var date: Date
        public var label: String
        public var color: Color
        public var alignment: HorizontalAlignment
        public init(date: Date, label: String, color: Color, alignment: HorizontalAlignment = .leading) {
            self.date = date; self.label = label; self.color = color; self.alignment = alignment
        }
    }

    public var points: [TrendPoint]
    public var sleep: SleepSpan?
    public var workouts: [WorkoutSpan]
    public var recovery: EdgeMarker?
    public var effort: EdgeMarker?
    public var gradient: Gradient
    /// When set, the curve is coloured on the pulse scale (`StrandPalette.pulseGradient`): bpm → level 0...5
    /// from the wearer's zones (`HeartRateColorScale`). Overrides `gradient` for the line and its fill.
    public var pulseLevel: ((Double) -> Double)?
    /// A dashed line at the resting pulse, when set.
    public var restingLine: Double?
    /// A dot and its value on the highest point of the curve.
    public var marksPeak: Bool
    public var valueRange: ClosedRange<Double>
    /// Explicit x-axis window. When set, the axis spans exactly this range (so missing data shows as
    /// empty space); when nil, the axis is derived from the data extent.
    public var xRange: ClosedRange<Date>?
    public var height: CGFloat
    public var showsHover: Bool
    /// The silences of the curve (`ChartGapRule` in the core): it breaks at each, a short one is bridged in dashes.
    public var gaps: [ChartGapMark]
    /// One more curve over this one, on its own scale at the trailing edge.
    public var companion: ChartCompanion?
    /// Whose place the reading takes: a caller that shows it itself hands its own in. Without one the chart keeps a
    /// figure of its own above the plot.
    private let sharedReader: ChartReader?
    @StateObject private var ownReader = ChartReader()
    private var reader: ChartReader { sharedReader ?? ownReader }
    public var valueFormat: (Double) -> String
    public var dateFormat: (Date) -> String

    /// Deep-Timeline zoom/pan window. When bound (Deep Timeline only), it OVERRIDES `xRange`/data extent
    /// as the visible x-domain, and pinch-magnify (iOS) / scroll-to-zoom (macOS) + drag-pan mutate it.
    /// `bounds` is the full clamp the window can never escape (the day's full extent). nil on every other
    /// call site, so the existing static chart is byte-for-byte unchanged.
    @Binding public var zoomDomain: ClosedRange<Date>?
    public var zoomBounds: ClosedRange<Date>?

    /// Tint for the workout glyph badges (NOOP's warm strain accent by default).
    public var workoutTint: Color

    private let averageValue: Double
    @Environment(\.locale) private var locale

    public init(
        points: [TrendPoint],
        sleep: SleepSpan? = nil,
        workouts: [WorkoutSpan] = [],
        recovery: EdgeMarker? = nil,
        effort: EdgeMarker? = nil,
        gradient: Gradient = Gradient(colors: [StrandPalette.metricRose.opacity(0.55), StrandPalette.metricRose]),
        pulseLevel: ((Double) -> Double)? = nil,
        restingLine: Double? = nil,
        marksPeak: Bool = false,
        valueRange: ClosedRange<Double> = 40...120,
        xRange: ClosedRange<Date>? = nil,
        height: CGFloat = 220,
        showsHover: Bool = true,
        workoutTint: Color = StrandPalette.strain033,
        zoomDomain: Binding<ClosedRange<Date>?> = .constant(nil),
        zoomBounds: ClosedRange<Date>? = nil,
        valueFormat: @escaping (Double) -> String = { String(Int($0.rounded())) },
        dateFormat: @escaping (Date) -> String = { TrendChart.defaultDateString($0) },
        gaps: [ChartGapMark] = [],
        companion: ChartCompanion? = nil,
        reader: ChartReader? = nil
    ) {
        let sorted = points.sorted { $0.date < $1.date }
        self.points = sorted
        self.sleep = sleep
        self.workouts = workouts
        self.recovery = recovery
        self.effort = effort
        self.gradient = gradient
        self.pulseLevel = pulseLevel
        self.restingLine = restingLine
        self.marksPeak = marksPeak
        self.valueRange = valueRange
        self.xRange = xRange
        self.height = height
        self.showsHover = showsHover
        self.gaps = gaps
        self.companion = companion
        self.sharedReader = reader
        self.workoutTint = workoutTint
        self._zoomDomain = zoomDomain
        self.zoomBounds = zoomBounds
        self.valueFormat = valueFormat
        self.dateFormat = dateFormat
        self.averageValue = sorted.isEmpty
            ? valueRange.lowerBound
            : sorted.map(\.value).reduce(0, +) / Double(sorted.count)
        // Deep Timeline (the only caller that supplies `zoomBounds`) draws twice as many points, so its line stays
        // crisp; the read-out still finds every one of its per-minute readings in `points`. The default-binding case
        // here is `zoomBounds == nil`, so the static Today chart draws fewer. `zoomBounds` is the stable
        // discriminator (set once, never toggles) — unlike the live `zoomDomain`, nil until the user first zooms.
        self.displayPoints = TrendChart.broken((zoomBounds != nil)
            ? ChartDownsample.minMaxBucketed(sorted, threshold: 2 * ChartDownsample.targetVertices,
                                             targetCount: 2 * ChartDownsample.targetVertices)
            : ChartDownsample.minMaxBucketed(sorted, threshold: ChartDownsample.markThreshold,
                                             targetCount: ChartDownsample.targetVertices), at: gaps)
        self.bridges = TrendChart.bridges(sorted, over: gaps)
        self.spots = showsHover ? ChartReadingMath.spots(sorted.map { ($0.date.timeIntervalSince1970, $0.value) }, gaps: gaps) : []
    }

    private let spots: [ChartSpot]
    private let bridges: [(id: String, ends: [TrendPoint])]
    /// The zoom window captured at the start of a magnify/drag gesture, so the gesture is applied
    /// against a stable anchor instead of compounding each frame.
    @State private var gestureAnchorDomain: ClosedRange<Date>? = nil
    /// The plot's place in the chart, right of the value axis.
    @State private var plotFrame: CGRect = .zero
    /// PERF: the 24h HR line can carry hundreds of samples — more than the ~360pt plot has pixels, so most
    /// are sub-pixel pure draw cost. This is the point set actually handed to the line/area marks:
    /// min/max-per-bucket down to ~the plot pixel width (twice that in the Deep Timeline). Min/max bucketing keeps every visible spike, so
    /// the static Today chart is pixel-identical. Computed ONCE in `init` (not per body/hover eval) so
    /// it's memoized on `points`; hover / markers / accessibility stay on the full `points`.
    private let displayPoints: [TrendPoint]

    /// Smallest zoom window we allow (3 minutes): it always holds two whole minutes to read the time by.
    public static let minZoomSpan: TimeInterval = 180

    // MARK: Zoom / pan math (pure, testable in isolation)

    /// The visible domain after scaling `base` about `anchorFraction` (0…1 across the window) by
    /// `scale` (>1 zooms in), clamped into `bounds` and floored at `minZoomSpan`. Pure.
    public static func zoomed(_ base: ClosedRange<Date>, scale: Double, anchorFraction: Double,
                              bounds: ClosedRange<Date>, minSpan: TimeInterval = minZoomSpan) -> ClosedRange<Date> {
        let lo = base.lowerBound.timeIntervalSince1970
        let hi = base.upperBound.timeIntervalSince1970
        let span = hi - lo
        guard span > 0, scale > 0 else { return base }
        let pivot = lo + span * min(max(anchorFraction, 0), 1)
        let boundsSpan = bounds.upperBound.timeIntervalSince1970 - bounds.lowerBound.timeIntervalSince1970
        let newSpan = min(max(span / scale, minSpan), max(boundsSpan, minSpan))
        var newLo = pivot - (pivot - lo) * (newSpan / span)
        var newHi = newLo + newSpan
        // Clamp inside bounds, preserving span.
        if newLo < bounds.lowerBound.timeIntervalSince1970 {
            newLo = bounds.lowerBound.timeIntervalSince1970; newHi = newLo + newSpan
        }
        if newHi > bounds.upperBound.timeIntervalSince1970 {
            newHi = bounds.upperBound.timeIntervalSince1970; newLo = newHi - newSpan
        }
        newLo = max(newLo, bounds.lowerBound.timeIntervalSince1970)
        return Date(timeIntervalSince1970: newLo)...Date(timeIntervalSince1970: max(newLo + 1, newHi))
    }

    /// Where across the plot (0…1) a pinch at `x` started, both in the chart's own coordinates. The value axis left
    /// of the plot is not part of the window. The middle while the plot has not been measured. Pure.
    static func pinchFraction(x: CGFloat, plot: CGRect) -> Double {
        guard plot.width > 0 else { return 0.5 }
        return Double(min(max((x - plot.minX) / plot.width, 0), 1))
    }

    // MARK: Annotation scoping (pure, testable in isolation)

    /// The single sleep to band for a visible window: the candidate that fills MOST of it — the main night,
    /// never an afternoon nap. By its whole length instead, a day whose next night was longer drew that night
    /// at its right edge and left out the one that ended in the morning.
    /// Extracted pure so the Deep Timeline's annotation parity (#979 spin-off) is headless-testable.
    /// Overlap is half-open-ish like Today's filter: a sleep ending exactly at the window start (or
    /// starting exactly at its end) does NOT count — it contributes zero visible band.
    public static func mainSleep(_ candidates: [SleepSpan], overlapping window: ClosedRange<Date>) -> SleepSpan? {
        candidates
            .filter { $0.end > window.lowerBound && $0.start < window.upperBound }
            .max(by: { inside($0, window) < inside($1, window) })
    }

    private static func inside(_ sleep: SleepSpan, _ window: ClosedRange<Date>) -> TimeInterval {
        min(sleep.end, window.upperBound).timeIntervalSince(max(sleep.start, window.lowerBound))
    }

    /// The workout spans overlapping a visible window (a glyph for an out-of-window workout would be
    /// clamp-dragged to the plot edge and lie about its time). Edge-touching spans are kept — mirrors
    /// the classic Today's inclusive workout filter. Order preserved. Pure.
    public static func workouts(_ candidates: [WorkoutSpan], overlapping window: ClosedRange<Date>) -> [WorkoutSpan] {
        candidates.filter { $0.end >= window.lowerBound && $0.start <= window.upperBound }
    }

    /// The visible domain after panning `base` by `deltaSeconds`, clamped into `bounds` (span preserved). Pure.
    public static func panned(_ base: ClosedRange<Date>, deltaSeconds: Double,
                              bounds: ClosedRange<Date>) -> ClosedRange<Date> {
        let lo = base.lowerBound.timeIntervalSince1970
        let hi = base.upperBound.timeIntervalSince1970
        let span = hi - lo
        var newLo = lo + deltaSeconds
        newLo = min(max(newLo, bounds.lowerBound.timeIntervalSince1970),
                    bounds.upperBound.timeIntervalSince1970 - span)
        newLo = max(newLo, bounds.lowerBound.timeIntervalSince1970)
        return Date(timeIntervalSince1970: newLo)...Date(timeIntervalSince1970: newLo + span)
    }

    // MARK: Geometry helpers

    /// The x-axis window. When the caller supplies `xRange` (e.g. a full calendar day for a past
    /// date), that wins — so a stretch with no samples reads as visible empty space rather than the
    /// axis silently collapsing to the data extent. Otherwise it's pinned to the HR data so markers
    /// (sleep onset the night before, etc.) can't stretch the timeline. Safe even for sparse input.
    private var xDomain: ClosedRange<Date> {
        // Deep Timeline: the bound zoom window wins over everything (it's what gestures drive).
        if let zoomDomain, zoomDomain.upperBound > zoomDomain.lowerBound { return zoomDomain }
        if let xRange, xRange.upperBound > xRange.lowerBound { return xRange }
        let lo = points.first?.date ?? Date(timeIntervalSince1970: 0)
        let hi = points.last?.date ?? lo.addingTimeInterval(3600)
        return hi > lo ? lo...hi : lo...lo.addingTimeInterval(3600)
    }

    /// The hard clamp a zoom/pan window may never escape: the caller-supplied bounds, else the data extent.
    private var zoomClampBounds: ClosedRange<Date> {
        if let zoomBounds, zoomBounds.upperBound > zoomBounds.lowerBound { return zoomBounds }
        if let xRange, xRange.upperBound > xRange.lowerBound { return xRange }
        let lo = points.first?.date ?? Date(timeIntervalSince1970: 0)
        let hi = points.last?.date ?? lo.addingTimeInterval(3600)
        return hi > lo ? lo...hi : lo...lo.addingTimeInterval(3600)
    }

    private func clampX(_ d: Date) -> Date {
        min(max(d, xDomain.lowerBound), xDomain.upperBound)
    }

    /// Map a value onto 0...1 over the value range, for the gradient stops.
    private func unit(_ value: Double) -> Double {
        let lo = valueRange.lowerBound, hi = valueRange.upperBound
        guard hi > lo else { return 0 }
        return min(max((value - lo) / (hi - lo), 0), 1)
    }

    private var valueGradient: LinearGradient {
        LinearGradient(gradient: lineGradient, startPoint: .bottom, endPoint: .top)
    }

    /// The line's gradient. On the pulse scale it spans the drawn curve's own lowest to highest value, since a
    /// gradient on a line mark covers the line's bounding box, not the axis.
    private var lineGradient: Gradient {
        guard let pulseLevel, let lo = displayPoints.map(\.value).min(),
              let hi = displayPoints.map(\.value).max() else { return gradient }
        return StrandPalette.pulseGradient(lo: lo, hi: hi, level: pulseLevel)
    }

    /// The highest point of the drawn curve (the latest one on a tie), for `marksPeak`.
    private var peakPoint: TrendPoint? {
        points.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.date < $1.date) })
    }

    /// The peak HR sample inside a workout window, where its glyph is anchored.
    private func peak(in w: WorkoutSpan) -> TrendPoint? {
        points
            .filter { $0.date >= w.start && $0.date <= w.end }
            .max(by: { $0.value < $1.value })
    }

    private func place(toX x: CGFloat, proxy: ChartProxy, plot: CGRect) -> Int? {
        guard let date: Date = proxy.value(atX: min(max(x - plot.minX, 0), plot.width)) else { return nil }
        return ChartReadingMath.spot(at: date.timeIntervalSince1970, in: spots)
    }

    private func reading(at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index], date = Date(timeIntervalSince1970: spot.at)
        let note = [spot.note, companion?.said(at: date)].compactMap { $0 }.joined(separator: " · ")
        guard let value = spot.value else { return ChartReading(value: "", when: dateFormat(date), note: note) }
        return ChartReading(value: valueFormat(value), when: dateFormat(date), note: note.isEmpty ? nil : note)
    }

    private func color(of value: Double) -> Color {
        pulseLevel.map { StrandPalette.pulseColor(level: $0(value)) }
            ?? StrandPalette.sample(stops: gradient.toStops(), at: unit(value))
    }

    // MARK: Mark layers
    //
    // Only lines/bands live as Chart marks. All text labels + workout glyphs are drawn in the
    // overlay (below) via the proxy — Swift Charts' `.annotation` overflow-clamping needs macOS 14
    // and gets clipped by the card's fixed height on 13, so we position labels ourselves.

    @ChartContentBuilder private var marks: some ChartContent {
        // Styles depend on the chart, not the individual sample. Share them across marks so a
        // dense HR series does not recreate the same gradient for every line and area vertex.
        let areaFill = LinearGradient(
            colors: [(pulseLevel.map { StrandPalette.pulseColor(level: $0(averageValue)) }
                      ?? StrandPalette.sample(stops: gradient.toStops(), at: unit(averageValue))).opacity(ChartLook.isOn ? ChartLook.floor : 0.28), .clear],
            startPoint: .top, endPoint: .bottom)
        let lineStroke = valueGradient
        // Sleep band — shaded region behind the curve (drawn first so the HR line/area sit on top).
        if let sleep = sleepInView {
            RectangleMark(
                xStart: .value("Sleep start", clampX(sleep.start)),
                xEnd: .value("Sleep end", clampX(sleep.end))
            )
            .foregroundStyle(StrandPalette.sleepDeep.opacity(0.32))
        }

        ForEach(displayPoints) { p in
            AreaMark(x: .value("Time", p.date), y: .value("BPM", p.value), series: .value("Segment", p.segment))
                .interpolationMethod(.monotone)
                .foregroundStyle(areaFill)
        }
        ForEach(displayPoints) { p in
            LineMark(x: .value("Time", p.date), y: .value("BPM", p.value), series: .value("Segment", p.segment))
                .interpolationMethod(.monotone)
                .lineStyle(ChartLook.line(or: 2.5))
                .foregroundStyle(lineStroke)
        }

        ForEach(bridges, id: \.id) { bridge in
            ForEach(bridge.ends) { p in
                LineMark(x: .value("Time", p.date), y: .value("BPM", p.value), series: .value("Segment", bridge.id))
                    .lineStyle(ChartLook.isOn ? ChartLook.estimated() : StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 5]))
                    .foregroundStyle(color(of: p.value).opacity(0.7))
            }
        }

        if let restingLine {
            RuleMark(y: .value("Resting", restingLine))
                .foregroundStyle(StrandPalette.textTertiary.opacity(0.7))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        if marksPeak, let top = peakPoint {
            PointMark(x: .value("Time", top.date), y: .value("BPM", top.value))
                .symbolSize(44)
                .foregroundStyle(pulseLevel.map { StrandPalette.pulseColor(level: $0(top.value)) }
                                 ?? StrandPalette.sample(stops: gradient.toStops(), at: unit(top.value)))
        }

        // Wake divider — the sleep→day boundary. Always shown with a sleep band so the band reads
        // even before recovery calibrates (when the gold recovery rule is absent).
        if let sleep = sleepInView, sleep.end < xDomain.upperBound {
            RuleMark(x: .value("Wake", clampX(sleep.end)))
                .foregroundStyle(StrandPalette.sleepLight.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        if let recovery {
            RuleMark(x: .value("Recovery", clampX(recovery.date)))
                .foregroundStyle(recovery.color.opacity(0.85))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
        if let effort {
            RuleMark(x: .value("Effort", clampX(effort.date)))
                .foregroundStyle(effort.color.opacity(0.85))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }

    // MARK: Overlay helpers

    /// Screen x for a date (plot-relative position offset into container coords). nil if off-scale.
    private func xPos(_ date: Date, _ proxy: ChartProxy, _ plot: CGRect) -> CGFloat? {
        proxy.position(forX: date).map { $0 + plot.minX }
    }

    /// Rough label width for edge-clamping (footnote ≈ 6.5pt/char + padding/glyph).
    private func estWidth(_ s: String, extra: CGFloat = 18) -> CGFloat { CGFloat(s.count) * 6.5 + extra }

    /// Place a label centred on `x`, clamped so it never spills past the plot edges.
    @ViewBuilder
    private func placed<V: View>(_ view: V, atX x: CGFloat, topY: CGFloat, width: CGFloat, plot: CGRect) -> some View {
        let half = width / 2
        let cx = min(max(x, plot.minX + half + 4), plot.maxX - half - 4)
        view.position(x: cx, y: topY)
    }

    @ViewBuilder
    private func markerLabels(proxy: ChartProxy, plot: CGRect) -> some View {
        let topY = plot.minY + 12
        if let sleep = sleepInView, let label = sleep.label {
            placed(SleepBandLabel(text: label),
                   atX: xPos(clampX(sleep.start), proxy, plot) ?? plot.minX,
                   topY: topY, width: estWidth(label, extra: 34), plot: plot)
        }
        if let recovery, let rx = xPos(clampX(recovery.date), proxy, plot) {
            placed(MarkerLabel(text: recovery.label, color: recovery.color),
                   atX: rx, topY: topY, width: estWidth(recovery.label), plot: plot)
        }
        if let effort, let sx = xPos(clampX(effort.date), proxy, plot) {
            placed(MarkerLabel(text: effort.label, color: effort.color),
                   atX: sx, topY: topY, width: estWidth(effort.label), plot: plot)
        }
        if marksPeak, let top = peakPoint, let px = xPos(top.date, proxy, plot),
           let pyRel = proxy.position(forY: top.value) {
            let text = valueFormat(top.value)
            placed(Text(verbatim: text).font(StrandFont.footnote).fontWeight(.semibold)
                    .foregroundStyle(pulseLevel.map { StrandPalette.pulseColor(level: $0(top.value)) }
                                     ?? StrandPalette.textPrimary)
                    .fixedSize().allowsHitTesting(false),
                   atX: px + estWidth(text, extra: 0) / 2 + 8, topY: pyRel + plot.minY, width: estWidth(text, extra: 4),
                   plot: plot)
        }
        ForEach(workouts) { w in
            if let pk = peak(in: w),
               let px = xPos(pk.date, proxy, plot),
               let pyRel = proxy.position(forY: pk.value) {
                let cx = min(max(px, plot.minX + 14), plot.maxX - 14)
                WorkoutBadge(symbol: w.symbol, tint: workoutTint)
                    .position(x: cx, y: max(topY + 26, pyRel + plot.minY - 20))
            }
        }
    }

    // MARK: Body

    /// Round wall-clock x-axis ticks for the visible domain, chosen by span.
    ///
    /// The sub-hour tiers are opened only for the Deep Timeline, keyed on `zoomBounds` rather than the
    /// live `zoomDomain` for the reason this file already records twice: `zoomBounds` is set once by the
    /// zooming call sites, while `zoomDomain` is nil until the first pinch, so keying on it would give a
    /// not-yet-zoomed Deep Timeline the static tiers and then switch them under the user (#829).
    private var xTicks: [Date] {
        chartTimeTicks(start: xDomain.lowerBound, end: xDomain.upperBound,
                       deepZoom: zoomBounds != nil)
    }

    /// The night, while any of it is in the window: a drag to another day leaves its band and its badge behind.
    private var sleepInView: SleepSpan? { sleep.flatMap { Self.mainSleep([$0], overlapping: xDomain) } }

    /// A time is drawn to the right of its line: at the end of the Deep Timeline's window it would leave the card.
    /// One with minutes is the wider.
    private func labelFits(_ tick: Date?) -> Bool {
        let span = xDomain.upperBound.timeIntervalSince(xDomain.lowerBound)
        guard zoomBounds != nil, let tick else { return true }
        return xDomain.upperBound.timeIntervalSince(tick) > span * (span < 7_200 ? 0.15 : 0.11)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsHover, sharedReader == nil {
                ChartReadout(reader, rest: spots.lastIndex { $0.point != nil }, reading: reading(at:))
            }
            chart
        }
    }

    private var chart: some View {
        Chart { marks }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: valueRange)
        // The area gradient draws
        // unclipped — clip the plot so a spiky HR curve doesn't bleed past the chart (see TrendChart).
        // The plot draws in from the left under the new design, as every trend line there does.
        .chartPlotStyle { plotArea in plotArea.clipped().modifier(ChartDrawIn()) }
        .chartXAxis {
            // Manual ticks chosen by visible span (6h down to 1min), matching Android chartTimeTicks.
            // Swift Charts' .automatic(desiredCount:) doesn't guarantee per-minute ticks at deep zoom.
            AxisMarks(values: xTicks) { mark in
                if !ChartLook.isOn { AxisGridLine().foregroundStyle(StrandPalette.hairline.opacity(0.4)) }
                if labelFits(mark.as(Date.self)) {
                    AxisValueLabel(format: chartTimeLabelFormat(for: xTicks, locale: locale))
                        .foregroundStyle(StrandPalette.textTertiary)
                        .font(TrendChart.axisFont)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: ChartLook.isOn ? 3 : 4)) { _ in
                AxisGridLine(stroke: ChartLook.grid).foregroundStyle(StrandPalette.hairline.opacity(ChartLook.isOn ? 1 : 0.4))
                AxisValueLabel().foregroundStyle(StrandPalette.textTertiary)
                    .font(TrendChart.axisFont)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotRectCompat(in: geo)
                ZStack(alignment: .topLeading) {
                    if let companion {
                        Canvas { context, size in
                            companion.draw(in: &context, plot: CGRect(origin: .zero, size: size),
                                           from: xDomain.lowerBound, to: xDomain.upperBound)
                        }
                        .clipped()
                        .overlay(ChartCompanionScale(companion))
                        .frame(width: plot.width, height: plot.height)
                        .position(x: plot.midX, y: plot.midY)
                        .allowsHitTesting(false)
                    }
                    markerLabels(proxy: proxy, plot: plot)
                    if showsHover {
                        ChartReadMark(reader, height: plot.maxY) { index in
                            guard spots.indices.contains(index),
                                  let px = proxy.position(forX: Date(timeIntervalSince1970: spots[index].at)) else { return nil }
                            let value = spots[index].value
                            return (px + plot.minX, value.flatMap { proxy.position(forY: $0) }.map { $0 + plot.minY },
                                    value.map(color(of:)) ?? .clear)
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .onAppear { plotFrame = plot }
                .onChangeCompat(of: plot) { plotFrame = $0 }
                // Hold and move reads; an immediate drag still pans a zoomed window and a pinch still zooms.
                .modifier(ReadableIf(on: showsHover, reader: reader, count: spots.count) {
                    place(toX: $0.x, proxy: proxy, plot: plot)
                })
            }
        }
        .frame(height: height)
        // Zoom/pan: active whenever a zoom binding is supplied (the Deep Timeline and the Today HR chart).
        // Every other call site passes the default `.constant(nil)`, so those static charts keep their exact
        // gestures. The modifier itself reads Reduce Motion, so the double-tap reset snaps when it's on.
        // #829 follow-up: keyed on `zoomBounds` (the stable "a zoom binding was supplied" discriminator the
        // init comment names, set once by the two zooming call sites, nil everywhere else), NOT on the live
        // `zoomDomain`, which is nil until the user first zooms, so keying on it left the gestures unmounted
        // in exactly the state where the first pinch has to land. `apply` below normalises a window that
        // covers the full clamp bounds back to nil, so an un-zoomed drag (a pan of the whole day into
        // itself) never flips the hint/Reset row into its "Zoomed in" state.
        .modifier(ZoomPanModifier(
            isActive: zoomBounds != nil,
            scrubActive: { ChartReader.isHeld },
            isZoomed: { zoomDomain != nil },
            current: { xDomain },
            bounds: zoomClampBounds,
            pinchFraction: { Self.pinchFraction(x: $0, plot: plotFrame) },
            anchor: $gestureAnchorDomain,
            apply: { newDomain in
                zoomDomain = (newDomain.lowerBound <= zoomClampBounds.lowerBound
                              && newDomain.upperBound >= zoomClampBounds.upperBound) ? nil : newDomain
            },
            reset: { zoomDomain = nil },
            zoom: { base, scale, frac, bounds in Self.zoomed(base, scale: scale, anchorFraction: frac, bounds: bounds) },
            pan: { base, dx, plotWidth, bounds in
                // Map a horizontal drag (points) to seconds across the current visible span.
                let span = base.upperBound.timeIntervalSince1970 - base.lowerBound.timeIntervalSince1970
                let secPerPoint = plotWidth > 0 ? span / Double(plotWidth) : 0
                return Self.panned(base, deltaSeconds: -dx * secPerPoint, bounds: bounds)
            }
        ))
        // Collapse the Charts marks into ONE meaningful VoiceOver element with a summary, instead of
        // letting VoiceOver walk every line/area/rule/rect mark as a separate, contextless axis value
        // (matches the sibling TrendChart). The only datum affordance otherwise is hover, which is
        // dead on touch — so on iPhone this chart spoke no heart rate at all.
        .chartSteps(reader, count: spots.count, summary: accessibilitySummary, reading: reading(at:))
        .accessibilityLabel(Text("Heart rate, 24 hours", bundle: .module))
        // The day as a sequence of tones as well, from the full-resolution points (see TrendChart).
        .audioGraph(audioGraphPlan)
    }

    private var audioGraphPlan: AudioGraphPlan {
        AudioGraphPlan.series(title: String(localized: "Heart rate, 24 hours", bundle: .module),
                              xLabel: String(localized: "Date", bundle: .module), yLabel: "bpm",
                              points: points.map { p in
            AudioGraphPoint(x: p.date.timeIntervalSince1970, y: p.value,
                            label: "\(p.date.formatted(date: .omitted, time: .shortened)), \(spoken(p.value))")
        })
    }

    /// A value with its unit. A caller's format may carry the unit already ("57 ms"), and then "bpm" was said on top.
    private func spoken(_ value: Double) -> String {
        let text = valueFormat(value)
        return text.contains(where: \.isLetter) ? text : "\(text) bpm"
    }

    /// One-line VoiceOver summary: the day's HR (count, mean, range) plus the band/marker context the
    /// chart shows visually, so the collapsed element still conveys the whole picture (cf. the Android
    /// OverviewHRChart semantics).
    private var accessibilitySummary: String {
        guard !points.isEmpty else { return String(localized: "No heart-rate data", bundle: .module) }
        let values = points.map(\.value)
        let lo = values.min() ?? valueRange.lowerBound
        let hi = values.max() ?? valueRange.upperBound
        var parts = [String(localized: "\(points.count) readings", bundle: .module),
                     String(localized: "average \(spoken(averageValue))", bundle: .module),
                     String(localized: "range \(valueFormat(lo)) to \(valueFormat(hi))", bundle: .module)]
        if let sleep {
            parts.append(String(localized: "asleep \(Self.hoursMinutes(sleep.end.timeIntervalSince(sleep.start)))", bundle: .module))
        }
        if let recovery { parts.append(recovery.label) }
        if let effort { parts.append(effort.label) }
        if !workouts.isEmpty {
            parts.append(workouts.count == 1 ? String(localized: "1 workout", bundle: .module) : String(localized: "\(workouts.count) workouts", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    private static func hoursMinutes(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        let h = total / 3_600, m = (total % 3_600) / 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        return h > 0 ? "\(h)h" : "\(m)m"
    }
}

// MARK: - Chart time ticks (x-axis)

/// Round wall-clock x-axis tick DATES for a `[start, end]` window, at fixed round intervals chosen by
/// the visible span (a full day ticks every 6h, a 1h window every 15min). Ticks step in LOCAL
/// wall-clock time from the window's local midnight, so a window crossing midnight lands on 00:00 and
/// DST labels stay round. Pure and clock-free.
///
/// `deepZoom` opens the finer tiers (30min down to 1min) that the Deep Timeline's pinch-to-zoom wants.
/// It is OFF by default because the Today cards share this chart and hand it the RENDERED extent of
/// their banked buckets, not a nominal window: a morning holding ten minutes of HR would otherwise
/// draw ten 1-minute gridlines on a small card.
///
/// Tick POSITIONS are the twin of Android `chartTimeTicks` (Charts.kt), thresholds included. The
/// labels are not, and deliberately: Swift draws them with `chartTimeLabelFormat` in the viewer's locale,
/// where the Kotlin side formats "HH:mm" itself. So this returns dates and never formats a string.
public func chartTimeTicks(start: Date, end: Date, calendar: Calendar = .current,
                           deepZoom: Bool = false) -> [Date] {
    guard end > start else { return [] }
    let spanMinutes = end.timeIntervalSince(start) / 60.0
    // Thresholds sit below the nominal Today-card windows (24h/12h/6h/3h/1h) so a window whose
    // banked data covers slightly less than nominal still lands on its intended interval. The
    // deep-zoom tiers (below 2h, down to 1-min steps) serve the Deep Timeline's pinch-to-zoom. Each
    // gives at most five ticks: more labels with minutes do not fit beside each other on a phone.
    let stepMinutes: Int = {
        switch spanMinutes {
        case (20 * 60)...: return 360   // 6h ticks above 20h
        case (10 * 60)...: return 180   // 3h ticks above 10h
        case (5 * 60)...:  return 120   // 2h ticks above 5h
        case (2 * 60)...:  return 60    // 1h ticks above 2h
        default: break
        }
        // Below 2h the static cards stop at 15min; only the zooming surface goes finer.
        guard deepZoom else { return 15 }
        switch spanMinutes {
        case 60.1...: return 30   // 30min ticks above 1h
        case 40.1...: return 15   // 15min ticks above 40min
        case 20.1...: return 10   // 10min ticks above 20min
        case 9.9...:  return 5    // 5min ticks from 10min
        case 4.1...:  return 2    // 2min ticks above 4min
        default:      return 1    // 1min ticks below
        }
    }()

    // Start at local midnight of the start date, then step by stepMinutes.
    var components = calendar.dateComponents([.year, .month, .day], from: start)
    components.hour = 0; components.minute = 0; components.second = 0
    var tick = calendar.date(from: components) ?? start
    var out: [Date] = []
    var last = Date.distantPast
    // Bounded walk, so a malformed window cannot spin: a multi-day span at 6h steps, or a 10-minute
    // span at 1-minute steps, both stay far below this.
    var steps = 0
    while steps < 4096 {
        steps += 1
        if tick > end { break }
        if tick >= start && tick > last {
            out.append(tick)
            last = tick
        }
        tick = calendar.date(byAdding: .minute, value: stepMinutes, to: tick) ?? end
    }
    return out
}

/// How the ticks of one axis are written: the hour alone while every tick is on the hour, else with minutes. Never
/// the date. Left to itself Swift Charts adds it to every label as soon as two ticks fall on different days, and the
/// labels then run into each other.
public func chartTimeLabelFormat(for ticks: [Date], calendar: Calendar = .current,
                                 locale: Locale = .autoupdatingCurrent) -> Date.FormatStyle {
    var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    style = ticks.allSatisfy { calendar.component(.minute, from: $0) == 0 } ? style.hour() : style.hour().minute()
    return style
}

// MARK: - Marker chrome

/// Sport glyph in a tinted badge, anchored above a workout's HR peak.
private struct WorkoutBadge: View {
    let symbol: String
    let tint: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(StrandPalette.textPrimary)
            .frame(width: 22, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(tint)
            )
            .shadow(color: tint.opacity(0.5), radius: 4, y: 1)
            .allowsHitTesting(false)
    }
}

/// Small caps read-out for the recovery / strain edge markers (e.g. "67% Recovery").
private struct MarkerLabel: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(StrandFont.footnote)
            .fontWeight(.semibold)
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(NoopPanelSurface(cornerRadius: 6, elevated: true, surfaceOpacity: 0.92))
            .fixedSize()
            .allowsHitTesting(false)
    }
}

/// Moon glyph + sleep duration, shown at the leading corner of the sleep band.
private struct SleepBandLabel: View {
    let text: String
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "moon.fill").font(.system(size: 9))
            Text(text).font(StrandFont.footnote).fontWeight(.semibold)
        }
        .foregroundStyle(StrandPalette.sleepLight)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(NoopPanelSurface(cornerRadius: 6, elevated: true, surfaceOpacity: 0.92))
        .fixedSize()
        .allowsHitTesting(false)
    }
}

// MARK: - Zoom / pan gesture host
//
// Kept as a standalone modifier so the chart body stays readable and so the platform split (pinch on
// iOS, scroll-to-zoom on macOS; drag-pan on both) lives in one place. No-op when `isActive` is false.

private struct ZoomPanModifier: ViewModifier {
    let isActive: Bool
    /// #1342: true while a touch scrub is engaged, so the pan drag is masked off (`.subviews`) and can't
    /// ALSO slide the window sideways out from under the crosshair. Always false on macOS (no touch scrub).
    let scrubActive: () -> Bool
    /// True while the window is zoomed in (a reset is meaningful). Read at double-tap time so a tap on the
    /// already-full-day chart does nothing rather than re-triggering a no-op animation.
    let isZoomed: () -> Bool
    let current: () -> ClosedRange<Date>
    let bounds: ClosedRange<Date>
    /// Where across the plot a pinch at this x started.
    let pinchFraction: (CGFloat) -> Double
    @Binding var anchor: ClosedRange<Date>?
    let apply: (ClosedRange<Date>) -> Void
    /// Drop the zoom window back to the full extent (sets the bound `zoomDomain` to nil).
    let reset: () -> Void
    let zoom: (ClosedRange<Date>, Double, Double, ClosedRange<Date>) -> ClosedRange<Date>
    let pan: (ClosedRange<Date>, CGFloat, CGFloat, ClosedRange<Date>) -> ClosedRange<Date>

    @State private var plotWidth: CGFloat = 1
    /// Two fingers are zooming. The drag also sees them, and would put the window back to where the pinch began.
    @GestureState private var pinching = false
    /// This drag was part of a pinch, so the finger that stays down after it must not pan. Both reset by themselves,
    /// also when the system cancels the gesture.
    @GestureState private var dragWasPinch = false
    // Reduce Motion: the reset snaps instantly when on, otherwise it eases out (the gesture frames
    // themselves are never animated, per the per-frame apply below, so only the reset honours this).
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Reset the window, snapping when Reduce Motion is on and easing otherwise.
    private func resetZoom() {
        guard isZoomed() else { return }
        withAnimation(NoopMotion.gated(StrandMotion.interactive, reduced: reduceMotion)) { reset() }
    }

    func body(content: Content) -> some View {
        guard isActive else { return AnyView(content) }
        // #1342: 10 pt (not 6) so the pan can't start inside the scrub long-press's 8 pt hold window —
        // the 6–8 pt overlap band is what let a held-then-dragged finger begin panning during a scrub.
        let drag = DragGesture(minimumDistance: 10)
            .updating($dragWasPinch) { _, wasPinch, _ in if pinching { wasPinch = true } }
            .onChanged { value in
                guard !pinching, !dragWasPinch else { return }
                let base = anchor ?? current()
                if anchor == nil { anchor = base }
                apply(pan(base, value.translation.width, plotWidth, bounds))
            }
            .onEnded { _ in anchor = nil }

        // Double-tap anywhere on the plot resets to the full window: the discoverable "back out" affordance
        // both platforms share (alongside the explicit Reset button the host shows). It does NOT add an
        // accessibility action: the chart collapses to one labelled VoiceOver element with a static value, so
        // a hidden tap gesture here is invisible to VoiceOver and never steals its double-tap-to-activate.
        let doubleTapReset = TapGesture(count: 2).onEnded { resetZoom() }

        let measured = content.background(
            GeometryReader { geo in
                Color.clear.onAppear { plotWidth = geo.size.width }
                    .onChangeCompat(of: geo.size.width) { plotWidth = $0 }
            }
        )

        #if os(macOS)
        // macOS has no pinch in this context; drag pans. Scroll-to-zoom is handled by the Deep Timeline
        // host's scroll modifier (it owns the NSEvent monitor); here we wire pan + the double-tap reset.
        return AnyView(measured.gesture(drag).simultaneousGesture(doubleTapReset))
        #else
        // #1342: mask the pan off while a scrub is engaged so a horizontal scrub no longer ALSO slides
        // the window (the pan is `.simultaneous`, so it otherwise co-recognises alongside the scrub).
        return AnyView(pinchable(measured)
            .simultaneousGesture(drag, including: scrubActive() ? .subviews : .all)
            .simultaneousGesture(doubleTapReset))
        #endif
    }

    #if !os(macOS)
    /// Pinch zooms about the fingers, so what the wearer pinches on stays in view (as on Android). iOS 16 does not say
    /// where the fingers are, and zooms about the middle.
    private func pinchable(_ content: some View) -> AnyView {
        guard #available(iOS 17.0, *) else {
            return AnyView(content.gesture(MagnificationGesture()
                .updating($pinching) { _, on, _ in on = true }
                .onChanged { pinch(scale: Double($0), at: 0.5) }
                .onEnded { _ in anchor = nil }))
        }
        return AnyView(content.gesture(MagnifyGesture()
            .updating($pinching) { _, on, _ in on = true }
            .onChanged { pinch(scale: Double($0.magnification), at: pinchFraction($0.startLocation.x)) }
            .onEnded { _ in anchor = nil }))
    }

    private func pinch(scale: Double, at fraction: Double) {
        let base = anchor ?? current()
        if anchor == nil { anchor = base }
        apply(zoom(base, scale, fraction, bounds))
    }
    #endif
}

#if DEBUG
#Preview("OverviewHRChart") {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let pts: [TrendPoint] = (0..<288).map { i in
        let t = now.addingTimeInterval(Double(i) * 300 - 288 * 300)
        let base = 58.0 + 18 * abs(sin(Double(i) / 30.0))
        let spike = (i > 200 && i < 215) ? 75.0 : 0
        return TrendPoint(date: t, value: base + spike)
    }
    return VStack(alignment: .leading, spacing: 12) {
        Text("Overview HR").strandOverline()
        OverviewHRChart(
            points: pts,
            sleep: .init(start: pts.first!.date, end: pts.first!.date.addingTimeInterval(6 * 3600 + 6 * 60), label: "6:06"),
            workouts: [.init(start: pts[200].date, end: pts[215].date, symbol: "figure.run")],
            recovery: .init(date: pts.first!.date.addingTimeInterval(6 * 3600), label: "67% Recovery", color: StrandPalette.recoveryColor(67)),
            effort: .init(date: pts.last!.date, label: "12.5 Effort", color: StrandPalette.strainColor(12.5), alignment: .trailing),
            valueRange: 45...140
        )
    }
    .padding(28)
    .frame(width: 760, height: 360)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}
#endif
#endif
