import SwiftUI
import StrandDesign
import StrandWatchLink

// MARK: - WatchTodayView — page 1 of the deck
//
// The day at a glance, Apple fitness style on the true black canvas: the three NOOP scores as concentric
// rings (Charge outside, Effort, Rest inside) with their numbers and names beside them, the wrist's own
// live heart rate, and how old the phone's numbers are. Below, one tile per thing the phone has data for;
// each opens its detail page. A tap on a ring opens that score.
//
// Honesty carries through from the phone: a calibrating, missing or aged-out score draws an empty track
// and a dash, never a number. Every value comes from `TodayContext`, read once per drawing, so a tile and
// the page it opens agree.
struct WatchTodayView: View {
    @Environment(WatchLink.self) private var link
    @Environment(WatchLiveHR.self) private var liveHR
    @State private var ringDetail: TodayDetail?

    var body: some View {
        let ctx = TodayContext(link: link)
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeWatchPalette.Metrics.spacing) {
                if link.needsAppUpdate { TodayUpdateBanner() }
                if ctx.hasNothing {
                    TodayEmptyState()
                } else {
                    TodayHero(ctx: ctx, liveHR: liveHR) { ringDetail = $0 }
                    if link.isWaitingForPhone { TodayWaitingLine() }
                    TodayTiles(ctx: ctx)
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollBounceBehavior(.basedOnSize)
        .watchCanvas()
        .navigationTitle(Text("Today"))
        .navigationDestination(for: TodayDetail.self) { TodayDetailView(detail: $0) }
        .navigationDestination(isPresented: Binding(get: { ringDetail != nil },
                                                    set: { if !$0 { ringDetail = nil } })) {
            if let ringDetail { TodayDetailView(detail: ringDetail) }
        }
        .onAppear { liveHR.start() }
        .onDisappear { liveHR.stop() }
    }
}

// MARK: - Hero: rings, legend, live heart rate, age

struct TodayHero: View {
    let ctx: TodayContext
    let liveHR: WatchLiveHR
    let onSelect: (TodayDetail) -> Void

    var body: some View {
        let scores = ctx.scores
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                TodayRings(scores: scores, onSelect: onSelect)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 84, maxHeight: 84)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(scores) { score in
                        NavigationLink(value: score.detail) { TodayLegendRow(score: score) }
                            .buttonStyle(.plain)
                    }
                }
                .fixedSize()
            }
            // Heart rate and the scores' age on two lines: side by side, a long localized heart-rate
            // state ("HF nicht verfügbar") cut the age off.
            VStack(alignment: .leading, spacing: 2) {
                TodayLiveHeartRate(liveHR: liveHR)
                if let snap = ctx.snapshot {
                    Text(snap.isStale(now: ctx.now) ? String(localized: "stale · \(snap.freshnessText(now: ctx.now))")
                                                     : String(localized: "as of \(snap.freshnessText(now: ctx.now))"))
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.tertiaryText)
                        .lineLimit(1)
                        .watchDimmable()
                }
            }
        }
    }
}

/// The three scores as one Activity-style stack. A tap lands on the ring under the finger.
struct TodayRings: View {
    let scores: [TodayScore]
    let onSelect: (TodayDetail) -> Void

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let line = side * 0.11
            let gap = side * 0.025
            ZStack {
                ForEach(Array(scores.enumerated()), id: \.element.id) { index, score in
                    WatchRing(fraction: score.fraction, color: score.color, lineWidth: line)
                        .padding(CGFloat(index) * (line + gap) + line / 2)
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
}

/// A score's number (or a dash and "cal") and its name beside the rings.
struct TodayLegendRow: View {
    let score: TodayScore

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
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
            Text(score.label)
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
                .lineLimit(1)
                .watchDimmable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.label)
        .accessibilityValue(score.numberText ?? String(localized: "Needs more data"))
    }
}

/// The wrist's own heart rate. "HR unavailable" when Health access was refused, a dash until the first
/// sample lands.
struct TodayLiveHeartRate: View {
    let liveHR: WatchLiveHR
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Image(systemName: "heart.fill")
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.heart)
            if liveHR.denied {
                Text("HR unavailable")
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
            } else {
                Text(liveHR.bpm.map { "\($0)" } ?? "–")
                    .font(ForgeWatchPalette.Font.value)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
                    .contentTransition(.numericText())
                    .animation(isLuminanceReduced ? nil : .snappy, value: liveHR.bpm)
                Text("bpm")
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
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
