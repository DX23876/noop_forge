#if os(iOS)
import SwiftUI
import Charts
import StrandAnalytics
import StrandCore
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
///
/// A symbol in the header swaps the lanes for the Mac's stages graph (`ForgeStageGraph`), which the wearer can
/// tap stage by stage, or for the Mac's stepped stage chart in the shape picked there; the choice is kept on the
/// device (`ForgeNightChart`).
struct ForgeStageLanes: View {
    let night: Night
    /// The wearer's typical minutes per stage from the last thirty nights, said beside the night's own in each lane.
    var typicalMin: [SleepStage: Double] = [:]
    @WatchedRepository() private var repo: Repository
    @State private var nightHR: [HRBucket] = []
    @State private var facts = ChartGapFacts.none
    @StateObject private var reader = ChartReader()
    @StateObject private var companions = ChartCompanions(page: "sleep")
    /// The night's pulse has been read once, so the card may say that there is none.
    @State private var pulseRead = false
    /// Which chart this card draws, chosen in its header and kept on this device (Android keeps the same
    /// choice under the same key in its preferences).
    @AppStorage(ForgeNightChart.storageKey) private var chartRaw = ForgeNightChart.lanes.rawValue
    /// The Mac's stepped chart shape (Settings › Appearance › Sleep chart, the key the Mac reads), used by the
    /// third choice; Classic there means the rows the "graph" choice draws, so it reads as Fill here.
    @AppStorage(SleepChartStyle.storageKey) private var macStyleRaw = SleepChartStyle.classic.rawValue

    fileprivate static var clock: DateFormatter { AppClock.hourMinuteFormatter() }

    /// The night's runs smoothed for display in the core (`StageRunSmoothing`, 90 s), the one implementation
    /// Android's lanes and stages graph draw from too.
    static func smoothed(_ night: Night) -> [SleepInterval] {
        StageRunSmoothing.smooth(night.intervals.sorted { $0.start < $1.start }.map {
            StageRunSmoothing.Run(stage: $0.stage.rawValue, start: $0.start, end: $0.end)
        }, minDuration: 90).compactMap { run in
            SleepStage(rawValue: run.stage).map { SleepInterval(stage: $0, start: run.start, end: run.end) }
        }
    }

    var body: some View {
        let chart = ForgeNightChart(rawValue: chartRaw) ?? .lanes
        VStack(alignment: .leading, spacing: 8) {
            header(chart)
            switch chart {
            case .lanes: lanes
            case .graph: ForgeStageGraph(night: night)
            case .hypnogram:
                StageDetailView(night: night, intervals: night.intervals.sorted { $0.start < $1.start },
                                styleOverride: macStyle, titled: false)
            }
        }
    }

    /// The section title with the chart choice beside it: a quiet symbol that opens the two charts, the one
    /// on screen ticked. The title names the chart that is showing.
    private func header(_ chart: ForgeNightChart) -> some View {
        let title: LocalizedStringKey = switch chart {
        case .lanes: "Stages in lanes"
        case .graph: "Stages graph"
        case .hypnogram: "Stages"
        }
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            ForgeSectionTitle(title: title)
            Menu {
                Picker(selection: $chartRaw) {
                    Text("Stages in lanes").tag(ForgeNightChart.lanes.rawValue)
                    Text("Stages graph").tag(ForgeNightChart.graph.rawValue)
                    Text("Stage breakdown").tag(ForgeNightChart.hypnogram.rawValue)
                } label: {
                    Text("Choose the stages chart")
                }
                .pickerStyle(.inline)
                if chart == .hypnogram {
                    // The Mac's stepped shapes and colour ramps, the same choice its Appearance settings offer.
                    Picker(selection: macStyleBinding) {
                        ForEach(Self.steppedStyles) { Text($0.label).tag($0) }
                    } label: {
                        Text("Style")
                    }
                    .pickerStyle(.inline)
                }
            } label: {
                Text(Image(systemName: "chart.xyaxis.line"))
                    .font(ForgeFont.rowLabel)
                    .foregroundStyle(ForgeColor.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("Choose the stages chart"))
            Spacer(minLength: 0)
            ExplainerInfoButton(
                title: String(localized: "How a night runs"),
                text: String(localized: "Sleep moves through cycles of about 90 minutes. Deep sleep comes mostly early in the night, REM mostly towards morning, and short wakings are normal. Your own night can look different.")) {
                    ExplainerNightStages()
                }
        }
    }

    /// The stepped shapes the Mac draws (Classic is the rows of the "graph" choice).
    private static let steppedStyles: [SleepChartStyle] = [.filled, .garminFilled, .ribbon]

    /// The Mac chart's shape: the stored one, Fill while the stored one is Classic.
    private var macStyle: SleepChartStyle {
        let stored = SleepChartStyle.resolve(macStyleRaw)
        return Self.steppedStyles.contains(stored) ? stored : .filled
    }

    private var macStyleBinding: Binding<SleepChartStyle> {
        Binding(get: { macStyle }, set: { macStyleRaw = $0.rawValue })
    }

    /// The default chart: the pulse on its timeline, then the four lanes ruled at its marks, in one card with
    /// no panels inside it.
    private var lanes: some View {
        let smoothed = Self.smoothed(night)
        let origin = Night.chartOrigin
        let span = max(1, (smoothed.map(\.end).max() ?? 1) - origin)
        let s = night.stages
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                // A night without a heart rate has no curve; the lanes keep their clock.
                if !pulseRead || nightHR.contains(where: { $0.bpm > 0 }) {
                    pulse(smoothed: smoothed, origin: origin, span: span)
                } else {
                    NightClockRow(start: night.onsetDate, end: night.onsetDate.addingTimeInterval(span))
                }
            }
            ForEach([SleepStage.awake, .rem, .light, .deep], id: \.self) { stage in
                lane(stage, minutes: minutes(stage, s), percent: s.sharePercent(stage),
                     intervals: smoothed, origin: origin, span: span)
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        // Keyed on the window the night now has, so a corrected bed or wake time reloads the line.
        .task(id: [night.session.effectiveStartTs, night.session.endTs]) {
            let read = await repo.hrBuckets(from: night.session.effectiveStartTs, to: night.session.endTs, bucketSeconds: 180)
            guard !Task.isCancelled else { return }
            nightHR = read
            pulseRead = true
            let from = Date(timeIntervalSince1970: TimeInterval(night.session.effectiveStartTs))
            let to = Date(timeIntervalSince1970: TimeInterval(night.session.endTs))
            facts = await repo.chartGapFacts(from: from, to: to)
            await companions.load([.hrv, .breathing, .movement], repo: repo, from: from, to: to)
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
        let beats = nightHR.filter { $0.bpm > 0 }
        let low = beats.min { $0.bpm < $1.bpm || ($0.bpm == $1.bpm && $0.ts > $1.ts) }
        let gaps = ChartGaps.marks(times: beats.map(\.ts), kind: .pulse, spacing: 180, facts: facts)
        let spots = ChartReadingMath.spots(beats.map { (Double($0.ts), $0.bpm) }, gaps: gaps)
        let end = night.onsetDate.addingTimeInterval(span)
        VStack(alignment: .leading, spacing: 6) {
            ChartReadingSwitch(reader, reading: { reading(spots, at: $0) }) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Heart rate").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 8)
                    if let low {
                        Text("Lowest \(Int(low.bpm.rounded())) bpm at \(Self.clock.string(from: Date(timeIntervalSince1970: TimeInterval(low.ts))))")
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
                .frame(minHeight: 28)
            }
            NightPulseChart(buckets: beats, low: low, start: night.onsetDate, end: end, gaps: gaps, spots: spots, reader: reader,
                            companion: companions.shown)
                .frame(height: 104)
                // The card says in words what the curve draws, and steps through its readings.
                .chartSteps(reader, count: spots.count, summary: pulseSummary(low: low)) { reading(spots, at: $0) }
                .accessibilityLabel(Text("Heart rate through the night"))
                .chartAudio(String(localized: "Heart rate through the night"), [.dated(beats.map {
                    (date: Date(timeIntervalSince1970: TimeInterval($0.ts)), value: $0.bpm)
                }, as: .time)], as: .number(unit: "bpm"))
            NightClockRow(start: night.onsetDate, end: end)
            HStack(spacing: 8) {
                ChartCompanionButtons(companions: companions)
                Spacer(minLength: 0)
                NightPulseLargeButton(beats: beats, night: night.onsetDate...end, gaps: gaps, companion: companions.shown)
            }
        }
    }

    private func reading(_ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index]
        let note = [spot.note, companions.shown?.said(at: Date(timeIntervalSince1970: spot.at))].compactMap { $0 }.joined(separator: " · ")
        return ChartReading(value: spot.value.map { String(localized: "\(Int($0.rounded())) bpm") } ?? "",
                            when: ChartMoment.time(spot.at), note: note.isEmpty ? nil : note)
    }

    /// The pulse curve in words: its range over the night and when it was lowest.
    private func pulseSummary(low: HRBucket?) -> String {
        let beats = nightHR.map(\.bpm).filter { $0 > 0 }
        guard let lo = beats.min(), let hi = beats.max() else {
            return pulseRead ? String(localized: "No heart rate for this night") : String(localized: "loading")
        }
        let range = String(localized: "from \(Int(lo.rounded())) to \(Int(hi.rounded())) bpm")
        guard let low else { return range }
        let at = Self.clock.string(from: Date(timeIntervalSince1970: TimeInterval(low.ts)))
        return range + ", " + String(localized: "lowest at \(at)")
    }

    private func lane(_ stage: SleepStage, minutes: Double, percent: Int, intervals: [SleepInterval],
                      origin: TimeInterval, span: TimeInterval) -> some View {
        let color = StrandPalette.sleepStageColor(stage)
        return VStack(alignment: .leading, spacing: 8) {
            LargeTextRow(alignment: .firstTextBaseline, spacing: 8, stackedSpacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(stage.label).font(ForgeFont.rowLabel)
                        .foregroundStyle(ForgeColor.text)
                    Text(verbatim: (Double(percent) / 100).formatted(.percent.locale(AppLanguage.activeLocale))).font(ForgeFont.rowLabel).foregroundStyle(color.legibleText)
                }
                LargeTextSpacer(minLength: 8)
                if let typical = typicalMin[stage] {
                    Text("usually \(DurationText.words(typical))")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Text(ForgeNightNeed.durationWords(Int(minutes.rounded())))
                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    .lineLimit(1).fixedSize()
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
                        ThemeStageBlock(stage)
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
                                            ForgeNightNeed.durationWords(Int(minutes.rounded())),
                                            typicalMin[stage].map { String(localized: "usually \(DurationText.words($0))") }]
                                                .compactMap { $0 }.joined(separator: ", ")))
    }

    /// The four clock times the curve and the lanes are ruled at, each centred on its mark, the first and the last kept
    /// inside the card.
    private struct NightClockRow: View {
        @FollowsSettings private var followed
        let start: Date
        let end: Date

        var body: some View {
            Text(verbatim: " ").font(ForgeFont.axis).frame(maxWidth: .infinity)
                .overlay {
                    GeometryReader { geo in
                        let width = geo.size.width, middle = geo.size.height / 2
                        ForEach(Array(ForgeStageLanes.ticks(start: start, end: end).enumerated()), id: \.offset) { index, at in
                            let label = Text(verbatim: ForgeStageLanes.clock.string(from: at))
                                .font(ForgeFont.axis).monospacedDigit().foregroundStyle(ForgeColor.secondary).lineLimit(1)
                            switch index {
                            case 0: label.frame(width: width, alignment: .leading)
                            case 3: label.frame(width: width, alignment: .trailing)
                            default: label.fixedSize().position(x: width * CGFloat(index) / 3, y: middle)
                            }
                        }
                    }
                }
                .accessibilityHidden(true)
        }
    }

    /// The sleeping pulse as a curve whose colour climbs from blue to red with the beat, a dot on its lowest
    /// minute, on the lanes' own time span so a spike sits right above the stage it happened in.
    private struct NightPulseChart: View {
        let buckets: [HRBucket]
        let low: HRBucket?
        let start: Date
        let end: Date
        let gaps: [ChartGapMark]
        let spots: [ChartSpot]
        let reader: ChartReader
        let companion: ChartCompanion?

        var body: some View {
            let values = buckets.map(\.bpm)
            let sorted = values.sorted()
            let lo = sorted.first ?? 0
            let hi = sorted.last ?? 1
            // The night's own range on the six pulse colours: lowest blue, red from the top of its usual minutes
            // (the 99th percentile), so one brief spike does not leave the rest of the night a single shade.
            let redFrom = sorted.isEmpty ? hi : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.99))]
            let level: (Double) -> Double = { redFrom > lo ? min(1, ($0 - lo) / (redFrom - lo)) * HeartRateColorScale.topLevel : 0 }
            // The line breaks at every gap: a reading's stretch is the number of gaps before it.
            let stretch: (Int) -> String = { ts in "\(gaps.reduce(0) { $0 + ($1.to <= Double(ts) ? 1 : 0) })" }
            Chart {
                ForEach(gaps.filter(\.isEstimated), id: \.from) { gap in
                    ForEach(buckets.filter { Double($0.ts) == gap.from || Double($0.ts) == gap.to }, id: \.ts) { b in
                        LineMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(b.ts))), y: .value("bpm", b.bpm),
                                 series: .value("Stretch", "gap \(gap.from)"))
                            .lineStyle(ChartLook.estimated())
                            .foregroundStyle(StrandPalette.pulseColor(level: level(b.bpm)))
                    }
                }
                ForEach(buckets, id: \.ts) { b in
                    AreaMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(b.ts))),
                             yStart: .value("Floor", lo - 4), yEnd: .value("bpm", b.bpm), series: .value("Stretch", stretch(b.ts)))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(gradient: StrandPalette.pulseGradient(lo: lo, hi: hi, level: level),
                                                        startPoint: .bottom, endPoint: .top).opacity(0.18))
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(b.ts))), y: .value("bpm", b.bpm),
                             series: .value("Stretch", stretch(b.ts)))
                        .interpolationMethod(.monotone)
                        .lineStyle(ChartLook.line)
                        .foregroundStyle(LinearGradient(gradient: StrandPalette.pulseGradient(lo: lo, hi: hi, level: level),
                                                        startPoint: .bottom, endPoint: .top))
                }
                if let low {
                    PointMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(low.ts))), y: .value("bpm", low.bpm))
                        .symbolSize(ChartLook.dotSymbol)
                        .foregroundStyle(StrandPalette.pulseColor(level: 0))
                }
            }
            .chartXScale(domain: start...end)
            .chartYScale(domain: (lo - 6)...(hi + 2))
            // The same four marks the lanes below are ruled at; their times stand under the curve (`NightClockRow`).
            .chartXAxis {
                AxisMarks(values: ForgeStageLanes.ticks(start: start, end: end)) { _ in
                    AxisGridLine(stroke: ChartLook.grid).foregroundStyle(ForgeColor.separator)
                    AxisTick(length: 4).foregroundStyle(ForgeColor.tertiary)
                }
            }
            // No bpm scale beside the curve: it would narrow the plot and pull its time marks off the lanes'.
            // The lowest beat is labelled on the curve and in the header instead.
            .chartYAxis(.hidden)
            .chartOverlay { proxy in
                if let companion {
                    GeometryReader { geo in
                        let plot = proxy.plotRectCompat(in: geo)
                        Canvas { context, size in
                            companion.draw(in: &context, plot: CGRect(origin: .zero, size: size), from: start, to: end)
                        }
                        .overlay(ChartCompanionScale(companion))
                        .frame(width: plot.width, height: plot.height)
                        .position(x: plot.midX, y: plot.midY)
                    }
                    .allowsHitTesting(false)
                }
                ChartReadingLayer(proxy, reader: reader, spots: spots) { StrandPalette.pulseColor(level: level($0.value ?? lo)) }
            }
        }
    }

    /// Four evenly spaced moments across the night: onset, two between, wake. The pulse axis labels them and
    /// the lanes are ruled at them, so a spike and the stage under it line up by eye.
    static func ticks(start: Date, end: Date) -> [Date] {
        (0..<4).map { start.addingTimeInterval(end.timeIntervalSince(start) * Double($0) / 3) }
    }

    /// The empty lane: a faint hatch, so time outside the stage reads as part of the night rather than a gap.
    fileprivate struct LaneTrack: View {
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

/// The two charts the Sleep page can draw for a night, chosen in the card's header (tester request 2026-12-15:
/// the Mac's stage graph, where a stage can be tapped, was missing on the phone). Both stay; the lanes are the
/// default.
enum ForgeNightChart: String, CaseIterable {
    /// The pulse from blue to red over four plain lanes (`ForgeStageLanes`).
    case lanes
    /// The Mac's stages graph (`StageDetailView`'s timeline), as `ForgeStageGraph` draws it.
    case graph
    /// The Mac's stepped stage chart as its Sleep tab draws it (`StageDetailView` in Fill, Garmin Fill or
    /// Ribbon), the shape picked under it (owner, 2026-12-18).
    case hypnogram

    /// Kept per device. Android stores the same values under the same key (`ForgeSleepStageGraph.kt`).
    static let storageKey = "forge.sleep.nightChart"
}

/// The Mac's stages graph on the iPhone Sleep page: the sleeping heart rate over the night (the Mac's own
/// `SleepHRChart`, touch and hold to read a minute), then one row per stage (awake, REM, light, deep) with its
/// share, length and stretches on the night's timeline, the clock at onset, midpoint and wake, and a line that
/// answers a tapped stage with tonight against the wearer's usual range.
///
/// Tapping a row highlights that stage: the heart-rate line takes its colour inside it, its columns are washed,
/// the other rows grey out; tapping it again clears it. The data is the Mac's: the night's intervals smoothed
/// for display, the shares from `Stages.sharePercent` and the usual range from the core
/// (`StageTypicalRange`, the resolver the Mac card reads). Android draws the same graph from the same core
/// calls (`ForgeSleepStageGraph.kt`). Calm chrome: sentence-case stage names, no tracked capitals.
struct ForgeStageGraph: View {
    @FollowsSettings private var followed
    let night: Night
    @WatchedRepository(.refresh) private var repo: Repository
    /// The tapped stage, local to this card; cleared when the night changes.
    @State private var selected: SleepStage?
    /// One-minute sleeping-pulse buckets for this night, as the Mac's graph reads them.
    @State private var nightHR: [HRBucket] = []

    private static let order: [SleepStage] = [.awake, .rem, .light, .deep]

    var body: some View {
        let smoothed = ForgeStageLanes.smoothed(night)
        let origin = Night.chartOrigin
        let span = max(1, (smoothed.map(\.end).max() ?? 1) - origin)
        let s = night.stages
        VStack(alignment: .leading, spacing: 10) {
            SleepHRChart(nightHR: nightHR, intervals: smoothed, origin: origin, span: span, night: night,
                         selectedStage: selected, timeFormatter: ForgeStageLanes.clock)
                .padding(.horizontal, 10)
                .padding(.bottom, 2)
            ForEach(Self.order, id: \.self) { stage in
                row(stage, minutes: Self.minutes(stage, s), percent: s.sharePercent(stage),
                    intervals: smoothed, origin: origin, span: span)
            }
            axis(span: span)
            insight(s)
                .frame(minHeight: NoopMetrics.compactHintMinHeight, alignment: .topLeading)
                .padding(.horizontal, 2)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        // Keyed on the window the night now has, so a corrected bed or wake time reloads the line.
        .task(id: [night.session.effectiveStartTs, night.session.endTs]) {
            nightHR = await repo.hrBuckets(from: night.session.effectiveStartTs, to: night.session.endTs, bucketSeconds: 60)
        }
        .onChange(of: night.session.startTs) { _, _ in selected = nil }
    }

    private static func minutes(_ stage: SleepStage, _ s: Stages) -> Double {
        switch stage {
        case .awake: return s.awake
        case .rem: return s.rem
        case .light: return s.light
        case .deep: return s.deep
        }
    }

    /// The core's name for a stage (`StageTypicalRange.Stage`).
    private static func coreStage(_ stage: SleepStage) -> StageTypicalRange.Stage {
        switch stage {
        case .awake: return .wake
        case .rem: return .rem
        case .light: return .light
        case .deep: return .deep
        }
    }

    private static func words(_ minutes: Double) -> String {
        ForgeNightNeed.durationWords(Int(minutes.rounded()))
    }

    /// One stage: its name, share and length over a hatched night-long track with its stretches. The selected
    /// row is outlined; with another stage selected this row's stretches and share grey out.
    private func row(_ stage: SleepStage, minutes: Double, percent: Int, intervals: [SleepInterval],
                     origin: TimeInterval, span: TimeInterval) -> some View {
        let color = StrandPalette.sleepStageColor(stage)
        let isSelected = selected == stage
        let dimmed = selected != nil && !isSelected
        let duration = Self.words(minutes)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(stage.label).font(ForgeFont.rowLabel)
                    .foregroundStyle(ForgeColor.text)
                Text(verbatim: (Double(percent) / 100).formatted(.percent.locale(AppLanguage.activeLocale)))
                    .font(ForgeFont.rowLabel)
                    .foregroundStyle(dimmed ? ForgeColor.tertiary : color)
                Spacer(minLength: 8)
                Text(duration).font(ForgeFont.rowLabel)
                    .foregroundStyle(ForgeColor.text)
            }
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    ForgeStageLanes.LaneTrack()
                    ForEach(intervals.filter { $0.stage == stage }) { iv in
                        Group {
                            if dimmed { RoundedRectangle(cornerRadius: 2).fill(ForgeColor.tertiary.opacity(0.55)) } else { ThemeStageBlock(stage, radius: 2) }
                        }
                            .frame(width: max(2, CGFloat((iv.end - iv.start) / span) * geo.size.width),
                                   height: geo.size.height)
                            .offset(x: CGFloat((iv.start - origin) / span) * geo.size.width)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.xs, style: .continuous))
            }
            .frame(height: 20)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.text.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
            .stroke(isSelected ? StrandPalette.hairlineStrong : Color.clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(StrandMotion.fade) { selected = isSelected ? nil : stage }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(stage.label): \(duration), \(percent) percent of the night"))
        .accessibilityHint(Text("Highlights this stage on the sleep chart"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// Onset, midpoint and wake under the rows, aligned with their tracks.
    private func axis(span: TimeInterval) -> some View {
        let clock = ForgeStageLanes.clock
        return HStack {
            Text(verbatim: clock.string(from: night.onsetDate))
            Spacer()
            Text(verbatim: clock.string(from: night.onsetDate.addingTimeInterval(span / 2)))
            Spacer()
            Text(verbatim: clock.string(from: night.onsetDate.addingTimeInterval(span)))
        }
        .font(ForgeFont.axis).monospacedDigit()
        .foregroundStyle(ForgeColor.secondary)
        .padding(.horizontal, 10)
        .accessibilityHidden(true)
    }

    /// With a stage tapped, tonight against the wearer's usual range for it ("REM 2 h 45 min · typically 1 h 50
    /// min to 2 h 20 min, above your usual."); otherwise the hint that the rows can be tapped. The Mac card's
    /// own sentences, with the range and the verdict from the core.
    @ViewBuilder
    private func insight(_ s: Stages) -> some View {
        if let sel = selected {
            let minutes = Self.minutes(sel, s)
            if let r = StageTypicalRange.range(Self.coreStage(sel), days: repo.days,
                                               before: StoreReader.sleepEndDayKey(night.session.endTs)) {
                let phrase: String = {
                    switch StageTypicalRange.verdict(minutes: minutes, range: r) {
                    case .above: return String(localized: "above your usual")
                    case .below: return String(localized: "below your usual")
                    case .about: return String(localized: "about your usual")
                    }
                }()
                (Text(sel.label).fontWeight(.semibold).foregroundColor(StrandPalette.sleepStageColor(sel))
                    + Text(" \(Self.words(minutes)) · typically \(Self.words(r.lo)) to \(Self.words(r.hi)), \(phrase)."))
                    .font(ForgeFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("\(sel.label): \(Self.words(minutes)). Not enough history yet for a typical range.")
                    .font(ForgeFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Tap a stage to compare with your 30-day typical.")
                .font(ForgeFont.caption)
                .foregroundStyle(ForgeColor.tertiary)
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
    /// Time asleep as the head says it. An imported day row can hold another length for the same night.
    var shownAsleepMin: Double = 0

    private static let parser: DateFormatter = {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()

    /// "7:46": the columns have no room for "7 h 46 min", which the line under them and VoiceOver say.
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
            let minutes = back == 0 && shownAsleepMin > 0 ? shownAsleepMin : byDay[key] ?? nil
            return (key, date, minutes.map { $0 / 60 })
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
                        .font(ForgeFont.roundedText(.footnote, shown ? .bold : .medium)).monospacedDigit()
                        .foregroundStyle(shown ? ForgeColor.text : ForgeColor.tertiary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    GeometryReader { geo in
                        let h = geo.size.height
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: ForgeRadius.s, style: .continuous).fill(ForgeColor.text.opacity(0.05))
                            if let hours = row.hours {
                                RoundedRectangle(cornerRadius: ForgeRadius.s, style: .continuous)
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
                        .font(ForgeFont.text(.caption, shown ? .bold : .medium))
                        .foregroundStyle(shown ? ForgeColor.text : ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
            // What the line across the bars is, once, in words.
            Text("The line is what you need: \(DurationText.words(needMin))")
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
