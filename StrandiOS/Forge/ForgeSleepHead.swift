#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

// Analysis migration required: no. Presentation of stored nights only; the gap to the need is the core's
// `SleepNeedGap` over the need each night was already scored with.

/// The one place the Sleep page resolves a night against its need: the head's sentence, the week's line and Today's line
/// read it, so they cannot name different gaps or different needs for the same night.
@MainActor
enum ForgeNightNeed {
    /// The local day the night ended on: the key its stored row and its need are filed under.
    static func wakeDay(_ night: Night) -> String {
        Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(night.session.endTs)))
    }

    /// The need this night was scored with: an imported figure for that day wins, else the one stored beside
    /// its Rest score (AI-34).
    static func needMin(_ night: Night, repo: Repository) -> Double {
        needMin(wakeDay: wakeDay(night), repo: repo)
    }

    /// The same need by the day's key, for a readout that holds the night in another shape (Today's line).
    static func needMin(wakeDay day: String, repo: Repository) -> Double {
        return repo.importedSleep[day]?.needMin ?? SleepModel.needMin(forDay: day, restTraits: repo.restTraits)
    }

    static func gap(_ night: Night, repo: Repository) -> SleepNeedGap? {
        SleepNeedGap.resolve(asleepMin: night.stages.asleep, needMin: needMin(night, repo: repo))
    }

    /// "1 h 12 min", "45 min", "2 h": a length said in words rather than on a clock face.
    static func durationWords(_ minutes: Int) -> String { DurationText.words(minutes) }

    /// The night against its need in one line.
    static func sentence(_ gap: SleepNeedGap) -> String {
        switch gap {
        case .onNeed: return String(localized: "Right on your need")
        case .more(let m): return String(localized: "\(durationWords(m)) more than you need")
        case .short(let m): return String(localized: "\(durationWords(m)) short of your need")
        }
    }
}

/// The head of the Sleep page: time asleep on a row of its own, the night under it as one band from bedtime to wake with
/// the need as a tick, then the gap in words and Rest as a small figure. While last night is still syncing or being worked out the head says so on its first
/// line and keeps the night it already has below, so the page never empties while it waits.
struct ForgeSleepHead: View {
    let night: Night
    /// "Asleep last night" or "Asleep, Thu to Fri": the night the figures belong to.
    let overline: String
    let rest: Double?
    @WatchedRepository(.refresh) private var repo: Repository
    let gap: SleepNeedGap?
    let typicalAsleepMin: Double?
    /// How many nights that usual stands on (`NightSummaryFacts.typicalAsleepNights`).
    var typicalNights: Int = 0
    /// The newest night's wake time, for the status line (nil when no night is known).
    let latestWakeTs: Int?
    /// Held off until the page has read its nights, so the status never flashes on open.
    let showsStatus: Bool
    /// The theme's place behind the page, which carries the night's curve on its lake.
    let place: ForgePlaceState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsStatus {
                SleepFreshnessNote(latestWakeTs: latestWakeTs) { words in statusLine(words) }
            }
            NavigationLink(value: TabRoute.metric("sleep_total_min")) { durationBlock }
                .buttonStyle(LiquidPressStyle())
            if ForgePlace.isActive, night.stages.asleep > 0 {
                ForgePlaceRoom(state: place, tab: .sleep, height: 20)
                ForgeNightLake(night: night).id(night.session.startTs)
            }
            Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
            NavigationLink(value: restRoute) { ForgeHeadRestRow(rest: rest) }
                .buttonStyle(LiquidPressStyle())
            if rest != nil, case .short = gap, !repo.activeDeviceIsOura, !repo.activeDeviceIsAppleWatch {
                Text("Your score also reflects sleep efficiency, regularity, and time in deep and REM sleep.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// An earlier night opens its own day; the page of the newest one describes last night.
    private var restRoute: ForgeRoute {
        func day(_ ts: Int) -> String { Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(ts))) }
        let wake = day(night.session.endTs)
        guard let latestWakeTs, wake < day(latestWakeTs) else { return .rest(rest) }
        return .scoreDay(.rest, day: wake)
    }

    private func statusLine(_ words: SleepFreshnessWords) -> some View {
        let working = words.status == .syncing || words.status == .calculating
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: words.symbol)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.accent)
                    .symbolEffect(.pulse, options: .repeating, isActive: working)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    if let message = words.message {
                        Text(message).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
        }
    }

    @ViewBuilder private var durationBlock: some View {
        let asleep = night.stages.asleep
        VStack(alignment: .leading, spacing: 4) {
            Text(overline).font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
            if asleep > 0 {
                Text.forgeFigure(DurationText.words(asleep), 64).foregroundStyle(ForgeColor.text)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                let needMinutes = ForgeNightNeed.needMin(night, repo: repo)
                // On a lake the night is drawn larger, on the water below.
                if !ForgePlace.isActive {
                    ForgeNightBand(night: night, needMin: needMinutes)
                        .padding(.top, 4).padding(.bottom, 8)
                }
                if let gap {
                    // The night's verdict against its need, once and in words; the tick on the band shows the same.
                    Text(ForgeNightNeed.sentence(gap))
                        .font(ForgeFont.rowLabel)
                        .foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if needMinutes.isFinite, needMinutes > 0 {
                    HStack(spacing: 6) {
                        // The mark on the band above, so the line also says what the mark is.
                        if !ForgePlace.isActive { Capsule().fill(ForgeColor.text).frame(width: 2, height: 12).accessibilityHidden(true) }
                        Text("\(ForgeNightNeed.durationWords(Int(needMinutes.rounded()))) needed")
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let typicalAsleepMin {
                    Text(ForgeSleepView.usualText(typicalAsleepMin, nights: typicalNights))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("No sleep was measured for this night.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The night as one band from bedtime to wake: every stage in its colour, the need as a tick. A night that fell short of
/// its need ends before the tick, and the empty rest of the track is what was missing (`SleepNeedMark` in the core).
struct ForgeNightBand: View {
    let night: Night
    let needMin: Double

    private static let height: CGFloat = 14

    var body: some View {
        let runs = ForgeStageLanes.smoothed(night)
        let origin = Night.chartOrigin
        let span = max(1, (runs.map(\.end).max() ?? 1) - origin)
        let mark = SleepNeedMark.resolve(start: origin, end: origin + span,
                                         asleep: runs.filter { $0.stage != .awake }.map { (start: $0.start, end: $0.end) },
                                         asleepMin: night.stages.asleep, needMin: needMin)
        let filled = CGFloat(mark?.night ?? 1)
        VStack(alignment: .leading, spacing: 6) {
            if !runs.isEmpty {
                GeometryReader { geo in
                    let width = geo.size.width * filled
                    ZStack(alignment: .topLeading) {
                        Capsule().fill(ForgeColor.text.opacity(0.1))
                        ZStack(alignment: .topLeading) {
                            ForEach(runs) { run in
                                ThemeStageBlock(run.stage, radius: 0)
                                    .frame(width: max(1, CGFloat((run.end - run.start) / span) * width), height: Self.height)
                                    .offset(x: CGFloat((run.start - origin) / span) * width)
                            }
                        }
                        .frame(width: width, height: Self.height, alignment: .topLeading)
                        .clipShape(Capsule())
                        if let mark {
                            Capsule().fill(ForgeColor.text)
                                .frame(width: 2, height: Self.height + 8)
                                .offset(x: min(geo.size.width - 2, max(0, CGFloat(mark.need) * geo.size.width - 1)), y: -4)
                        }
                    }
                }
                .frame(height: Self.height)
                .padding(.vertical, 4)
            }
            HStack(spacing: 8) {
                Text(night.onsetText)
                Spacer(minLength: 8)
                Text(night.wakeText)
            }
            .font(ForgeFont.caption.monospacedDigit()).foregroundStyle(ForgeColor.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(night.onsetText) to \(night.wakeText)"))
    }
}

/// Rest in the head's second row: a small ring with the score, its name and its word beside it.
struct ForgeHeadRestRow: View {
    let rest: Double?
    private static let diameter: CGFloat = 44
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ScoreRingStyle.storageKey) private var styleRaw = ScoreRingStyle.followsTheme

    private var fraction: Double { min(max((rest ?? 0) / 100, 0), 1) }

    var body: some View {
        let kind = ScoreRingStyle.resolve(styleRaw)
        HStack(spacing: 12) {
            // The ring of the other pages where the theme or the wearer chose one of the drawn kinds.
            if kind.isStyled, let rest {
                StyledScoreRing(kind: kind, metric: .rest, fraction: fraction, text: "\(Int(rest.rounded()))",
                                tint: ForgeColor.rest, diameter: Self.diameter)
            } else {
            ZStack {
                Circle().stroke(ForgeColor.rest.opacity(ForgeOpacity.wash), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: drawn ? fraction : 0)
                    .stroke(AngularGradient(colors: [ForgeColor.rest.opacity(0.65), ForgeColor.rest], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(360 * max(fraction, 0.01))),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if let rest {
                    Text(verbatim: "\(Int(rest.rounded()))")
                        .font(ForgeFont.figure(17)).foregroundStyle(ForgeColor.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Image(systemName: "moon.zzz").font(.system(.body)).foregroundStyle(ForgeColor.tertiary)
                }
            }
            .frame(width: Self.diameter, height: Self.diameter)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(DomainTheme.rest.productName).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(rest.map { ForgeToday.restWord($0) } ?? String(localized: "Not scored yet"))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.tertiary)
        }
        .frame(minHeight: NoopButtonMetrics.minHitTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(DomainTheme.rest.productName))
        .accessibilityValue(Text(rest.map { "\(ForgeShareRing.percent($0)), \(ForgeToday.restWord($0))" }
                                 ?? String(localized: "Not scored yet")))
        .revealWhenVisible {
            if reduceMotion { drawn = true; return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.9)) { drawn = true }
        }
    }
}
#endif
