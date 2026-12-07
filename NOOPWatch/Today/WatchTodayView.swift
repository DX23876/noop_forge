import SwiftUI
import StrandDesign
import StrandWatchLink

// MARK: - WatchTodayView — page 1 of the deck
//
// The day at a glance, Apple fitness style on the true black canvas: the three NOOP scores as concentric
// glowing rings (Charge outside, Effort, Rest inside) with the wrist's own live pulse inside them and the
// numbers and names beneath, over a glow in the Charge colour. No title and no "as of today" stamp: the
// page is today by definition, and only an aged bundle says how old it is. Below, one tile per thing the phone has data for;
// each opens its detail page. A tap on a ring opens that score.
//
// Honesty carries through from the phone: a calibrating, missing or aged-out score draws an empty track
// and a dash, never a number. Every value comes from `TodayContext`, read once per drawing, so a tile and
// the page it opens agree.
struct WatchTodayView: View {
    @Environment(WatchLink.self) private var link
    @Environment(WatchLiveHR.self) private var liveHR
    /// Pushes a detail page onto the page's stack. A ring tap has no NavigationLink of its own (the
    /// finger's distance from the centre picks the ring), so it goes through the stack's path, the same
    /// one the tiles' value links push onto.
    var open: (TodayDetail) -> Void = { _ in }

    var body: some View {
        let ctx = TodayContext(link: link)
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeWatchPalette.Metrics.spacing) {
                if link.needsAppUpdate { TodayUpdateBanner() }
                if ctx.hasNothing {
                    TodayEmptyState()
                } else {
                    TodayHero(ctx: ctx, liveHR: liveHR, onSelect: open)
                        // The light rides with the rings, so the tiles below scroll over plain black.
                        .background(alignment: .top) {
                            TodayGlow(color: ctx.glowColor)
                                .frame(width: 320, height: 300)
                                .offset(y: -70)
                        }
                    if link.isWaitingForPhone { TodayWaitingLine() }
                    TodayTiles(ctx: ctx)
                }
            }
            .scenePadding(.horizontal)
        }
        .scrollBounceBehavior(.basedOnSize)
        .watchCanvas()
        .onAppear { liveHR.start() }
        .onDisappear { liveHR.stop() }
    }
}

// MARK: - Hero: rings with the pulse inside, the three scores, a glow in the Charge colour

struct TodayHero: View {
    let ctx: TodayContext
    let liveHR: WatchLiveHR
    let onSelect: (TodayDetail) -> Void

    var body: some View {
        let scores = ctx.scores
        // Activity-style: the rings as large as the round display allows, the wrist's own pulse inside
        // them, then the three numbers in a row, each opening its score. Fresh scores carry no stamp;
        // only an aged bundle says how old it is.
        VStack(spacing: 10) {
            ZStack {
                TodayRings(scores: scores, onSelect: onSelect)
                TodayRingCenter(liveHR: liveHR)
            }
            .frame(width: 136, height: 136)
            .frame(maxWidth: .infinity)
            HStack(alignment: .top, spacing: 2) {
                ForEach(scores) { score in
                    NavigationLink(value: score.detail) { TodayLegendRow(score: score) }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                }
            }
            if let snap = ctx.snapshot, snap.isStale(now: ctx.now) {
                Text(String(localized: "stale · \(snap.freshnessText(now: ctx.now))"))
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .watchDimmable()
            }
        }
        .padding(.bottom, 6)
    }
}

/// The light behind the hero: the Charge colour falling off into the black, so the page opens in the
/// colour of the morning's score. Gone in Always On, where only data stays lit.
struct TodayGlow: View {
    let color: Color
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        RadialGradient(colors: [color.opacity(isLuminanceReduced ? 0 : 0.38), color.opacity(0)],
                       center: .center, startRadius: 4, endRadius: 150)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The three scores as one Activity-style stack, each ring over a track in its own colour, the fill
/// glowing softly. A tap lands on the ring under the finger.
struct TodayRings: View {
    let scores: [TodayScore]
    let onSelect: (TodayDetail) -> Void
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let line = TodayRings.line(side)
            let gap = TodayRings.gap(side)
            ZStack {
                ForEach(Array(scores.enumerated()), id: \.element.id) { index, score in
                    ZStack {
                        Circle()
                            .inset(by: line / 2)
                            .stroke(score.color.opacity(0.22), lineWidth: line)
                        if let fraction = score.fraction {
                            Circle()
                                .inset(by: line / 2)
                                .trim(from: 0, to: max(0.001, min(1, fraction)))
                                .stroke(score.color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .shadow(color: score.color.opacity(isLuminanceReduced ? 0 : 0.6), radius: 5)
                        }
                    }
                    .padding(CGFloat(index) * (line + gap))
                }
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
            .gesture(SpatialTapGesture().onEnded { value in
                let dx = value.location.x - side / 2
                let dy = value.location.y - side / 2
                let fromEdge = side / 2 - (dx * dx + dy * dy).squareRoot()
                let index = min(scores.count - 1, max(0, Int(fromEdge / (line + gap))))
                guard scores.indices.contains(index) else { return }
                onSelect(scores[index].detail)
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    /// Ring width and the gap between rings, from the stack's side, so the middle keeps room for the
    /// pulse on every case size.
    static func line(_ side: CGFloat) -> CGFloat { side * 0.085 }
    static func gap(_ side: CGFloat) -> CGFloat { side * 0.02 }
}

/// The wrist's own pulse inside the rings: a heart beating at the measured rate over the number. A
/// dash until the first sample lands; the heart alone, dimmed, when Health access was refused.
struct TodayRingCenter: View {
    let liveHR: WatchLiveHR
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        VStack(spacing: 0) {
            WatchBeatingHeart(bpm: liveHR.denied ? nil : liveHR.bpm,
                              color: liveHR.denied ? ForgeWatchPalette.tertiaryText : ForgeWatchPalette.heart)
                .font(ForgeWatchPalette.Font.caption)
            if !liveHR.denied {
                Text(liveHR.bpm.map { "\($0)" } ?? "–")
                    .font(ForgeWatchPalette.Font.value)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
                    .contentTransition(.numericText())
                    .animation(isLuminanceReduced ? nil : .snappy, value: liveHR.bpm)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Heart rate"))
        .accessibilityValue(liveHR.denied ? Text("HR unavailable")
                                          : Text(liveHR.bpm.map { "\($0) bpm" } ?? "–"))
    }
}

/// A score's number (or a dash and "cal") above its name, under the rings.
struct TodayLegendRow: View {
    let score: TodayScore

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                if let number = score.numberText {
                    Text(number)
                        .font(ForgeWatchPalette.Font.value)
                        .foregroundStyle(score.color)
                } else {
                    Text("–")
                        .font(ForgeWatchPalette.Font.value)
                        .foregroundStyle(ForgeWatchPalette.tertiaryText)
                    if score.calibrating && !score.stale {
                        Text("cal")
                            .font(ForgeWatchPalette.Font.caption)
                            .foregroundStyle(score.color)
                    }
                }
            }
            Text(score.label)
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .watchDimmable()
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.label)
        .accessibilityValue(score.numberText ?? String(localized: "Needs more data"))
    }
}

// MARK: - Banners and empty state

struct TodayUpdateBanner: View {
    var body: some View {
        Label("Update NOOP on your iPhone", systemImage: "arrow.down.app.fill")
            .font(ForgeWatchPalette.Font.label)
            .foregroundStyle(ForgeWatchPalette.caution)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(ForgeWatchPalette.Metrics.tilePadding)
            .background(ForgeWatchPalette.tile,
                        in: RoundedRectangle(cornerRadius: ForgeWatchPalette.Metrics.tileCorner, style: .continuous))
    }
}

struct TodayWaitingLine: View {
    var body: some View {
        Label("Waiting for iPhone", systemImage: "arrow.triangle.2.circlepath")
            .font(ForgeWatchPalette.Font.caption)
            .foregroundStyle(ForgeWatchPalette.tertiaryText)
            .watchDimmable()
    }
}

struct TodayEmptyState: View {
    var body: some View {
        VStack(spacing: ForgeWatchPalette.Metrics.spacing) {
            Image(systemName: "iphone.gen3")
                .font(.title2)
                .foregroundStyle(ForgeWatchPalette.tertiaryText)
            Text("Open NOOP on your iPhone to sync")
                .font(ForgeWatchPalette.Font.label)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
                .multilineTextAlignment(.center)
            Text("Your Charge, Effort and Rest appear here once the phone has sent them.")
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.tertiaryText)
                .multilineTextAlignment(.center)
                .watchDimmable()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.top, 20)
    }
}

// MARK: - Tiles

/// One tile per thing the phone has data for, in the order a day reads them. A tile without data is
/// left out rather than drawn empty.
struct TodayTiles: View {
    let ctx: TodayContext

    var body: some View {
        // Two groups: a view builder block takes at most ten children.
        VStack(spacing: ForgeWatchPalette.Metrics.spacing) {
            Group {
                if let sleep = ctx.sleep { link(.rest) { TodaySleepTile(sleep: sleep) } }
                if let trace = ctx.stressTrace, let now = ctx.stressNow {
                    link(.stress) {
                        WatchTile(title: String(localized: "Stress"), symbol: "waveform.path.ecg",
                                  color: ForgeWatchPalette.stress) {
                            HStack(alignment: .center, spacing: 8) {
                                Text(StressTrace.formatLevel(now))
                                    .font(ForgeWatchPalette.Font.large)
                                    .foregroundStyle(ForgeWatchPalette.primaryText)
                                TodaySparkline(trace: trace, domain: 0...StressTrace.domainMax,
                                               color: ForgeWatchPalette.stress)
                                    .frame(height: 26)
                                    .watchDimmable()
                            }
                        }
                    }
                }
                if let trace = ctx.hrTrace, let range = ctx.hrRange {
                    link(.heartRate) {
                        WatchTile(title: String(localized: "Heart rate today"), symbol: "heart.fill",
                                  color: ForgeWatchPalette.heart) {
                            HStack(alignment: .center, spacing: 8) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("\(range.low)–\(range.high)")
                                        .font(ForgeWatchPalette.Font.value)
                                        .foregroundStyle(ForgeWatchPalette.primaryText)
                                    Text("bpm")
                                        .font(ForgeWatchPalette.Font.caption)
                                        .foregroundStyle(ForgeWatchPalette.tertiaryText)
                                }
                                .fixedSize()
                                TodaySparkline(trace: trace, color: ForgeWatchPalette.heart)
                                    .frame(height: 26)
                                    .watchDimmable()
                            }
                        }
                    }
                }
                if ctx.showsWater { link(.water) { TodayWaterTile(ctx: ctx) } }
                if ctx.showsCaffeine {
                    link(.caffeine) {
                        WatchTile(title: String(localized: "Caffeine"), symbol: "cup.and.saucer.fill",
                                  color: ForgeWatchPalette.caffeine) {
                            TodayValueLine(value: TodayFormat.whole(ctx.caffeineMg), unit: String(localized: "mg"))
                            if let cutoff = ctx.caffeine?.cutoff {
                                TodayCaption(String(localized: "Cutoff \(TodayFormat.time(cutoff))"))
                            }
                        }
                    }
                }
                if let momentum = ctx.momentum {
                    link(.momentum) {
                        WatchTile(title: String(localized: "Momentum"), symbol: "chart.line.uptrend.xyaxis",
                                  color: ForgeWatchPalette.positive) {
                            if let score = momentum.score {
                                TodayValueLine(value: TodayFormat.whole(score), unit: nil)
                            }
                            if !momentum.headline.isEmpty { TodayCaption(momentum.headline) }
                        }
                    }
                }
            }
            Group {
                if ctx.showsGoals { link(.goals) { TodayGoalsTile(ctx: ctx) } }
                if let session = ctx.nextSession {
                    link(.nextSession) {
                        WatchTile(title: String(localized: "Next session"), symbol: session.symbol,
                                  color: ForgeWatchPalette.training) {
                            Text(session.title)
                                .font(ForgeWatchPalette.Font.value)
                                .foregroundStyle(ForgeWatchPalette.primaryText)
                                .lineLimit(2)
                            if let at = session.at { TodayCaption(TodayFormat.time(at)) }
                        }
                    }
                }
                if let energy = ctx.energy, energy.activeKcal != nil || energy.totalKcal != nil {
                    link(.energy) {
                        WatchTile(title: String(localized: "Energy"), symbol: "flame.fill", color: ForgeWatchPalette.effort) {
                            if let active = energy.activeKcal {
                                TodayValueLine(value: TodayFormat.whole(active), unit: String(localized: "kcal active"))
                            } else if let total = energy.totalKcal {
                                TodayValueLine(value: TodayFormat.whole(total), unit: String(localized: "kcal"))
                            }
                        }
                    }
                }
                if let cycle = ctx.cycle {
                    link(.cycle) {
                        WatchTile(title: String(localized: "Cycle"), symbol: "circle.dotted.circle",
                                  color: ForgeWatchPalette.journal) {
                            if let day = cycle.dayOfCycle {
                                TodayValueLine(value: String(localized: "Day \(day)"), unit: nil)
                            }
                            if !cycle.phase.isEmpty { TodayCaption(cycle.phase) }
                        }
                    }
                }
                if let strap = ctx.strap {
                    link(.strap) {
                        WatchTile(title: String(localized: "Strap"), symbol: "sensor.tag.radiowaves.forward.fill",
                                  color: ForgeWatchPalette.secondaryText) {
                            if let battery = strap.batteryPercent {
                                TodayValueLine(value: "\(Int(battery.rounded()))", unit: "%")
                            }
                            if let alarm = strap.nextAlarm {
                                TodayCaption(String(localized: "Alarm \(TodayFormat.time(alarm))"))
                            }
                        }
                    }
                }
                if !ctx.vitals.isEmpty {
                    link(.vitals) {
                        WatchTile(title: String(localized: "Vitals"), symbol: "lungs.fill", color: ForgeWatchPalette.breathe) {
                            let outside = ctx.vitals.filter { $0.inRange == false }.count
                            TodayValueLine(value: outside == 0 ? String(localized: "In range")
                                                               : String(localized: "\(outside) outside"),
                                           unit: nil)
                        }
                    }
                }
                if let weight = ctx.weight, let latest = weight.latest {
                    link(.weight) {
                        WatchTile(title: String(localized: "Weight"), symbol: "scalemass.fill",
                                  color: ForgeWatchPalette.weight) {
                            TodayValueLine(value: latest.value.formatted(.number.precision(.fractionLength(1))),
                                           unit: weight.unit)
                            if let change = weight.change {
                                TodayCaption(String(localized: "\(TodayFormat.signed(change)) \(weight.unit) over 30 days"))
                            }
                        }
                    }
                }
                if !ctx.trend.isEmpty {
                    link(.trend) {
                        WatchTile(title: String(localized: "7-day trend"), symbol: "chart.bar.fill",
                                  color: ForgeWatchPalette.charge) {
                            TodayWeekBars(bars: ctx.trend.suffix(7).enumerated().map { i, d in
                                TodayWeekBars.Bar(id: i, letter: TodayFormat.weekday(d.day), value: d.charge)
                            }, color: ForgeWatchPalette.charge, height: 24)
                            .watchDimmable()
                        }
                    }
                }
            }
        }
    }

    private func link<Content: View>(_ detail: TodayDetail, @ViewBuilder _ content: () -> Content) -> some View {
        let label = content()
        return NavigationLink(value: detail) { label }
            .buttonStyle(.plain)
    }
}

struct TodaySleepTile: View {
    let sleep: FitnessWidgetSnapshot.Sleep

    var body: some View {
        WatchTile(title: String(localized: "Last night"), symbol: "bed.double.fill", color: ForgeWatchPalette.rest) {
            TodayValueLine(value: TodayFormat.duration(minutes: sleep.totalMin), unit: nil)
            if let need = sleep.needMin {
                TodayCaption(String(localized: "Need \(TodayFormat.duration(minutes: need))"))
            }
            TodayStageBar(sleep: sleep).watchDimmable()
        }
    }
}

struct TodayWaterTile: View {
    let ctx: TodayContext

    var body: some View {
        WatchTile(title: String(localized: "Water"), symbol: "drop.fill", color: ForgeWatchPalette.hydration) {
            TodayValueLine(value: TodayFormat.whole(ctx.hydrationMl), unit: String(localized: "ml"))
            if let goal = ctx.hydrationGoalMl, goal > 0 {
                ProgressView(value: min(1, ctx.hydrationMl / goal))
                    .tint(ForgeWatchPalette.hydration)
                    .watchDimmable()
                TodayCaption(String(localized: "of \(TodayFormat.whole(goal)) ml"))
            }
        }
    }
}

struct TodayGoalsTile: View {
    let ctx: TodayContext

    var body: some View {
        WatchTile(title: String(localized: "Goals"), symbol: "target", color: ForgeWatchPalette.positive) {
            if let goal = ctx.goals?.goal(for: nil) {
                Text(goal.name)
                    .font(ForgeWatchPalette.Font.value)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
                    .lineLimit(1)
                ProgressView(value: min(1, max(0, goal.fraction)))
                    .tint(ForgeWatchPalette.positive)
                    .watchDimmable()
                TodayCaption(goal.headline)
            } else if let summary = ctx.goals?.summary, !summary.isEmpty {
                TodayCaption(summary)
            }
        }
    }
}

// MARK: - Small text pieces

/// A tile's big value with an optional unit.
struct TodayValueLine: View {
    let value: String
    let unit: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(ForgeWatchPalette.Font.large)
                .foregroundStyle(ForgeWatchPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let unit {
                Text(unit)
                    .font(ForgeWatchPalette.Font.unit)
                    .foregroundStyle(ForgeWatchPalette.secondaryText)
            }
        }
    }
}

struct TodayCaption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(ForgeWatchPalette.Font.caption)
            .foregroundStyle(ForgeWatchPalette.secondaryText)
            .lineLimit(2)
            .watchDimmable()
    }
}
