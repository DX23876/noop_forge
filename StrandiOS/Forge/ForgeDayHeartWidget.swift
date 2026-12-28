#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore
import StrandAnalytics
import WhoopStore

/// One read of the day so far, over one clock, for every card that draws it.
struct ForgeDayHeartReading {
    /// What a reload depends on: fresh data, and the day itself, so a card starts over at midnight.
    struct Key: Equatable {
        let refresh: Int
        var dayStart = Calendar.current.startOfDay(for: Date())
    }

    let samples: [(ts: Int, bpm: Double)]
    let night: OverviewHRChart.SleepSpan?
    /// The sessions inside the window.
    let workouts: [OverviewHRChart.WorkoutSpan]
    /// From last night's onset, else midnight, to the clock of the read.
    let window: ClosedRange<Date>
    let summary: DayHeartSummary?
    /// Where nothing was measured, and why.
    var gaps: [ChartGapMark] = []

    /// Same reads and selection as the Deep Timeline's annotations (`FullDayChartView.reloadAnnotations`):
    /// on-device and imported sleeps, the longest one overlapping today as the night, never a nap; the
    /// band starts at the effective onset so a hand-corrected bedtime shows here as it does on Sleep.
    @MainActor static func load(repo: Repository) async -> ForgeDayHeartReading {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now)
        let today = midnight...max(now, midnight.addingTimeInterval(1))
        let sleeps: [OverviewHRChart.SleepSpan] = await repo.allSleepSessions(days: 2).map { s in
            .init(start: Date(timeIntervalSince1970: TimeInterval(s.effectiveStartTs)),
                  end: Date(timeIntervalSince1970: TimeInterval(s.endTs)),
                  label: hoursMinutes(s.endTs - s.effectiveStartTs))
        }
        // The night that ended today opens the window, so a card reads from falling asleep to now.
        let night = OverviewHRChart.mainSleep(sleeps, overlapping: today)
        let start = min(night?.start ?? midnight, midnight)
        let window = start...max(now, start.addingTimeInterval(1))
        let fetched = await repo.hrBuckets(from: Int(start.timeIntervalSince1970),
                                           to: Int(now.timeIntervalSince1970), bucketSeconds: 300)
        let workouts: [OverviewHRChart.WorkoutSpan] = await repo.workoutRows(days: 2, reconcileHrCap: 0).map { w in
            .init(start: Date(timeIntervalSince1970: TimeInterval(w.startTs)),
                  end: Date(timeIntervalSince1970: TimeInterval(w.endTs)),
                  symbol: sportSymbol(w.sport))
        }
        let stress = await StressDayCurve.today(repo: repo,
                                                personalBaseline: PuffinExperiment.stressPersonalBaselineEnabled)?
            .result.timeline ?? []
        let resting = repo.days.last { $0.day == Repository.localDayKey(now) }?.restingHr.map(Double.init)
        let samples = fetched.map { (ts: $0.ts, bpm: $0.bpm) }
        var reading = ForgeDayHeartReading(
            samples: samples, night: night,
            workouts: OverviewHRChart.workouts(workouts, overlapping: window), window: window,
            summary: DayHeartSummary.make(
                samples: samples,
                sleep: night.map { Int($0.start.timeIntervalSince1970)...Int($0.end.timeIntervalSince1970) },
                restingBpm: resting, stress: stress, now: Int(now.timeIntervalSince1970)))
        let facts = await repo.chartGapFacts(from: window.lowerBound, to: window.upperBound)
        reading.gaps = ChartGaps.marks(reading.trendPoints, kind: .pulse, window: window, spacing: 300, facts: facts)
        // A read cut short by the next one may have found nothing: only a finished one is kept.
        if !Task.isCancelled { ForgeDayHeartMemory.keep(reading, strap: repo.deviceId, now: now) }
        return reading
    }

    /// The banked averages as a chart draws them.
    var trendPoints: [TrendPoint] {
        samples.map { TrendPoint(date: Date(timeIntervalSince1970: TimeInterval($0.ts)), value: $0.bpm) }
    }

    private static func hoursMinutes(_ seconds: Int) -> String {
        let h = max(0, seconds) / 3600, m = (max(0, seconds) % 3600) / 60
        return "\(h):\(String(format: "%02d", m))"
    }
}

/// "Your day": the pulse from falling asleep last night to now as a Today widget, coloured on the one pulse scale
/// (blue at rest to red in zone 5). The strap's banked 5-minute averages, last night's sleep band, a sport glyph at
/// each workout, the peak marked on the curve and a dashed line at the resting pulse. Under it the resting pulse,
/// the lowest pulse asleep and the peak with its time, then one line on today's stress that opens Stress.
/// Adopted from DX23876/noop#58 by @sondrealf.
///
/// All figures come from one resolver (`DayHeartSummary`) over the one clock `reload` read, so the curve, its
/// figures and the stress line describe the same window. The card opens the Deep Timeline. Its header shows the one
/// live resolver's pulse (`LiveHeartRateHub`): marked "Now" while a strap or an Apple Watch session streams it, and
/// with its age when it is a watch wearer's newest Apple Health reading. A banked average from hours ago is never
/// shown there, since it would read as the current pulse.
struct ForgeDayHeartWidget: View {
    @FollowsSettings private var followed
    @WatchedRepository(.refresh) private var repo: Repository
    /// Only hands its live pulse to the small observer in the header; the curve does not redraw with every beat.
    @UnobservedAppModel private var model: AppModel
    @EnvironmentObject private var profile: ProfileStore
    /// The banked averages as the curve draws them, built once per read instead of on every redraw.
    @State private var points: [TrendPoint] = []
    @State private var sleepSpan: OverviewHRChart.SleepSpan?
    @State private var workoutSpans: [OverviewHRChart.WorkoutSpan] = []
    @State private var summary: DayHeartSummary?
    /// Where the window starts: last night's onset, else midnight. Set by `reload` with the one clock it read.
    @State private var window: ClosedRange<Date>?
    @State private var gaps: [ChartGapMark] = []
    @StateObject private var reader = ChartReader()
    @StateObject private var companions = ChartCompanions(page: "day")

    private func reading(_ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index]
        let note = [spot.note, companions.shown?.said(at: Date(timeIntervalSince1970: spot.at))].compactMap { $0 }.joined(separator: " · ")
        return ChartReading(value: spot.value.map { String(localized: "\(Int($0.rounded())) bpm") } ?? "",
                            when: ChartMoment.time(spot.at), note: note.isEmpty ? nil : note)
    }

    var body: some View {
        // The same places the curve makes of the same readings and gaps.
        let spots = ChartReadingMath.spots(points.map { ($0.date.timeIntervalSince1970, $0.value) }, gaps: gaps)
        return VStack(alignment: .leading, spacing: 12) {
            LumenOpening(open: .card(.dayHeart)) {
                VStack(alignment: .leading, spacing: 10) {
                    ChartReadingSwitch(reader, reading: { reading(spots, at: $0) }) { header }
                    if points.count >= 2, let window {
                        let values = points.map(\.value)
                        OverviewHRChart(points: points, sleep: sleepSpan, workouts: workoutSpans,
                                        pulseLevel: PulseColorScale.level(profile: profile, days: repo.days),
                                        restingLine: summary?.restingBpm, marksPeak: true,
                                        valueRange: Self.valueRange(values + [summary?.restingBpm].compactMap { $0 }),
                                        xRange: window, height: 170,
                                        dateFormat: { $0.formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale)) },
                                        gaps: gaps, companion: companions.shown, reader: reader)
                            .accessibilityLabel(Text("Heart rate since last night"))
                        figures
                    } else if window == nil {
                        // Still reading: the curve's place, never "no heart rate" before it knows (`LoadPhase`).
                        ForgeLinesLoading(lines: 3).frame(minHeight: 120, alignment: .topLeading)
                    } else {
                        // Says when the curve comes, in one line under the title: an empty card that only said
                        // "nothing stored" held a whole slot and left the next step to guessing (critique 2026-11-28).
                        ForgeTileEmpty(symbol: "waveform.path.ecg",
                                       text: String(localized: "No heart rate from today yet. It appears once your strap syncs."),
                                       tint: StrandPalette.metricRose)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityHint(Text("Opens the full-day heart rate timeline"))
            if points.count >= 2 { ChartCompanionButtons(companions: companions) }
            if let line = stressLine {
                Divider().overlay(ForgeColor.hairline)
                NavigationLink(value: TabRoute.stress) { line }
                    .buttonStyle(LiquidPressStyle())
                    .accessibilityHint(Text("Opens Stress"))
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .task(id: ForgeDayHeartReading.Key(refresh: repo.refreshSeq)) { await reload() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "heart.fill").font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(StrandPalette.metricRose)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your day").font(ForgeFont.rowLabel)
                    .foregroundStyle(ForgeColor.text)
                if let window {
                    Text("\(Self.clock(window.lowerBound)) to now").font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondary)
                }
            }
            Spacer(minLength: 0)
            LiveHeartRateObserver(hub: model.liveHeartRate) { hub in
                if let reading = hub.reading {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: reading.source.isLive ? String(localized: "Now")
                                                             : LiveHeartRateCopy.age(reading, at: hub.resolvedAt))
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        Text("\(reading.bpm)").font(ForgeFont.figure(17))
                            .foregroundStyle(reading.source.isLive ? StrandPalette.metricRose : ForgeColor.secondary)
                            .contentTransition(.numericText())
                        Text("bpm").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
            }
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
        }
    }

    /// Resting, the lowest pulse asleep and the peak with its time: the three facts the curve is read by.
    private var figures: some View {
        HStack(alignment: .top, spacing: 0) {
            figure(String(localized: "At rest"), summary?.restingBpm, note: "bpm")
            Divider().overlay(ForgeColor.hairline).frame(height: 34)
            figure(String(localized: "Lowest asleep"), summary?.asleepLowBpm, note: "bpm")
            Divider().overlay(ForgeColor.hairline).frame(height: 34)
            figure(String(localized: "Peak"), summary?.peakBpm,
                   note: summary?.peakTs.map { Self.clock(Date(timeIntervalSince1970: TimeInterval($0))) } ?? "")
        }
        .accessibilityElement(children: .combine)
    }

    private func figure(_ label: String, _ v: Double?, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Self.whole(v)).font(ForgeFont.figure(24)).foregroundStyle(ForgeColor.text)
                Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8)
    }

    /// "Stress now Moderate · high for about 1 h 30 min": only what today's scored stress says.
    private var stressLine: AnyView? {
        guard let summary, summary.stressNow != nil || summary.highStressMinutes > 0 else { return nil }
        return AnyView(HStack(alignment: .firstTextBaseline, spacing: 8) {
            Capsule().fill(LinearGradient(gradient: StressRamp.gradient, startPoint: .leading, endPoint: .trailing))
                .frame(width: 22, height: 7)
                .accessibilityHidden(true)
            Text("Stress").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            if let level = summary.stressNow {
                Text("now \(Self.stressWord(level))").font(ForgeFont.text(.subheadline))
                    .foregroundStyle(StressRamp.color(level).legibleText)
            }
            if summary.highStressMinutes > 0 {
                Text("high for about \(ForgeNightNeed.durationWords(summary.highStressMinutes))")
                    .font(ForgeFont.text(.subheadline)).foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(ForgeColor.tertiary)
        })
    }

    private static func stressWord(_ level: Double) -> String {
        switch StressBand(score: level) {
        case .low: return String(localized: "Calm")
        case .medium: return String(localized: "Moderate")
        case .high: return String(localized: "High")
        }
    }

    private static func clock(_ d: Date) -> String {
        d.formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
    }

    private static func whole(_ v: Double?) -> String { v.map { String(Int($0.rounded())) } ?? "–" }

    /// The curve as far as it was last drawn stands at once, the read behind it brings the rest.
    private func reload() async {
        if window == nil, let last = ForgeDayHeartMemory.last(strap: repo.deviceId) { show(last) }
        let day = await ForgeDayHeartReading.load(repo: repo)
        guard !Task.isCancelled else { return }
        show(day)
        await companions.load([.hrv, .breathing, .movement, .stress], repo: repo, from: day.window.lowerBound, to: day.window.upperBound)
    }

    private func show(_ day: ForgeDayHeartReading) {
        points = day.trendPoints
        sleepSpan = day.night
        workoutSpans = day.workouts
        window = day.window
        summary = day.summary
        gaps = day.gaps
    }

    /// Whole tens around the day's range, so a resting day and a race day both fill the card.
    static func valueRange(_ values: [Double]) -> ClosedRange<Double> {
        guard let lo = values.min(), let hi = values.max() else { return 40...120 }
        let floor = max(30, ((lo - 5) / 10).rounded(.down) * 10)
        let ceil = max(floor + 30, ((hi + 5) / 10).rounded(.up) * 10)
        return floor...ceil
    }
}
#endif
