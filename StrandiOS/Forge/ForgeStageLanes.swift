#if os(iOS)
import SwiftUI
import Charts
import StrandAnalytics
import StrandDesign
import WhoopStore

/// The night in lanes on the redesign's Sleep tab: the sleeping pulse from blue to red with its lowest point,
/// then one lane per stage (awake, REM, light, deep) with its share and length, ruled at the pulse chart's time marks.
///
/// The same data the classic stage timeline draws (`StageDetailView`): the night's intervals smoothed for display
/// (`StageRunSmoothing`, 90 s), the shares from `Stages.sharePercent` (which sum to 100) and three-minute
/// pulse buckets for this night. The lowest pulse is read from the same buckets the curve draws.
///
/// The colour runs over the night's own range on the shared pulse colours (`StrandPalette.pulseColor`): its
/// lowest minutes blue, its highest red. A sleeping pulse sits far below the training zones the day chart is
/// coloured by, so on that scale a whole night would read one shade of blue and show nothing.
struct ForgeStageLanes: View {
    let night: Night
    @EnvironmentObject private var repo: Repository
    @State private var nightHR: [HRBucket] = []

    fileprivate static var clock: DateFormatter { AppClock.hourMinuteFormatter() }

    var body: some View {
        // Smoothed in the core (`StageRunSmoothing`, 90 s), the one implementation Android's lanes draw from too.
        let smoothed = StageRunSmoothing.smooth(night.intervals.sorted { $0.start < $1.start }.map {
            StageRunSmoothing.Run(stage: $0.stage.rawValue, start: $0.start, end: $0.end)
        }, minDuration: 90).compactMap { run in
            SleepStage(rawValue: run.stage).map { SleepInterval(stage: $0, start: run.start, end: run.end) }
        }
        let origin = smoothed.first?.start ?? 0
        let span = max(1, (smoothed.map(\.end).max() ?? 1) - origin)
        let s = night.stages
        VStack(alignment: .leading, spacing: 10) {
            ForgeSectionTitle(title: "Stages in lanes")
            // One card, no panels inside it: the pulse on its timeline, then the four lanes ruled at its marks.
            VStack(alignment: .leading, spacing: 16) {
                pulse(smoothed: smoothed, origin: origin, span: span)
                ForEach([SleepStage.awake, .rem, .light, .deep], id: \.self) { stage in
                    lane(stage, minutes: minutes(stage, s), percent: s.sharePercent(stage),
                         intervals: smoothed, origin: origin, span: span)
                }
            }
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
        .task(id: night.session.startTs) {
            nightHR = await repo.hrBuckets(from: night.session.startTs, to: night.session.endTs, bucketSeconds: 180)
        }
    }

    private func minutes(_ stage: SleepStage, _ s: Stages) -> Double {
        switch stage {
        case .awake: return s.awake
        case .rem: return s.rem
        case .light: return s.light
        case .deep: return s.deep
        }
    }

    @ViewBuilder
    private func pulse(smoothed: [SleepInterval], origin: TimeInterval, span: TimeInterval) -> some View {
        let low = nightHR.filter { $0.bpm > 0 }.min { $0.bpm < $1.bpm || ($0.bpm == $1.bpm && $0.ts > $1.ts) }
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Heart rate").font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                if let low {
                    Text("Lowest \(Int(low.bpm.rounded())) bpm at \(Self.clock.string(from: Date(timeIntervalSince1970: TimeInterval(low.ts))))")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            NightPulseChart(buckets: nightHR.filter { $0.bpm > 0 }, low: low,
                            start: night.onsetDate, end: night.onsetDate.addingTimeInterval(span))
                .frame(height: 120)
        }
    }

    private func lane(_ stage: SleepStage, minutes: Double, percent: Int, intervals: [SleepInterval],
                      origin: TimeInterval, span: TimeInterval) -> some View {
        let color = StrandPalette.sleepStageColor(stage)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(stage.label).font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                Text(verbatim: (Double(percent) / 100).formatted(.percent.locale(AppLanguage.activeLocale))).font(.system(.subheadline, weight: .semibold)).foregroundStyle(color)
                Spacer(minLength: 8)
                Text(ForgeNightNeed.durationWords(Int(minutes.rounded())))
                    .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
            }
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    LaneTrack()
                    // The pulse chart's time marks, carried down through every lane.
                    ForEach(1..<3) { i in
                        Rectangle().fill(ForgeColor.text.opacity(0.12))
                            .frame(width: 1, height: geo.size.height)
                            .offset(x: geo.size.width * CGFloat(i) / 3)
                    }
                    ForEach(intervals.filter { $0.stage == stage }) { iv in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(color)
                            .frame(width: max(2, CGFloat((iv.end - iv.start) / span) * geo.size.width),
                                   height: geo.size.height)
                            .offset(x: CGFloat((iv.start - origin) / span) * geo.size.width)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .frame(height: 22)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [stage.label,
                                            (Double(percent) / 100).formatted(.percent.locale(AppLanguage.activeLocale)),
                                            ForgeNightNeed.durationWords(Int(minutes.rounded()))].joined(separator: ", ")))
    }

    /// The sleeping pulse as a curve whose colour climbs from blue to red with the beat, a dot on its lowest
    /// minute, on the lanes' own time span so a spike sits right above the stage it happened in.
    private struct NightPulseChart: View {
        let buckets: [HRBucket]
        let low: HRBucket?
        let start: Date
        let end: Date

        var body: some View {
            let values = buckets.map(\.bpm)
            let sorted = values.sorted()
            let lo = sorted.first ?? 0
            let hi = sorted.last ?? 1
            // The night's own range on the six pulse colours: lowest blue, red from the top of its usual minutes
            // (the 99th percentile), so one brief spike does not leave the rest of the night a single shade.
            let redFrom = sorted.isEmpty ? hi : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.99))]
            let level: (Double) -> Double = { redFrom > lo ? min(1, ($0 - lo) / (redFrom - lo)) * HeartRateColorScale.topLevel : 0 }
            Chart {
                ForEach(buckets, id: \.ts) { b in
                    AreaMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(b.ts))),
                             yStart: .value("Floor", lo - 4), yEnd: .value("bpm", b.bpm))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(gradient: StrandPalette.pulseGradient(lo: lo, hi: hi, level: level),
                                                        startPoint: .bottom, endPoint: .top).opacity(0.18))
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(b.ts))), y: .value("bpm", b.bpm))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(LinearGradient(gradient: StrandPalette.pulseGradient(lo: lo, hi: hi, level: level),
                                                        startPoint: .bottom, endPoint: .top))
                }
                if let low {
                    PointMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(low.ts))), y: .value("bpm", low.bpm))
                        .symbolSize(60)
                        .foregroundStyle(StrandPalette.pulseColor(level: 0))
                }
            }
            .chartXScale(domain: start...end)
            .chartYScale(domain: (lo - 6)...(hi + 2))
            // The night's timeline under the curve: the same four marks the lanes below are ruled at.
            .chartXAxis {
                AxisMarks(values: ForgeStageLanes.ticks(start: start, end: end)) { value in
                    AxisGridLine().foregroundStyle(ForgeColor.separator)
                    AxisTick(length: 4).foregroundStyle(ForgeColor.tertiary)
                    AxisValueLabel(anchor: Self.anchor(value.index, of: 4)) {
                        if let date = value.as(Date.self) {
                            Text(verbatim: ForgeStageLanes.clock.string(from: date))
                                .font(.system(.caption2, weight: .medium)).monospacedDigit()
                                .foregroundStyle(ForgeColor.secondary)
                        }
                    }
                }
            }
            // No bpm scale beside the curve: it would narrow the plot and pull its time marks off the lanes'.
            // The lowest beat is labelled on the curve and in the header instead.
            .chartYAxis(.hidden)
            .accessibilityHidden(true)
        }

        /// The first label hangs right of its mark and the last left of it, so neither runs off the card.
        private static func anchor(_ index: Int, of count: Int) -> UnitPoint {
            index == 0 ? .topLeading : index == count - 1 ? .topTrailing : .top
        }
    }

    /// Four evenly spaced moments across the night: onset, two between, wake. The pulse axis labels them and
    /// the lanes are ruled at them, so a spike and the stage under it line up by eye.
    static func ticks(start: Date, end: Date) -> [Date] {
        (0..<4).map { start.addingTimeInterval(end.timeIntervalSince(start) * Double($0) / 3) }
    }

    /// The empty lane: a faint hatch, so time outside the stage reads as part of the night rather than a gap.
    private struct LaneTrack: View {
        var body: some View {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ForgeColor.text.opacity(0.04)))
                var path = Path()
                var x: CGFloat = -size.height
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                    x += 6
                }
                context.stroke(path, with: .color(ForgeColor.text.opacity(0.07)), lineWidth: 1)
            }
        }
    }
}

/// The week under the night on the Sleep tab: the seven nights up to the shown one as bars of time asleep, the
/// need as a dashed line, the shown night full colour. Read from the same stored nightly totals the History
/// chart at the foot of the page draws, so the two cannot disagree.
struct ForgeSleepWeekStrip: View {
    /// The shown night's wake day, `yyyy-MM-dd`.
    let wakeDay: String
    let days: [DailyMetric]
    /// The nightly need in minutes, the one the head and the Rest score use.
    let needMin: Double

    private static let parser: DateFormatter = {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()

    /// "7:46", the head's own spelling of a night (`9:14 h`), short enough for seven columns.
    private static func clockHours(_ hours: Double) -> String {
        let minutes = Int((hours * 60).rounded())
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    private var nights: [(day: String, date: Date, hours: Double?)] {
        guard let end = Self.parser.date(from: wakeDay) else { return [] }
        let byDay = Dictionary(days.map { ($0.day, $0.totalSleepMin) }, uniquingKeysWith: { a, _ in a })
        return (0..<7).reversed().compactMap { back in
            guard let date = Calendar(identifier: .gregorian).date(byAdding: .day, value: -back, to: end) else { return nil }
            let key = Self.parser.string(from: date)
            return (key, date, (byDay[key] ?? nil).map { $0 / 60 })
        }
    }

    var body: some View {
        let rows = nights
        let needH = needMin / 60
        let top = max(needH, rows.compactMap(\.hours).max() ?? needH) * 1.1
        VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(rows, id: \.day) { row in
                let shown = row.day == wakeDay
                VStack(spacing: 6) {
                    Text(verbatim: row.hours.map { Self.clockHours($0) } ?? "–")
                        .font(.system(.footnote, design: .rounded, weight: shown ? .bold : .medium)).monospacedDigit()
                        .foregroundStyle(shown ? ForgeColor.text : ForgeColor.tertiary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    GeometryReader { geo in
                        let h = geo.size.height
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ForgeColor.text.opacity(0.05))
                            if let hours = row.hours {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(ForgeColor.rest.opacity(shown ? 1 : 0.45))
                                    .frame(height: max(4, h * hours / top))
                            }
                        }
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(ForgeColor.text.opacity(0.55))
                                .frame(height: 1.5)
                                .offset(y: -h * needH / top)
                        }
                    }
                    .frame(height: 72)
                    Text(row.date.formatted(.dateTime.weekday(.narrow).locale(AppLanguage.activeLocale)))
                        .font(.system(.caption, weight: shown ? .bold : .medium))
                        .foregroundStyle(shown ? ForgeColor.text : ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
            // What the line across the bars is, once, in words.
            Text("The line is what you need: \(Self.clockHours(needH))")
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: rows.map { row in
            [row.date.formatted(.dateTime.weekday(.wide).locale(AppLanguage.activeLocale)),
             row.hours.map { ForgeNightNeed.durationWords(Int(($0 * 60).rounded())) } ?? "–"].joined(separator: " ")
        }.joined(separator: ", ")))
    }
}
#endif
