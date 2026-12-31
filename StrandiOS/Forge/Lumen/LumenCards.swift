#if os(iOS)
import SwiftUI
import Charts
import StrandDesign
import StrandCore
import StrandAnalytics
import StrandTraining
import WhoopStore

// MARK: - Rows

/// A row to a page: a line glyph, a title with an optional line under it, an optional value and a thin chevron.
struct LumenDestinationRow: View {
    let glyph: LumenGlyph.Kind
    let tint: Color
    let title: String
    var detail: String? = nil
    var value: String? = nil
    var valueColor: Color = ForgeColor.accent

    var body: some View {
        HStack(spacing: 13) {
            LumenGlyph(kind: glyph, size: 21, color: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(LumenType.sans(LumenMetrics.subhead, weight: .semibold))
                    .foregroundStyle(ForgeColor.text)
                if let detail {
                    Text(verbatim: detail).font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.copy)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 5)
            if let value {
                Text(verbatim: value).font(LumenType.sans(LumenMetrics.caption, weight: .semibold)).foregroundStyle(valueColor)
            }
            LumenChevron()
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16).padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(radius: LumenMetrics.rowRadius)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The set's card: the theme's surface with a hairline edge.
    func lumenCard(radius: CGFloat) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(ForgeColor.card))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(LumenPalette.stroke.opacity(0.06), lineWidth: 0.5))
    }
}

/// The heart, vitals, stress and Rest rows.
struct LumenRowWidget: View {
    let piece: LumenPiece
    @WatchedRepository(.derived) private var repo: Repository
    @Environment(\.lumenTodayRings) private var rings
    @ObservedObject private var vitals = ForgeVitalsReadout.shared
    @State private var stressNow: Double? = ForgeLastValues.value(ForgeLastValues.dayKey("lumen.row.stress"))

    var body: some View {
        switch piece {
        case .heartRow:
            LumenOpening(open: .piece(.heartRow)) {
                LumenDestinationRow(glyph: .heart, tint: ForgeColor.accent, title: String(localized: "Heart"))
            }
        case .vitalsRow:
            let watch = toWatch
            LumenOpening(open: .piece(.vitalsRow)) {
                LumenDestinationRow(glyph: .lungs, tint: (watch ?? 0) > 0 ? ForgeColor.effort : ForgeColor.accent,
                                    title: String(localized: "Vitals"),
                                    detail: String(localized: "Five signals, each against your own zone"),
                                    value: watch.map { $0 == 0 ? String(localized: "all in zone") : String(localized: "\($0) to watch") },
                                    valueColor: (watch ?? 0) > 0 ? ForgeColor.effort : ForgeColor.accent)
            }
            .task(id: vitals.key(repo: repo, now: Date())) { await vitals.resolve(repo: repo) }
        case .stressRow:
            LumenOpening(open: .piece(.stressRow)) {
                LumenDestinationRow(glyph: .spark, tint: ForgeColor.accent, title: String(localized: "Stress"),
                                    detail: String(localized: "Low, medium or high, read from your pulse"),
                                    value: stressNow.map { LumenStress.name($0) },
                                    valueColor: stressNow.map { LumenStress.color($0) } ?? ForgeColor.accent)
            }
            .task(id: repo.derivedReload) {
                let now = await LumenStress.summary(repo: repo, now: Date()).stressNow
                guard !Task.isCancelled else { return }
                stressNow = now
                ForgeLastValues.keep(now, ForgeLastValues.dayKey("lumen.row.stress"))
            }
        default:
            LumenOpening(open: .piece(.restRow, shown: .init(rings: rings))) {
                LumenDestinationRow(glyph: .moon, tint: ForgeColor.rest, title: DomainTheme.rest.productName,
                                    detail: String(localized: "Last night, tonight and sleep debt"))
            }
        }
    }

    /// How many vitals sit outside their own band, through the one verdict the Health tab counts
    /// (`ForgeVitalsReadout.Snapshot.headline`); nil until something is judged against a personal band.
    private var toWatch: Int? {
        guard let snapshot = vitals.snapshot, case .counted(let inRange, let of) = snapshot.headline else { return nil }
        return max(0, of - inRange)
    }
}

// MARK: - Last night in one line

/// "Last night · 7h 12m, 7m over your need", with the deep and REM time under it. The night comes from the resolver
/// the Last night card and the Rest page read (`ForgeRecentSleep`), the need from the one the bedtime plan reads.
struct LumenLastNightLine: View {
    @WatchedRepository(.refresh, .data(.sleep), .data(.daily)) private var repo: Repository
    @Environment(\.lumenTodayRings) private var rings
    @State private var night: ForgeRecentSleep.Night? = ForgeLastNightWidget.knownNight()
    @State private var loaded = ForgeLastNightWidget.knownNight() != nil

    var body: some View {
        LumenOpening(open: .piece(.lastNight, shown: .init(rings: rings))) {
            HStack(spacing: 13) {
                LumenGlyph(kind: .moon, size: 19, color: ForgeColor.rest)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: headline).font(LumenType.sans(LumenMetrics.footnote)).foregroundStyle(LumenPalette.inkSoft)
                    if let night {
                        Text(String(localized: "Deep \(LumenText.duration(night.deep)) · REM \(LumenText.duration(night.rem))"))
                            .font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.faint)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: LumenMetrics.rowRadius, style: .continuous)
                .fill(ForgeColor.rest.opacity(0.09))
                // On white paper the tint alone goes grey; Forge lays it on the card's own surface.
                .background(LumenSet.isForge ? ForgeColor.card : .clear, in: .rect(cornerRadius: LumenMetrics.rowRadius, style: .continuous)))
            .overlay(RoundedRectangle(cornerRadius: LumenMetrics.rowRadius, style: .continuous)
                .strokeBorder(ForgeColor.rest.opacity(0.2), lineWidth: 0.5))
            .accessibilityElement(children: .combine)
        }
        .task(id: repo.reloadKey(.sleep, .daily)) {
            let latest = await ForgeRecentSleep.load(repo: repo, days: 3).nights.max { $0.end < $1.end }
            guard !Task.isCancelled else { return }
            night = latest
            loaded = true
        }
    }

    private var headline: String {
        guard let night else {
            return loaded ? String(localized: "Last night · no sleep recorded yet") : String(localized: "Last night")
        }
        // A night that ended within a day and a half is last night; an older one is named by its date.
        let lead = Date().timeIntervalSince(night.end) < 36 * 3_600 ? String(localized: "Last night")
            : night.end.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))
        let asleep = night.asleepMinutes.rounded()
        let span = LumenText.duration(asleep)
        // The night against the need it was scored with, as the Sleep page states it, never tonight's plan.
        let need = ForgeNightNeed.needMin(wakeDay: Repository.localDayKey(night.end), repo: repo)
        switch SleepNeedGap.resolve(asleepMin: night.asleepMinutes, needMin: need) {
        case .more(let m)?: return String(localized: "\(lead) · \(span), \(LumenText.duration(Double(m))) over your need")
        case .short(let m)?: return String(localized: "\(lead) · \(span), \(LumenText.duration(Double(m))) short of your need")
        case .onNeed?: return String(localized: "\(lead) · \(span), your need met")
        case nil: return "\(lead) · \(span)"
        }
    }
}

// MARK: - The coach

/// "Ask the coach": the coach's symbol, a title and one line, opening the conversation.
struct LumenCoachCard: View {
    var body: some View {
        LumenOpening(open: .piece(.coach)) {
            HStack(spacing: 16) {
                Image(systemName: LumenPiece.coach.symbol).font(.system(size: 22, weight: .regular))
                    .foregroundStyle(LumenPalette.nightLight)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ask the coach").font(LumenType.sans(20, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Text("Open the conversation and ask about your record.")
                        .font(LumenType.sans(LumenMetrics.footnote)).foregroundStyle(LumenPalette.copy)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                LumenChevron(size: 10, color: LumenPalette.nightLight)
            }
            .padding(.horizontal, 20).padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard(radius: LumenMetrics.panelRadius)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Today's session

/// "TODAY'S SESSION": the session recorded today, else today's planned routine, else a way to choose one. The
/// session is the one the workouts page lists, the routine the one the week plan names for today.
struct LumenSessionCard: View {
    @WatchedRepository(.titles, .data(.workouts), .data(.strength)) private var repo: Repository
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = ""
    @State private var read: Read? = ForgeLastValues.value(ForgeLastValues.dayKey("lumen.session"))

    struct Read {
        var workout: WorkoutRow?
        var routine: String?
    }

    var body: some View {
        LumenOpening(open: open) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    LumenSectionLabel(text: String(localized: "Today's session"), color: ForgeColor.effort)
                    Text(verbatim: title).font(LumenType.sans(20, weight: .semibold)).foregroundStyle(ForgeColor.text)
                        .lineLimit(2)
                    Text(verbatim: line).font(LumenType.sans(LumenMetrics.footnote)).foregroundStyle(LumenPalette.copy)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                LumenChevron(size: 10, color: LumenPalette.faint)
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard(radius: LumenMetrics.panelRadius)
            .accessibilityElement(children: .combine)
        }
        .task(id: repo.reloadKey(.workouts, .strength)) { await load() }
    }

    private var title: String {
        if let w = read?.workout { return Repository.sessionName(w, titles: repo.sessionTitles) }
        if let routine = read?.routine { return routine }
        return String(localized: "Choose a session")
    }

    private var line: String {
        if let w = read?.workout {
            let minutes = Double(max(0, w.endTs - w.startTs)) / 60
            if let strain = w.strain {
                let effort = ForgeToday.effortText(strain, scale: UnitPrefs.resolveEffortScale(effortScaleRaw))
                return String(localized: "\(LumenText.duration(minutes)) · \(DomainTheme.effort.productName) \(effort)")
            }
            return LumenText.duration(minutes)
        }
        if read?.routine != nil { return String(localized: "Planned for today") }
        return String(localized: "Your recorded workout appears here after it ends.")
    }

    private var open: LumenOpen {
        .piece(.session, shown: .init(workout: read?.workout.map { ($0.startTs, $0.sport) }, hasRoutine: read?.routine != nil))
    }

    private func load() async {
        let today = Repository.localDayKey(Date())
        let rows = await repo.workoutRows(days: 2, reconcileHrCap: 0)
        let plan = await repo.nativeTrainingPlan()
        guard !Task.isCancelled else { return }
        let workout = rows.filter { Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval($0.endTs))) == today }
            .max { $0.endTs < $1.endTs }
        let next = Read(workout: workout, routine: await TrainingHubModel.openToday(in: plan, repo: repo).first?.title)
        read = next
        ForgeLastValues.keep(next, ForgeLastValues.dayKey("lumen.session"))
    }
}

// MARK: - What today has cost

/// "WHAT TODAY HAS COST": the day's burn so far, its resting and active parts as one bar, where the day is heading
/// and how much of it was measured. The figures are the Energy page's (`Repository.energySummaries`).
struct LumenEnergyCard: View {
    @WatchedRepository(.derived) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @State private var summary: DailyEnergySummary? = ForgeLastValues.value(ForgeLastValues.dayKey("lumen.energy"))
    @State private var loaded = false

    private static let basal = ForgeColor.accent
    private static let active = LumenPalette.activeEnergy

    var body: some View {
        LumenOpening(open: .piece(.energy)) {
            VStack(alignment: .leading, spacing: 11) {
                LumenSectionLabel(text: String(localized: "What today has cost"))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .lastTextBaseline, spacing: 7) {
                        Text(verbatim: summary?.totalBurnedSoFar.map(LumenText.grouped) ?? "—")
                            .font(LumenType.outfit(40, weight: .thin)).tracking(-1.4)
                            .foregroundStyle(ForgeColor.text).monospacedDigit()
                        if summary?.totalBurnedSoFar != nil {
                            Text(verbatim: "kcal").font(LumenType.sans(LumenMetrics.caption))
                                .foregroundStyle(LumenPalette.copy.opacity(0.82))
                        }
                    }
                    .frame(minHeight: 40, alignment: .bottom)
                    if summary?.totalBurnedSoFar != nil {
                        Text("so far today").font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.copy.opacity(0.82))
                    } else if loaded {
                        Text("Energy appears as soon as a connected source records activity.")
                            .font(LumenType.sans(LumenMetrics.footnote)).foregroundStyle(LumenPalette.copy)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let summary, let basal = summary.basalBurnedSoFar, let active = summary.activeBurnedSoFar, basal + active > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        GeometryReader { proxy in
                            HStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: LumenMetrics.barRadius, style: .continuous).fill(Self.basal)
                                    .frame(width: max(0, (proxy.size.width - 2) * basal / (basal + active)))
                                RoundedRectangle(cornerRadius: LumenMetrics.barRadius, style: .continuous).fill(Self.active)
                                    .frame(width: max(0, (proxy.size.width - 2) * active / (basal + active)))
                            }
                        }
                        .frame(height: 6)
                        HStack(spacing: 12) {
                            legend(Self.basal, String(localized: "resting \(LumenText.grouped(basal))"))
                            legend(Self.active, String(localized: "active \(LumenText.grouped(active))"))
                        }
                    }
                }
                if let range = summary?.projectedRangeKcal {
                    Text("Heading for \(LumenText.grouped(range.lowerBound)) to \(LumenText.grouped(range.upperBound)) by midnight.")
                        .font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.copy)
                        .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                }
                if let overall = summary?.coverage.overall, summary?.totalBurnedSoFar != nil {
                    Text("\(Int((overall * 100).rounded()))% of today so far was measured.")
                        .font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.copy.opacity(0.82))
                        .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, LumenMetrics.cardPadding).padding(.top, 16).padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard(radius: LumenMetrics.panelRadius)
        }
        .task(id: repo.derivedReload) {
            let today = await LumenEnergy.today(repo: repo, profile: profile)
            guard !Task.isCancelled else { return }
            summary = today
            loaded = true
            ForgeLastValues.keep(today, ForgeLastValues.dayKey("lumen.energy"))
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: LumenMetrics.swatchRadius, style: .continuous).fill(color).frame(width: 7, height: 7)
            Text(verbatim: text).font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.copy).monospacedDigit()
        }
    }
}

// MARK: - The day so far

/// "THE DAY SO FAR": the pulse from falling asleep last night to now, with the sleep and each session as bands, the
/// resting pulse as a dashed rule and the peak marked; under it resting, the lowest asleep and the peak, then one line
/// on stress. The reads and the figures are the day-heart card's (`DayHeartSummary`), over one clock.
struct LumenDayCard: View {
    @FollowsSettings private var followed
    @WatchedRepository(.refresh) private var repo: Repository
    @State private var points: [(time: Date, bpm: Double)] = []
    @State private var sleep: (start: Date, end: Date)?
    @State private var sessions: [(start: Date, end: Date, symbol: String)] = []
    @State private var summary: DayHeartSummary?
    @State private var window: ClosedRange<Date>?
    /// Where nothing was measured since last night, and why.
    @State private var gaps: [ChartGapMark] = []
    @StateObject private var reader = ChartReader()

    private var domain: ClosedRange<Double> {
        let values = points.map(\.bpm) + [summary?.restingBpm].compactMap { $0 }
        let lo = ((values.min() ?? 50) - 2) / 5, hi = ((values.max() ?? 120) + 1) / 5
        let floor = lo.rounded(.down) * 5, ceil = hi.rounded(.up) * 5
        let lower = max(30, floor)
        return lower...max(lower + 15, ceil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LumenOpening(open: .piece(.day)) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        LumenSectionLabel(text: String(localized: "The day so far"))
                        Spacer()
                        if let window {
                            Text(verbatim: "\(LumenText.clock(window.lowerBound)) → \(LumenText.clock(window.upperBound))")
                                .font(LumenType.sans(LumenMetrics.caption)).monospacedDigit().foregroundStyle(LumenPalette.faint)
                        }
                    }
                    if points.count >= 2, let window {
                        let spots = spots
                        ChartReadout(reader, rest: spots.lastIndex { $0.point != nil }) { reading(spots, at: $0) }
                        chart(window, spots: spots).frame(height: 176)
                        stats
                    } else if window != nil {
                        Text("No heart-rate samples were recorded for this span.")
                            .font(LumenType.sans(LumenMetrics.subhead)).foregroundStyle(LumenPalette.copy)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForgeLinesLoading(lines: 2)
                    }
                }
                .contentShape(Rectangle())
            }
            if points.count >= 2, let summary, summary.stressNow != nil || summary.highStressMinutes > 0 {
                LumenOpening(open: .tab(.stress)) { stressRow(summary) }
            }
        }
        .padding(.horizontal, LumenMetrics.cardPadding).padding(.top, 16).padding(.bottom, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(radius: LumenMetrics.ribbonRadius)
        .task(id: ForgeDayHeartReading.Key(refresh: repo.refreshSeq)) { await reload() }
    }

    private func chart(_ window: ClosedRange<Date>, spots: [ChartSpot]) -> some View {
        let domain = self.domain
        let peak = summary.flatMap { s in s.peakBpm.flatMap { bpm in s.peakTs.map { (Date(timeIntervalSince1970: TimeInterval($0)), bpm) } } }
        // One gradient each for the whole trace, not one per five minutes of the day.
        let area = LinearGradient(colors: [LumenPalette.dayArea.opacity(0.16), LumenPalette.dayArea.opacity(0)],
                                  startPoint: .top, endPoint: .bottom)
        let trace = LinearGradient(colors: LumenPalette.dayLine, startPoint: .top, endPoint: .bottom)
        // The trace breaks where nothing was measured.
        let drawn = points.map { (time: $0.time, bpm: $0.bpm, stretch: TrendChart.stretch($0.time, over: gaps)) }
        let bridges = TrendChart.bridges(points.map { TrendPoint(date: $0.time, value: $0.bpm) }, over: gaps)
        return Chart {
            if let sleep {
                band(from: sleep.start, to: min(sleep.end, window.upperBound), tint: ForgeColor.rest, symbol: "moon.fill",
                     symbolTint: LumenPalette.nightLight, domain: domain)
            }
            ForEach(Array(sessions.enumerated()), id: \.offset) { _, s in
                band(from: s.start, to: max(s.end, s.start.addingTimeInterval(600)), tint: ForgeColor.effort, symbol: s.symbol,
                     symbolTint: ForgeColor.effort, domain: domain)
            }
            if let resting = summary?.restingBpm {
                RuleMark(y: .value("Resting", resting))
                    .foregroundStyle(LumenPalette.stroke.opacity(0.22))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .bottom, alignment: .trailing, spacing: 1) {
                        Text("resting \(Int(resting.rounded()))").font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.faint)
                    }
            }
            ForEach(bridges, id: \.id) { bridge in
                ForEach(bridge.ends) { p in
                    LineMark(x: .value("Time", p.date), y: .value("bpm", p.value), series: .value("Stretch", bridge.id))
                        .foregroundStyle(LumenPalette.dayArea.opacity(0.7))
                        .lineStyle(ChartLook.estimated())
                }
            }
            ForEach(Array(drawn.enumerated()), id: \.offset) { _, p in
                AreaMark(x: .value("Time", p.time), yStart: .value("Floor", domain.lowerBound), yEnd: .value("bpm", p.bpm),
                         series: .value("Stretch", p.stretch))
                    .foregroundStyle(area)
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", p.time), y: .value("bpm", p.bpm), series: .value("Stretch", p.stretch))
                    .foregroundStyle(trace)
                    .lineStyle(ChartLook.line)
                    .interpolationMethod(.monotone)
            }
            if let last = points.last {
                PointMark(x: .value("Time", last.time), y: .value("bpm", last.bpm))
                    .symbolSize(ChartLook.endSymbol).foregroundStyle(LumenPalette.dayArea)
            }
            if let peak, !sessions.contains(where: { peak.0 >= $0.start && peak.0 <= $0.end }) {
                PointMark(x: .value("Time", peak.0), y: .value("bpm", peak.1))
                    .symbolSize(22).foregroundStyle(ForgeColor.effort)
                    .annotation(position: .trailing, spacing: 3) {
                        Text(verbatim: "\(Int(peak.1.rounded()))").font(LumenType.sans(LumenMetrics.eyebrow, weight: .semibold))
                            .foregroundStyle(ForgeColor.effort)
                    }
            }
        }
        .padding(.top, 22)
        .chartXScale(domain: window.lowerBound...max(window.upperBound, window.lowerBound.addingTimeInterval(3600)))
        .chartYScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: ChartLook.grid).foregroundStyle(LumenPalette.stroke.opacity(0.08))
                AxisValueLabel().font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.faint)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisValueLabel(format: .dateTime.hour()).font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.faint)
            }
        }
        .chartOverlay { proxy in
            ChartReadingLayer(proxy, reader: reader, spots: spots) { _ in LumenPalette.dayArea }
        }
        .chartSteps(reader, count: spots.count, summary: "") { reading(spots, at: $0) }
        .accessibilityLabel(Text("Heart rate since last night"))
    }

    private var spots: [ChartSpot] {
        ChartReadingMath.spots(points.map { (at: $0.time.timeIntervalSince1970, value: $0.bpm) }, gaps: gaps)
    }

    private func reading(_ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index]
        return ChartReading(value: spot.value.map { String(localized: "\(Int($0.rounded())) bpm") } ?? "",
                            when: ChartMoment.time(spot.at), note: spot.note)
    }

    @ChartContentBuilder
    private func band(from: Date, to: Date, tint: Color, symbol: String, symbolTint: Color,
                      domain: ClosedRange<Double>) -> some ChartContent {
        RectangleMark(xStart: .value("From", from), xEnd: .value("To", to),
                      yStart: .value("Floor", domain.lowerBound), yEnd: .value("Top", domain.upperBound))
            .foregroundStyle(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.04)], startPoint: .top, endPoint: .bottom))
        RectangleMark(xStart: .value("From", from), xEnd: .value("To", to),
                      yStart: .value("Top", domain.upperBound - (domain.upperBound - domain.lowerBound) * 0.012),
                      yEnd: .value("Top", domain.upperBound))
            .foregroundStyle(tint.opacity(0.9))
            .annotation(position: .top, alignment: .center, spacing: 5) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(symbolTint)
            }
    }

    private var stats: some View {
        let items: [(String, Double?, String?)] = [
            (String(localized: "Resting"), summary?.restingBpm, nil),
            (String(localized: "Asleep low"), summary?.asleepLowBpm, nil),
            (String(localized: "Peak"), summary?.peakBpm,
             summary?.peakTs.map { LumenText.clock(Date(timeIntervalSince1970: TimeInterval($0))) }),
        ]
        return HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.0).font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.copy)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: item.1.map { "\(Int($0.rounded()))" } ?? "—").font(LumenType.outfit(LumenMetrics.title3))
                            .monospacedDigit().foregroundStyle(ForgeColor.text)
                        Text(verbatim: item.2 ?? "bpm").font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.faint)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if i < items.count - 1 {
                    Rectangle().fill(LumenPalette.stroke.opacity(0.06)).frame(width: 0.5, height: 28).padding(.trailing, 10)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stressRow(_ summary: DayHeartSummary) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: LumenMetrics.swatchRadius, style: .continuous)
                .fill(LinearGradient(colors: [LumenPalette.stressLow, LumenPalette.stressMedium, LumenPalette.stressHigh],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 18, height: 6)
            Text("Stress").font(LumenType.sans(LumenMetrics.caption, weight: .semibold)).foregroundStyle(ForgeColor.text)
            if let now = summary.stressNow {
                Text("\(LumenStress.name(now)) now").font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenStress.color(now))
            }
            if summary.highStressMinutes > 0 {
                Text("· high for about \(LumenText.duration(Double(summary.highStressMinutes)))")
                    .font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.copy)
            }
            Spacer(minLength: 4)
            LumenChevron()
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(minHeight: 36)
        .contentShape(Rectangle())
        .padding(.top, 2)
    }

    /// The day-heart card's own read, so the two cards can never tell different days; what it last drew stands at once.
    private func reload() async {
        if window == nil, let last = ForgeDayHeartMemory.last(strap: repo.deviceId) { show(last) }
        let day = await ForgeDayHeartReading.load(repo: repo)
        guard !Task.isCancelled else { return }
        show(day)
    }

    private func show(_ day: ForgeDayHeartReading) {
        points = day.samples.map { (time: Date(timeIntervalSince1970: TimeInterval($0.ts)), bpm: $0.bpm) }
        sleep = day.night.map { ($0.start, $0.end) }
        sessions = day.workouts.map { ($0.start, $0.end, $0.symbol) }
        window = day.window
        summary = day.summary
        gaps = day.gaps
    }
}
#endif
