#if os(iOS)
import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

/// The one colour each score is drawn in (Forge round 2026-12-17, item 12): Charge in the colour of its band, Effort
/// and Rest in their own. Today's rings, its pinned bar and the score pages all read it here, so the same Charge
/// can never be orange on Today and green on its page.
enum ForgeScoreTint {
    /// The ring's colour in the living style; a still coloured ring (`ScoreRingStyle.colored`) picks its own.
    static func living(_ metric: OrganicScoreMetric, score: Double?) -> Color {
        switch metric {
        case .charge: return score.map { StrandPalette.chargeRingColor($0) } ?? StrandPalette.organicMissing
        case .effort: return StrandPalette.organicEffort
        case .rest: return StrandPalette.organicRest
        }
    }

    /// The colour a ring is shown in under the wearer's ring style, for a dot or a caption standing beside it.
    static func shown(_ metric: OrganicScoreMetric, score: Double?, style: ScoreRingStyle) -> Color {
        style == .colored ? StrandPalette.coloredRingTint(metric: metric, score: score) : living(metric, score: score)
    }
}

/// The redesign's Effort page: the ring, today's target from the Coupled bands, what added to it today,
/// the last 14 days and how Effort is made. The value is the one the Today ring shows (passed in, so the
/// two can never disagree); the full metric history stays one tap away.
struct ForgeEffortDetailView: View {
    let effortStored: Double?
    let charge: Double?
    var onAsk: (String) -> Void = { _ in }

    @EnvironmentObject private var repo: Repository
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = EffortScale.hundred.rawValue
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(PuffinExperiment.watchEffortFillKey) private var watchEffortFill = false
    private var effortScale: EffortScale { UnitPrefs.resolveEffortScale(effortScaleRaw) }
    /// Nil until today's sessions are read, so the card shows the loading treatment rather than "No workout yet".
    @State private var todayWorkouts: [WorkoutRow]?

    /// Today's target, the one Today shows: the morning advice's capped target, else Charge's band, and none from a
    /// carried Charge (`TodaySnapshot.effortTarget`). `charge` is today's own Charge, nil when it was carried.
    private var target: ClosedRange<Double>? {
        TodaySnapshot.effortTarget(advice: repo.trainingGuidance?.advice.effortTarget, ownCharge: charge)
    }
    private var shown: Double? { effortStored.map { UnitFormatter.effortValue($0, scale: effortScale) } }

    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForgeDetailHeader(overline: String(localized: "Today"), title: DomainTheme.effort.productName,
                                  scrolledPast: $scrolledPast)
                VStack(spacing: 10) {
                    OrganicScoreHeroClock(dataReady: true) { frame in
                        ScoreRing(
                            model: OrganicScoreVisualModel.resolve(metric: .effort, value: shown,
                                                                   scaleMaximum: effortScale == .whoop ? 21 : 100),
                            tint: StrandPalette.organicEffort, score: shown,
                            decimals: effortScale == .whoop ? 1 : 0, frame: frame, diameter: 170, hitDiameter: 170)
                            .frame(width: 170, height: 170)
                    }
                    if let line = ForgeToday.summary(effortStored: effortStored, charge: charge, scale: effortScale, target: target) {
                        Text(line).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let target {
                        // The target stands once on the page: in the sentence as soon as there is an Effort to place.
                        let t = ForgeToday.targetText(target, scale: effortScale)
                        ForgeScoreCaption(name: DomainTheme.effort.productName, tint: ForgeColor.effortInk,
                                          detail: String(localized: "target \(t.low) to \(t.high)"))
                    }
                    MetricUsualLine(text: usual)
                    if watchEffortFill && repo.activeDeviceIsAppleWatch {
                        Text("Partly estimated: the minutes between your watch's readings come from its movement.")
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
                // A Lab switch adds rated strength sessions to Effort (decision 13): say so, with the way to it.
                ForgeEffortLabNote()

                VStack(alignment: .leading, spacing: 10) {
                    Text(effortStored.map { value -> LocalizedStringKey in
                        let figure = ForgeToday.effortText(value, scale: effortScale)
                        return "Why \(figure)?"
                    } ?? "What added to it today")
                        .font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    if todayWorkouts == nil {
                        // Still reading today's sessions: the calm stand-in in the shape of the line, never the
                        // "no workout" sentence for a day that may have one (`LoadPhase`).
                        ForgeLinesLoading()
                    } else if let todayWorkouts, todayWorkouts.isEmpty {
                        Text("No workout yet today. Effort also counts everyday movement and heart rate through the day.")
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array((todayWorkouts ?? []).enumerated()), id: \.offset) { index, row in
                                if index > 0 { Rectangle().fill(ForgeColor.separator).frame(height: 0.5) }
                                NavigationLink(value: ForgeRoute.workout(startTs: row.startTs, sport: row.sport)) {
                                    ForgeDayWorkoutRow(row: row, scale: effortScale)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .forgeCard(radius: ForgeRadius.card, padding: 16)
                    }
                }

                ForgeScoreTrend(title: String(localized: "Your days"),
                                points: scoredDays.map { ($0.day, UnitFormatter.effortValue($0.strain ?? 0, scale: effortScale)) },
                                maxValue: effortScale == .whoop ? 21 : 100, tint: ForgeColor.effort, bars: true,
                                history: TabRoute.effort(DashboardEffortReadout(day: Repository.logicalDayKey(Date()),
                                                                                value: effortStored)),
                                bands: scoredDays.map { d in
                                    ForgeToday.effortTargetStored(charge: d.recovery).map {
                                        UnitFormatter.effortValue($0.lowerBound, scale: effortScale)
                                            ... UnitFormatter.effortValue($0.upperBound, scale: effortScale)
                                    }
                                },
                                caption: String(localized: "The shaded band is the target your Charge allowed on each day."),
                                loading: !repo.loaded)

                ForgeExplainer(title: "How Effort is made", means: MetricMeaningText.text("strain")?.means,
                               text: "Effort adds up how hard your heart worked through the day against your own resting and maximum heart rate, workouts included. The target comes from this morning's Charge: more Charge, more room. Everything is calculated on this iPhone.") { ExplainerScoreInputs.effort }
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .training))
        .forgeDetailBar(title: DomainTheme.effort.productName, showsTitle: scrolledPast)
        .task {
            let cal = Calendar.current
            todayWorkouts = (await repo.workoutRows(days: 2, reconcileHrCap: 0))
                .filter { cal.isDateInToday(Date(timeIntervalSince1970: TimeInterval($0.startTs))) }
                .sorted { $0.startTs > $1.startTs }
        }
    }

    private var scoredDays: [DailyMetric] { repo.days.filter { $0.strain != nil } }

    /// Where today lies against the last four weeks, in the wearer's own scale.
    private var usual: String? {
        MetricUsual.sentence(latest: shown, on: Repository.logicalDayKey(Date()),
                             readings: repo.days.compactMap { d in d.strain.map { (d.day, UnitFormatter.effortValue($0, scale: effortScale)) } },
                             key: "strain") {
            ChartSpeech.Figure.number(decimals: effortScale == .whoop ? 1 : 0).text($0)
        }
    }
}

/// The redesign's Rest page: the ring, how last night measured against the wearer's usual, the nights
/// before, and how Rest is made. Reads the SAME sleep presentation model the Sleep screens use.
struct ForgeRestDetailView: View {
    let rest: Double?
    /// Whose night a carried Rest is ("Last night · 16 Dec"), from the ring's own resolver
    /// (`TodaySnapshot.restCarriedDay`); nil for last night's own.
    var carriedCaption: String? = nil
    var onAsk: (String) -> Void = { _ in }

    @WatchedRepository(.sleepPages) private var repo: Repository
    @Environment(\.sleepPresentationStore) private var sceneSleepStore
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    private var sleepStore: SleepPresentationStore { sceneSleepStore ?? repo.sleepPresentation }
    /// The model this page read; until it lands, the one the store already holds (`peekPresentation`), so the
    /// night's line and its factors draw on the first frame.
    @State private var readModel: SleepModel?
    @State private var readDone = false
    private var model: SleepModel? { readDone ? readModel : sleepStore.peekPresentation(repo: repo)?.model }

    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForgeDetailHeader(overline: carriedCaption ?? String(localized: "Last night"), title: DomainTheme.rest.productName,
                                  scrolledPast: $scrolledPast)
                VStack(spacing: 10) {
                    OrganicScoreHeroClock(dataReady: true) { frame in
                        ScoreRing(
                            model: OrganicScoreVisualModel.resolve(metric: .rest, value: rest, scaleMaximum: 100),
                            tint: StrandPalette.organicRest, score: rest, decimals: 0, frame: frame,
                            diameter: 170, hitDiameter: 170)
                            .frame(width: 170, height: 170)
                    }
                    ForgeScoreCaption(name: DomainTheme.rest.productName, tint: ForgeColor.restInk,
                                      detail: rest.map { ForgeToday.restWord($0).lowercased(with: AppLanguage.activeLocale) })
                    if let m = model {
                        Text("\(DurationText.words(m.night.stages.asleep)) asleep, \(m.night.onsetText) to \(m.night.wakeText)")
                            .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                            .multilineTextAlignment(.center)
                    }
                    MetricUsualLine(text: MetricUsual.sentence(latest: rest, readings: restDays.map { (day: $0.0, value: $0.1) }, key: "sleep_performance") {
                        "\(Int($0.rounded())) %"
                    })
                }
                .frame(maxWidth: .infinity)

                if let m = model {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(rest.map { value -> LocalizedStringKey in
                            let figure = "\(Int(value.rounded())) %"
                            return "Why \(figure)?"
                        } ?? "What shaped it")
                            .font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                        // A factor that has never left zero (last night 0, usually 0) has no nights behind it
                        // yet; it is left out rather than shown as a result.
                        // Typed and filtered in two steps: as one untyped literal with the filter chained on, Xcode
                        // 26's compiler gave up type-checking it ("unable to type-check … in reasonable time").
                        // Last night's efficiency through the night's own resolver (`Night.efficiencyPct`), the
                        // figure the Sleep tab shows for the same night, so the two pages cannot disagree; the
                        // day rows only give the usual. The steadiness row carries the Sleep tab's name for it.
                        let efficiency: SleepModel.Metric = (latest: m.night.efficiencyPct ?? m.efficiency.latest,
                                                             latestDay: m.efficiency.latestDay,
                                                             typical: m.efficiency.typical, series: m.efficiency.series)
                        let allFactors: [(String, SleepModel.Metric)] = [
                            (String(localized: "Hours against your need"), m.hoursVsNeeded),
                            (String(localized: "Efficiency"), efficiency),
                            (String(localized: "Steadiness"), m.consistency),
                            (String(localized: "Restorative sleep"), m.restorative)]
                        let factors = allFactors.filter { factor in
                            let latest: Double = factor.1.latest ?? 0
                            let typical: Double = factor.1.typical ?? 0
                            return !(latest == 0 && typical == 0)
                        }
                        VStack(spacing: 0) {
                            ForEach(Array(factors.enumerated()), id: \.offset) { i, f in
                                if i > 0 { Rectangle().fill(ForgeColor.separator).frame(height: 0.5) }
                                factor(f.0, f.1)
                            }
                        }
                        .forgeCard(radius: ForgeRadius.card, padding: 16)
                    }
                }

                ForgeScoreTrend(title: String(localized: "Your nights"), points: restDays,
                                maxValue: 100, tint: ForgeColor.rest, bars: false,
                                history: TabRoute.metric(HeroRingMetric.rest), loading: !repo.loaded)

                ForgeExplainer(title: "How Rest is made", means: MetricMeaningText.text("sleep_performance")?.means,
                               text: "Rest weighs how long you slept against what you needed, how well you slept, how regular your times were and how much deep and REM sleep you got. Everything is calculated on this iPhone.") { ExplainerScoreInputs.rest }
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .sleep))
        .forgeDetailBar(title: DomainTheme.rest.productName, showsTitle: scrolledPast)
        // Read again when the days land: opened straight after a start, the first read has only the night, so the page
        // kept "Efficiency" alone and no usual for it (photo round of 2026-12-27).
        .task(id: SleepPresentationRevision(repo: repo)) {
            let revision = SleepPresentationRevision(repo: repo)
            guard let read = try? await sleepStore.presentation(repo: repo, revision: revision) else { return }
            readModel = read.model
            readDone = true
        }
    }

    private var restDays: [(String, Double)] {
        repo.days.compactMap { d in
            SleepModel.performanceValue(d, importedSleep: repo.importedSleep, restTraits: repo.restTraits)
                .flatMap { $0.isFinite ? (d.day, $0) : nil }
        }
    }

    /// One factor: last night's value, which way it moved Rest against the wearer's usual, and both on the
    /// 0 to 100 track. Two points either way count as usual.
    private func factor(_ label: String, _ metric: SleepModel.Metric) -> some View {
        let delta: Int = {
            guard let latest = metric.latest, let typical = metric.typical else { return 0 }
            return latest - typical >= 2 ? 1 : (latest - typical <= -2 ? -1 : 0)
        }()
        return ForgeWhyRow(label: label,
                           value: metric.latest.map { "\(Int($0.rounded())) %" } ?? "–",
                           delta: delta,
                           usual: metric.typical.map { String(localized: "usually \(Int($0.rounded())) %") },
                           track: metric.latest.map { ($0, metric.typical) })
    }
}

// MARK: - Shared pieces of the score pages

/// Today's Effort on a 0 to 100 track with the target band marked (the same track the evening note shows).
struct ForgeEffortTargetBar: View {
    let effort: Double
    let target: ClosedRange<Double>
    let scale: EffortScale

    var body: some View {
        let t = ForgeToday.targetText(target, scale: scale)
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(ForgeColor.fill)
                    Capsule().fill(ForgeColor.effort.opacity(ForgeOpacity.band))
                        .frame(width: w * (target.upperBound - target.lowerBound) / 100)
                        .offset(x: w * target.lowerBound / 100)
                    Circle().fill(ForgeColor.effort).frame(width: 12, height: 12)
                        .offset(x: max(0, min(w - 12, w * effort / 100 - 6)))
                }
            }
            .frame(height: 12)
            Text("Effort \(ForgeToday.effortText(effort, scale: scale)), target \(t.low) to \(t.high)")
                .font(ForgeFont.text(.caption)).foregroundStyle(ForgeColor.secondary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
        .accessibilityElement(children: .combine)
    }
}

/// "Last 14 days" as the prototype draws it: the title with a History link beside it, then one value per
/// day in a card, as bars or a line, optionally over a shaded band per day (Effort's daily target).
struct ForgeDailyChart: View {
    let title: String
    let points: [(String, Double)]
    let maxValue: Double
    let tint: Color
    var bars = true
    /// When the keys are positions rather than day keys (a series without dates).
    var indexed = false
    var history: TabRoute? = nil
    /// A band per point (same order as `points`), drawn behind the marks.
    var bands: [ClosedRange<Double>?] = []
    var caption: String? = nil
    /// The label under the newest mark when the keys are positions (`indexed`): the series has no dates,
    /// so only its newest point can be named.
    var lastLabel: String? = nil
    /// The store is still being read, so an empty chart waits instead of saying there are too few days.
    var loading = false
    /// Only the chart, for a card that names it and switches its days (`ForgeScoreTrend`).
    var isBare = false
    @StateObject private var reader = ChartReader()
    @Environment(\.colorScheme) private var colorScheme
    /// The day's band behind its bar. On a light card the usual strength came close to a past day's bar and swallowed
    /// it, so there it is a tint; on a dark card it stays as it was.
    private var bandOpacity: Double { colorScheme == .light ? ForgeOpacity.band / 2 : ForgeOpacity.band }

    /// One place on the axis. A day between two others that has no value keeps its place and stays empty.
    private struct Slot {
        let key: String
        /// Its index in `points`.
        let point: Int?
    }

    private var slots: [Slot] {
        guard !indexed, let first = points.first.flatMap({ StoreReader.localDay(fromKey: $0.0) }), points.count > 1 else {
            return points.indices.map { Slot(key: points[$0].0, point: $0) }
        }
        let index = Dictionary(points.enumerated().map { ($0.element.0, $0.offset) }, uniquingKeysWith: { a, _ in a })
        var out: [Slot] = [], day = first
        while out.count < 60, let last = points.last?.0 {
            let key = Repository.localDayKey(day)
            out.append(Slot(key: key, point: index[key]))
            guard key < last, let next = Calendar.current.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out.last?.key == points.last?.0 ? out : points.indices.map { Slot(key: points[$0].0, point: $0) }
    }

    /// The gaps in places: up to two days a line is drawn across, a bar never.
    private func gaps(_ slots: [Slot]) -> [ChartGapMark] {
        let known = slots.indices.filter { slots[$0].point != nil }
        return ChartGaps.marks(times: known.map { $0 * 86_400 }, kind: bars ? .dailyTotal : .daily).map {
            ChartGapMark(from: $0.from / 86_400, to: $0.to / 86_400, isEstimated: $0.isEstimated, note: $0.note, step: 1)
        }
    }

    private func reading(_ slots: [Slot], _ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let place = Int(spots[index].at.rounded())
        guard slots.indices.contains(place) else { return nil }
        let when = StoreReader.localDay(fromKey: slots[place].key).map { ChartMoment.day($0) } ?? axisLabel(slots, place) ?? "\(place + 1)"
        return ChartReading(value: spots[index].value.map { ChartSpeech.Figure.number(decimals: maxValue <= 21 ? 1 : 0).text($0) } ?? "",
                            when: when, note: spots[index].note)
    }

    /// Grid values on the score's own scale: halves on 0 to 100, sevens on Effort's 0 to 21.
    static func ticks(_ maxValue: Double) -> [Double] {
        maxValue <= 21 ? [0, 7, 14, 21] : [0, 50, 100].filter { $0 <= maxValue }
    }

    /// The weekday letter under a mark, read from its day key; nil for a key that is not a date.
    private func axisLabel(_ slots: [Slot], _ index: Int) -> String? {
        guard slots.indices.contains(index) else { return nil }
        if indexed { return index == slots.count - 1 ? lastLabel : nil }
        // Past two weeks a letter under every mark says nothing: each seventh day by its date.
        if slots.count > 14 {
            guard (slots.count - 1 - index) % 7 == 0, let date = StoreReader.localDay(fromKey: slots[index].key) else { return nil }
            return date.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale))
        }
        return ForgeDailyChart.weekdayLetter(slots[index].key)
    }

    /// The day of a mark in words, or its place in a series without dates.
    private func spokenLabel(_ index: Int) -> String {
        guard !indexed, let date = StoreReader.localDay(fromKey: points[index].0) else {
            return (index == points.count - 1 ? lastLabel : nil) ?? "\(index + 1)"
        }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.activeLocale))
    }

    static func weekdayLetter(_ dayKey: String) -> String? {
        guard let date = StoreReader.localDay(fromKey: dayKey) else { return nil }
        return date.formatted(.dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
    }

    var body: some View {
        if isBare { chart } else { card }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let history {
                    NavigationLink(value: history) {
                        Text("History").font(ForgeFont.body).foregroundStyle(ForgeColor.accent)
                    }
                }
            }
            chart.forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 8) {
            if points.count > 1 {
                let slots = slots, gaps = gaps(slots)
                let places = slots.indices.compactMap { i in slots[i].point.map { (at: i, point: $0) } }
                let spots = ChartReadingMath.spots(places.map { (Double($0.at), points[$0.point].1) }, gaps: gaps)
                ChartReadout(reader, rest: spots.lastIndex { $0.point != nil }) { reading(slots, spots, at: $0) }
                // Days as categories: relative bar and band widths need a categorical axis.
                Chart {
                    ForEach(gaps.filter(\.isEstimated), id: \.from) { gap in
                        ForEach(places.filter { Double($0.at) == gap.from || Double($0.at) == gap.to }, id: \.at) { end in
                            LineMark(x: .value("Day", "\(end.at)"), y: .value("Value", points[end.point].1),
                                     series: .value("Stretch", "gap \(gap.from)"))
                                .lineStyle(ChartLook.estimated()).foregroundStyle(tint.opacity(0.7))
                        }
                    }
                    ForEach(places, id: \.at) { place in
                        let index = place.at, p = points[place.point]
                        // The line breaks at every gap: its stretch is the number of gaps before it.
                        let stretch = "\(gaps.reduce(0) { $0 + ($1.to <= Double(index) ? 1 : 0) })"
                        if place.point < bands.count, let band = bands[place.point] {
                            RectangleMark(x: .value("Day", "\(index)"),
                                          yStart: .value("Low", band.lowerBound), yEnd: .value("High", band.upperBound),
                                          width: .ratio(1))
                                .foregroundStyle(tint.opacity(bandOpacity))
                        }
                        if bars {
                            BarMark(x: .value("Day", "\(index)"), y: .value("Value", p.1), width: .ratio(0.62))
                                .foregroundStyle(tint.opacity(index == slots.count - 1 ? 1 : ChartLook.past))
                                .cornerRadius(ChartLook.barRadius(or: ForgeRadius.xs))
                        } else {
                            AreaMark(x: .value("Day", "\(index)"), y: .value("Value", p.1), series: .value("Stretch", stretch))
                                .interpolationMethod(.monotone)
                                .foregroundStyle(LinearGradient(colors: [tint.opacity(ChartLook.floor), tint.opacity(0)],
                                                                startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Day", "\(index)"), y: .value("Value", p.1), series: .value("Stretch", stretch))
                                .interpolationMethod(.monotone)
                                .lineStyle(ChartLook.line)
                                .foregroundStyle(ChartLook.overTime(tint))
                            if index == slots.count - 1 {
                                PointMark(x: .value("Day", "\(index)"), y: .value("Value", p.1))
                                    .symbolSize(ChartLook.endSymbol).foregroundStyle(tint)
                            }
                        }
                    }
                }
                .chartXScale(domain: slots.indices.map { "\($0)" })
                .chartYScale(domain: 0...maxValue)
                .chartOverlay { ChartReadingLayer($0, reader: reader, spots: spots, axis: .category) { _ in tint } }
                // Real values on labelled axes: the score on the right, the day under each mark.
                .chartYAxis {
                    AxisMarks(position: .trailing, values: Self.ticks(maxValue)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(ForgeColor.separator)
                        AxisValueLabel().font(ForgeFont.text(.caption)).foregroundStyle(ForgeColor.secondary)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: slots.indices.map { "\($0)" }) { value in
                        if let raw = value.as(String.self), let index = Int(raw),
                           let label = axisLabel(slots, index) {
                            // Clear of the 0 at the end of the value axis.
                            AxisValueLabel(verticalSpacing: 10) {
                                Text(label).font(ForgeFont.text(.caption))
                                    .foregroundStyle(index == slots.count - 1 ? ForgeColor.text : ForgeColor.secondary)
                            }
                        }
                    }
                }
                .frame(height: 150)
                .spokenChart(title, .placed(points.enumerated().map { i, p in
                    (at: Double(i), when: spokenLabel(i), value: p.1)
                }), as: .number(decimals: maxValue <= 21 ? 1 : 0),
                             steps: ChartStepSource(reader: reader, count: spots.count) { reading(slots, spots, at: $0) })
                if let caption {
                    Text(caption).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if loading {
                ForgeLinesLoading()
            } else {
                MetricMissing(missing: MissingValue.resolve(.days(have: points.count, need: 2)) ?? .days(1))
            }
        }
    }
}

/// The end of a score's page, folded like on every page about one value: what it means, then "How X is made".
struct ForgeExplainer<Picture: View>: View {
    let title: LocalizedStringKey
    var means: String?
    let text: LocalizedStringKey
    @ViewBuilder var picture: () -> Picture

    var body: some View {
        MetricMeaning {
            VStack(alignment: .leading, spacing: 12) {
                if let means {
                    Text(verbatim: means).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                picture()
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    Text(text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Where a score lies against the wearer's own usual, under its ring.
struct MetricUsualLine: View {
    let text: String?

    var body: some View {
        if let text {
            Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A pushed score page's header as the prototype draws it: an optional overline above the large title.
/// The bar shows the title once the header has scrolled away (`forgeDetailBar`). Nothing stands beside the title
/// (owner, 2026-12-26): a coloured symbol there carried no information and was louder than the page's own figure.
struct ForgeDetailHeader: View {
    let overline: String?
    let title: String
    @Binding var scrolledPast: Bool
    /// Set on a score page that can be turned to another day (`ForgeScoreDayHost`).
    @Environment(\.forgeScoreDay) private var scoreDay

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(ForgeFont.largeTitle).foregroundStyle(ForgeColor.text)
                    .accessibilityAddTraits(.isHeader)
                // Which day the page is about, in sentence case under the title: tracked capitals above
                // it read as a label from another app.
                if let overline, overline != scoreDay?.title {
                    Text(overline).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                }
                if let scoreDay { ForgeScoreDayBar(control: scoreDay).padding(.top, 4) }
            }
            .legibleOnPhoto()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 0 } action: { scrolledPast = $0 }
    }
}

/// The score's name in its colour with a short word under it, between the ring and the page's sentence.
struct ForgeScoreCaption: View {
    let name: String
    let tint: Color
    let detail: String?

    /// The page title already names the score, so under the ring only its verdict is printed ("Low"), in
    /// the score's colour; the name stands in only while there is no verdict yet.
    var body: some View {
        let verdict = detail.map { $0.prefix(1).uppercased(with: AppLanguage.activeLocale) + $0.dropFirst() }
        Text(verdict ?? name)
            .font(ForgeFont.roundedText(.title3, .semibold)).foregroundStyle(tint.legibleText)
            .legibleOnPhoto()
            .accessibilityLabel(Text(verbatim: verdict.map { "\(name), \($0)" } ?? name))
    }
}

/// One "Why N?" row: the factor, its value, which way it moved the score, and a 0 to 100 track with the
/// wearer's usual marked and last night's value as a dot (only for values that live on that scale).
struct ForgeWhyRow: View {
    let label: String
    let value: String
    let delta: Int
    var usual: String? = nil
    /// Last night and the usual value on a 0 to 100 scale, when the factor has one.
    var track: (value: Double, usual: Double?)? = nil
    /// The wearer's usual range on the same 0 to 100 track, drawn as a band behind the dot.
    var band: ClosedRange<Double>? = nil

    // Driver labels come from the analytics package in English; the catalog carries their translations.
    private var labelText: some View {
        Text(LocalizedStringKey(label)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
    }

    private var valueText: some View {
        Text.forgeFigure(value, 17).foregroundStyle(ForgeColor.text).lineLimit(1).fixedSize()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The factor and what it did to the score on one line; the figure and the usual range under it.
            // One long word that does not fit beside it ("Herzfrequenzvariabilität") takes the line to itself: broken
            // in the middle of the word it cannot be read.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    labelText.lineLimit(1)
                    Spacer(minLength: 8)
                    ForgeDirection(delta: delta)
                }
                VStack(alignment: .leading, spacing: 2) {
                    labelText.fixedSize(horizontal: false, vertical: true)
                    ForgeDirection(delta: delta)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                valueText
                Spacer(minLength: 8)
                if let usual {
                    Text(usual).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            if let track {
                GeometryReader { geo in
                    let w = geo.size.width
                    let dot = delta > 0 ? ForgeColor.chargeInk : delta < 0 ? ForgeColor.effortInk : ForgeColor.secondary
                    ZStack(alignment: .leading) {
                        Capsule().fill(ForgeColor.fill).frame(height: 6)
                        if let band {
                            Capsule().fill(ForgeColor.chargeInk.opacity(ForgeOpacity.band))
                                .frame(width: max(6, w * (band.upperBound - band.lowerBound) / 100), height: 10)
                                .offset(x: max(0, min(w - 6, w * band.lowerBound / 100)))
                        }
                        if let usual = track.usual {
                            Capsule().fill(ForgeColor.chargeInk.opacity(0.55)).frame(width: 3, height: 14)
                                .offset(x: max(0, min(w - 3, w * usual / 100 - 1.5)))
                        }
                        // The direction as a symbol too, not by colour alone (Forge round 2026-12-17).
                        Circle().fill(dot).frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(ForgeColor.card, lineWidth: 2))
                            .overlay(Image(systemName: delta > 0 ? "arrow.up" : delta < 0 ? "arrow.down" : "minus")
                                .font(.system(size: 7, weight: .heavy)).foregroundStyle(ForgeColor.card))
                            .offset(x: max(0, min(w - 14, w * track.value / 100 - 7)))
                    }
                    .frame(height: 14)
                }
                .frame(height: 14)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The inline bar of a pushed score page: empty while its own header shows, the title once scrolled.
    func forgeDetailBar(title: String, showsTitle: Bool) -> some View {
        navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(ForgeFont.text(.headline)).foregroundStyle(ForgeColor.text)
                        .opacity(showsTitle ? 1 : 0)
                        .accessibilityHidden(!showsTitle)
                }
            }
    }
}
#endif
