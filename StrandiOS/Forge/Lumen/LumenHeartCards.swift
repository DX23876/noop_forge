#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore
import StrandAnalytics

// MARK: - The big heart card

/// "HEART RATE": the pulse large and beating while the strap is live, its zone as a chip, and the last half hour as
/// a line coloured by zone. The figure is the one the Live page shows (`LiveHeartRateHub`), and with the strap off the
/// last stored one with its age; the half hour is the stored half-minute averages with the live beats laid on top.
struct LumenBigHeartCard: View {
    @WatchedRepository() private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @UnobservedAppModel private var model: AppModel

    var body: some View {
        LiveHeartRateObserver(hub: model.liveHeartRate) { hub in
            // A clock of its own: without a reading the hub's stands still, and the half hour has to move on.
            TimelineView(.periodic(from: .now, by: 30)) { clock in
                LumenBigHeartFace(current: hub.reading, now: max(hub.resolvedAt, clock.date), zones: profile.hrZoneSet)
            }
        }
    }
}

private struct LumenBigHeartFace: View {
    let current: LiveHeartRateReading?
    let now: Date
    let zones: HRZoneSet
    @WatchedRepository(.refresh) private var repo: Repository
    @State private var stored: [(ts: Int, bpm: Double)] = []
    @State private var liveTail: [(ts: Int, bpm: Double)] = []

    /// The line's time, whatever part of it was measured.
    private static let halfHour = 1_800

    private var live: LiveHeartRateReading? { current.flatMap { $0.source.isLive && $0.bpm > 0 ? $0 : nil } }

    /// The hub's reading, else the last stored one while it is no older than an old reading may be.
    private var reading: LiveHeartRateReading? {
        if let current { return current }
        guard let last = beats.last else { return nil }
        let at = Date(timeIntervalSince1970: TimeInterval(last.ts))
        guard now.timeIntervalSince(at) <= LiveHeartRateResolver.healthRecentWithin else { return nil }
        return LiveHeartRateReading(bpm: Int(last.bpm.rounded()), source: .strap, measuredAt: at)
    }

    private var zone: Int? { reading.map { zones.zoneNumber(forBPM: Double($0.bpm)) } }

    private var tone: Color {
        guard let zone else { return ForgeColor.accent }
        return LumenPalette.zones[max(0, min(LumenPalette.zones.count - 1, zone))]
    }

    /// Stored averages, then the live beats after the last of them.
    private var beats: [(ts: Int, bpm: Double)] {
        let last = stored.last?.ts ?? 0
        return stored + liveTail.filter { $0.ts > last }
    }

    var body: some View {
        LumenOpening(open: .piece(.bigHeart)) {
            VStack(alignment: .leading, spacing: 14) {
                header
                if let reading {
                    figure(reading)
                    let end = Int(now.timeIntervalSince1970)
                    let points = beats.filter { $0.ts >= end - Self.halfHour && $0.ts <= end }
                    if points.count >= 2 { line(points, end: end) } else { Spacer().frame(height: 4) }
                } else {
                    Text("Put the strap on to see your pulse live.")
                        .font(LumenType.sans(LumenMetrics.footnote)).foregroundStyle(LumenPalette.copy)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: LumenMetrics.panelRadius, style: .continuous)
                .fill(LinearGradient(colors: [tone.opacity(live != nil ? 0.18 : 0.08), ForgeColor.card],
                                     startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: LumenMetrics.panelRadius, style: .continuous)
                .strokeBorder(tone.opacity(0.25), lineWidth: 0.5))
            .accessibilityElement(children: .combine)
        }
        .task(id: repo.refreshSeq) {
            let now = Int(Date().timeIntervalSince1970)
            let rows = await repo.hrBuckets(from: now - Int(LiveHeartRateResolver.healthRecentWithin), to: now, bucketSeconds: 30)
            guard !Task.isCancelled else { return }
            stored = rows.map { (ts: $0.ts, bpm: $0.bpm) }
        }
        .onChange(of: live?.measuredAt) { _, _ in
            guard let live else { return }
            liveTail.append((ts: Int(live.measuredAt.timeIntervalSince1970), bpm: Double(live.bpm)))
            let cut = Int(Date().timeIntervalSince1970) - Self.halfHour
            liveTail.removeAll { $0.ts < cut }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if live != nil { Circle().fill(LumenPalette.red).frame(width: 6, height: 6) }
            Text(verbatim: String(localized: "Heart rate"))
                .font(LumenType.sans(LumenMetrics.caption, weight: .semibold))
                .foregroundStyle(LumenPalette.copy)
            Spacer(minLength: 6)
            Text(verbatim: chip)
                .font(LumenType.sans(LumenMetrics.eyebrow, weight: .semibold))
                .foregroundStyle(live != nil ? tone : LumenPalette.copy)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill((live != nil ? tone : LumenPalette.white).opacity(0.16)))
        }
    }

    private var chip: String {
        guard live != nil, let zone else { return String(localized: "Strap off") }
        return zone == 0 ? String(localized: "Below Zone 1") : String(localized: "Zone \(zone)")
    }

    private func figure(_ reading: LiveHeartRateReading) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            LumenBeat(bpm: live?.bpm) {
                Image(systemName: "heart.fill").font(.system(size: 26, weight: .semibold)).foregroundStyle(tone)
            }
            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 6 }
            Text(verbatim: "\(reading.bpm)")
                .font(LumenType.outfit(88, weight: .light)).monospacedDigit()
                .foregroundStyle(live != nil ? ForgeColor.text : LumenPalette.copy)
                .contentTransition(.numericText()).animation(.smooth(duration: 0.4), value: reading.bpm)
                .lineLimit(1).minimumScaleFactor(0.6)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "bpm").font(LumenType.sans(LumenMetrics.subhead, weight: .semibold)).foregroundStyle(LumenPalette.copy)
                if live == nil {
                    Text(verbatim: LiveHeartRateCopy.age(reading, at: now))
                        .font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.faint)
                }
            }
        }
    }

    /// The half hour up to `end`: where nothing was measured, before, between or since, it stays empty.
    private func line(_ points: [(ts: Int, bpm: Double)], end: Int) -> some View {
        let values = points.map(\.bpm)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let first = Double(end - Self.halfHour)
        let trend = points.map { TrendPoint(date: Date(timeIntervalSince1970: TimeInterval($0.ts)), value: $0.bpm) }
        let gaps = ChartGaps.marks(trend, kind: .pulse, spacing: 30)
        let stretches = trend.map { TrendChart.stretch($0.date, over: gaps) }
        let bridges = TrendChart.bridges(trend, over: gaps)
        let colours = LinearGradient(colors: zoneStops(lo: lo, hi: hi), startPoint: .bottom, endPoint: .top)
        return VStack(spacing: 6) {
            GeometryReader { proxy in
                let w = proxy.size.width, h = proxy.size.height
                let span = max(1, hi - lo)
                let place = { (p: TrendPoint) in
                    CGPoint(x: (p.date.timeIntervalSince1970 - first) / Double(Self.halfHour) * w,
                            y: h - 4 - (p.value - lo) / span * (h - 8))
                }
                let xy: [CGPoint] = trend.map(place)
                ZStack(alignment: .topLeading) {
                    Path { path in
                        for i in xy.indices {
                            if i == 0 || stretches[i] != stretches[i - 1] { path.move(to: xy[i]) } else { path.addLine(to: xy[i]) }
                        }
                    }
                    .stroke(colours, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    Path { path in
                        for bridge in bridges { path.addLines(bridge.ends.map(place)) }
                    }
                    .stroke(colours, style: ChartLook.estimated()).opacity(0.7)
                    if let end = xy.last {
                        Circle().fill(tone).frame(width: 7, height: 7).position(end)
                    }
                }
            }
            .frame(height: 64)
            HStack {
                Text("30 min ago")
                Spacer()
                Text("Low \(Int(lo.rounded())) · High \(Int(hi.rounded()))")
                Spacer()
                Text("Now")
            }
            .font(LumenType.sans(LumenMetrics.eyebrow)).foregroundStyle(LumenPalette.faint)
        }
        .accessibilityElement(children: .combine)
    }

    /// The zone colours from the lowest to the highest beat drawn.
    private func zoneStops(lo: Double, hi: Double) -> [Color] {
        let a = zones.zoneNumber(forBPM: lo), b = max(a, zones.zoneNumber(forBPM: hi))
        let colours = (a...b).map { LumenPalette.zones[max(0, min(LumenPalette.zones.count - 1, $0))] }
        return colours.count == 1 ? [colours[0], colours[0]] : colours
    }
}

// MARK: - The stress card

/// "Stress": the stress now with its step, how long it ran high today, and the day as hourly bars. All of it from
/// today's stress curve, the one the Stress page draws (`StressDayCurve`), and the "now" the day card prints.
struct LumenStressCard: View {
    @WatchedRepository(.derived) private var repo: Repository
    @State private var read: (now: Double?, high: Int, timeline: [DaytimeStress.HourPoint])?

    private var tone: Color { read?.now.map(LumenStress.color) ?? ForgeColor.accent }

    var body: some View {
        LumenOpening(open: .piece(.stressCard)) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "gauge.with.dots.needle.50percent").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tone)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tone.opacity(0.16)))
                    Text("Stress").font(LumenType.sans(LumenMetrics.subhead, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 0)
                    LumenChevron()
                }
                if let read, read.timeline.contains(where: { $0.level != nil }) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let now = read.now {
                            Text(verbatim: String(format: "%.1f", locale: AppLanguage.activeLocale, now))
                                .font(LumenType.outfit(LumenMetrics.title2, weight: .light)).monospacedDigit()
                                .foregroundStyle(ForgeColor.text)
                            Text(verbatim: LumenStress.name(now)).font(LumenType.sans(LumenMetrics.footnote, weight: .semibold))
                                .foregroundStyle(tone)
                        } else {
                            Text(verbatim: "—").font(LumenType.outfit(LumenMetrics.title2, weight: .light)).foregroundStyle(LumenPalette.faint)
                        }
                        Spacer(minLength: 6)
                        HStack(spacing: 5) {
                            if read.high > 0 { Circle().fill(LumenPalette.stressHigh).frame(width: 6, height: 6) }
                            Text(verbatim: read.high > 0 ? String(localized: "\(LumenText.duration(Double(read.high))) high so far")
                                                         : String(localized: "Nothing high yet"))
                                .font(LumenType.sans(LumenMetrics.caption)).foregroundStyle(LumenPalette.copy)
                        }
                    }
                    bars(read.timeline)
                } else if read != nil {
                    Text("Stress reads once the strap has about an hour of heart rate while you're still.")
                        .font(LumenType.sans(LumenMetrics.footnote)).foregroundStyle(LumenPalette.copy)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForgeLinesLoading(lines: 2)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: LumenMetrics.panelRadius, style: .continuous)
                .fill(LinearGradient(colors: [tone.opacity(0.16), ForgeColor.card], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: LumenMetrics.panelRadius, style: .continuous)
                .strokeBorder(tone.opacity(0.25), lineWidth: 0.5))
            .accessibilityElement(children: .combine)
        }
        .task(id: repo.derivedReload) {
            let s = await LumenStress.summary(repo: repo, now: Date())
            guard !Task.isCancelled else { return }
            read = (s.stressNow, s.highMinutes, s.timeline)
        }
    }

    private func bars(_ timeline: [DaytimeStress.HourPoint]) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(timeline.enumerated()), id: \.offset) { _, point in
                RoundedRectangle(cornerRadius: LumenMetrics.swatchRadius, style: .continuous)
                    .fill(color(point))
                    .frame(height: point.level.map { 6 + min(3, $0) / 3 * 34 } ?? 4)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 40, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func color(_ point: DaytimeStress.HourPoint) -> Color {
        guard let level = point.level else {
            return LumenPalette.white.opacity(point.maskedForActivity ? 0.14 : 0.07)
        }
        return LumenStress.color(level)
    }
}

// MARK: - The breathing orb

/// A breathing orb inside a dial: it swells for four seconds, holds, falls for four and holds, in the rhythm of the
/// box breath the Breathe page leads. A tap opens Breathe.
struct LumenOrbCard: View {
    @UnobservedAppModel private var model: AppModel

    private static let cycle: Double = 16

    var body: some View {
        LumenOpening(open: .piece(.orb)) {
            // The pulse is read around the frames, not inside them: thirty times a second is for the picture alone.
            LiveHeartRateObserver(hub: model.liveHeartRate) { hub in
                let bpm = hub.live?.bpm
                ForgeLoopClock { seconds in
                    if let t = seconds {
                        frame(phase: Self.fill(t), rotation: (t.truncatingRemainder(dividingBy: 24) / 24) * 360,
                              label: Self.label(t), bpm: bpm)
                    } else {
                        // Motion is not wanted: one resting frame.
                        frame(phase: 0.5, rotation: 0, label: String(localized: "breath.hold", defaultValue: "Hold",
                                                                       comment: "Breathing orb: hold the breath"), bpm: bpm)
                    }
                }
            }
            .background(dial)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Breathe"))
            .accessibilityHint(Text("Opens a breathing session"))
        }
    }

    private func frame(phase: Double, rotation: Double, label: String, bpm: Int?) -> some View {
        ZStack {
            Circle().stroke(LumenPalette.blueLight.opacity(0.5), lineWidth: 1)
                .frame(width: 224, height: 224)
                .scaleEffect(0.8 + 0.52 * phase)
                .opacity(0.55 - 0.43 * phase)
            ball(rotation: rotation)
                .scaleEffect(0.82 + 0.34 * phase)
            orbText(bpm: bpm, label: label)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 318)
    }

    /// The live pulse while the strap is on, and the breath's word under it.
    private func orbText(bpm: Int?, label: String) -> some View {
        VStack(spacing: 6) {
            if let bpm, bpm > 0 {
                Text(verbatim: "\(bpm)")
                    .font(LumenType.outfit(52, weight: .thin)).tracking(-1.56)
                    .foregroundStyle(LumenPalette.orbLabel).monospacedDigit()
                    .frame(minHeight: 52)
            }
            Text(verbatim: label)
                .font(LumenType.sans(LumenMetrics.caption, weight: .semibold))
                .foregroundStyle(LumenPalette.orbLabel.opacity(0.86))
        }
    }

    /// 0 at the empty lung, 1 at the full one: in, hold, out, hold, four seconds each.
    static func fill(_ t: Double) -> Double {
        let s = t.truncatingRemainder(dividingBy: cycle)
        let ease: (Double) -> Double = { x in 0.5 - cos(.pi * x) / 2 }
        switch s {
        case ..<4: return ease(s / 4)
        case ..<8: return 1
        case ..<12: return 1 - ease((s - 8) / 4)
        default: return 0
        }
    }

    static func label(_ t: Double) -> String {
        let s = t.truncatingRemainder(dividingBy: cycle)
        switch s {
        case ..<4: return String(localized: "breath.in", defaultValue: "In", comment: "Breathing orb: breathe in")
        case 8..<12: return String(localized: "breath.out", defaultValue: "Out", comment: "Breathing orb: breathe out")
        default: return String(localized: "breath.hold", defaultValue: "Hold", comment: "Breathing orb: hold the breath")
        }
    }

    private var dial: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let count = 41
            for i in 0..<count {
                let angle = (145 + 250 * Double(i) / Double(count - 1)) * .pi / 180
                let length: CGFloat = i % 5 == 0 ? 15 : 9
                let outer = CGPoint(x: centre.x + cos(angle) * 142, y: centre.y + sin(angle) * 142)
                let inner = CGPoint(x: centre.x + cos(angle) * (142 - length), y: centre.y + sin(angle) * (142 - length))
                var tick = Path()
                tick.move(to: inner)
                tick.addLine(to: outer)
                context.stroke(tick, with: .color(LumenPalette.faint.opacity(0.38)),
                               style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
        }
        .frame(width: 300, height: 300)
        .accessibilityHidden(true)
    }

    private func ball(rotation: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: LumenPalette.orbBall, center: UnitPoint(x: 0.38, y: 0.32), startRadius: 0, endRadius: 162))
            .overlay(Circle().fill(LumenPalette.orbDeep.opacity(0.5)).blendMode(.multiply).mask(
                RadialGradient(colors: [.clear, LumenPalette.black], center: UnitPoint(x: 0.38, y: 0.32), startRadius: 40, endRadius: 120)))
            .overlay(Circle().fill(AngularGradient(colors: [LumenPalette.white.opacity(0.32), .clear, .clear,
                                                            LumenPalette.white.opacity(0.18), .clear,
                                                            // The first colour again closes the sweep without a seam.
                                                            LumenPalette.white.opacity(0.32)],
                                                   center: .center))
                // The sheen is turned, not painted anew: the layer stays the same picture from frame to frame.
                .rotationEffect(.degrees(rotation))
                .blendMode(.plusLighter))
            .frame(width: 176, height: 176)
    }
}
#endif
