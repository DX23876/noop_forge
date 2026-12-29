import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// WHOOP's sleeping heart-rate chart: a thin HR trace across the night with dashed onset/wake
/// rules and quiet bpm gridlines. With a stage selected, the trace re-colours inside that
/// stage's intervals and those time columns get a faint stage-tinted wash — WHOOP's "what did
/// my heart do during REM" read. Canvas-drawn (~550 one-minute buckets). A short gap is bridged in dashes and read as
/// estimated, a longer one stays empty (`ChartGapRule`).
///
/// One view for both places the night is drawn: the Sleep tab (`SleepView`) and the Today-hosted stage
/// card (`StageDetailView`). Each previously carried an identical private copy, so a change to one
/// silently missed the other. Hold and move (the pointer on the Mac) reads a minute at the fixed place above the curve;
/// the buttons under it lay one more curve over the pulse.
struct SleepHRChart: View {
    /// The night's one-minute sleeping-HR buckets (unfiltered; trimmed to the visible window here).
    let nightHR: [HRBucket]
    let intervals: [SleepInterval]
    /// Visible window as seconds after the night's onset.
    let origin: TimeInterval
    let span: TimeInterval
    let night: Night
    let selectedStage: SleepStage?
    /// Clock-time formatter for the reading; callers pass their axis formatter so both agree.
    let timeFormatter: DateFormatter

    @WatchedRepository() private var repo: Repository
    @StateObject private var reader = ChartReader()
    @StateObject private var companions = ChartCompanions(page: "sleep")
    @State private var facts = ChartGapFacts.none
    private static let height: CGFloat = 124

    private var from: Date { night.onsetDate.addingTimeInterval(origin) }
    private var to: Date { from.addingTimeInterval(span) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .task(id: [Int(from.timeIntervalSince1970), Int(to.timeIntervalSince1970), nightHR.count]) {
                guard nightHR.count >= 2 else { return }
                facts = await repo.chartGapFacts(from: from, to: to)
                await companions.load([.hrv, .breathing, .movement], repo: repo, from: from, to: to)
            }
    }

    @ViewBuilder private var content: some View {
        let nightStartTs = night.onsetDate.timeIntervalSince1970
        let buckets = nightHR.filter {
            let rel = TimeInterval($0.ts) - nightStartTs
            return rel >= origin - 60 && rel <= origin + span + 60
        }
        if buckets.count >= 2 {
            let bpms = buckets.map(\.bpm)
            let lo = (bpms.min() ?? 40) - 5
            let hi = (bpms.max() ?? 90) + 5
            let gaps = ChartGaps.marks(times: buckets.map(\.ts), kind: .pulse, facts: facts)
            let spots = ChartReadingMath.spots(buckets.map { (Double($0.ts), $0.bpm) }, gaps: gaps)
            let reading: (Int) -> ChartReading? = { self.reading(spots, at: $0) }
            ChartReadout(reader, rest: spots.lastIndex { $0.point != nil }, reading: reading)
            Canvas { ctx, size in
                func point(_ b: HRBucket) -> CGPoint {
                    let rel = TimeInterval(b.ts) - nightStartTs
                    let x = CGFloat((rel - origin) / span) * size.width
                    let y = size.height * (1 - CGFloat((b.bpm - lo) / max(1, hi - lo)))
                    return CGPoint(x: x, y: y)
                }
                // Selected-stage column washes UNDER everything else.
                if let sel = selectedStage {
                    let wash = StrandPalette.sleepStageColor(sel).opacity(0.13)
                    for iv in intervals where iv.stage == sel {
                        let x0 = CGFloat((iv.start - origin) / span) * size.width
                        let w = max(1, CGFloat((iv.end - iv.start) / span) * size.width)
                        ctx.fill(Path(CGRect(x: x0, y: 0, width: w, height: size.height)), with: .color(wash))
                    }
                }
                // Quiet bpm gridlines + labels at ~3 nice values.
                let step = max(10.0, (((hi - lo) / 3) / 10).rounded() * 10)
                var grid = (lo / step).rounded(.up) * step
                while grid < hi {
                    let y = size.height * (1 - CGFloat((grid - lo) / max(1, hi - lo)))
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y)); line.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(line, with: .color(StrandPalette.hairline.opacity(0.5)), lineWidth: 1)
                    ctx.draw(Text(verbatim: "\(Int(grid))").font(.system(size: 9)).foregroundColor(StrandPalette.textTertiary),
                             at: CGPoint(x: 10, y: y - 7))
                    grid += step
                }
                // Base trace across the whole night; the line BREAKS at every gap.
                // Split by signal confidence: clean/measured HR draws solid, weak-optical stretches
                // (PPG conf < 0.3) draw lighter + dashed, so a weak estimate is never presented as a
                // clean measured beat. NOTE: with the default acceptance floor (0.3) no stored PPG
                // sample carries conf < 0.3, so this weak branch is inert unless a future opt-in
                // weak-signal mode (which needs a faithfulness eval first) lowers the floor.
                let baseColor = selectedStage == nil
                    ? StrandPalette.restColor.opacity(0.9)
                    : StrandPalette.textTertiary.opacity(0.45)
                var strong = Path()
                var weakPath = Path()
                var prev: (ts: Int, pt: CGPoint, strong: Bool)? = nil
                for b in buckets {
                    let p = point(b)
                    let isStrong = b.conf >= 0.3
                    if let pr = prev, !broken(pr.ts, b.ts, gaps) {
                        // Bridge class transitions from the previous point so the trace stays
                        // continuous — the weak segment owns the bridging stroke.
                        if isStrong {
                            if pr.strong { strong.addLine(to: p) }
                            else { strong.move(to: pr.pt); strong.addLine(to: p) }
                        } else {
                            if !pr.strong { weakPath.addLine(to: p) }
                            else { weakPath.move(to: pr.pt); weakPath.addLine(to: p) }
                        }
                    } else {
                        if isStrong { strong.move(to: p) } else { weakPath.move(to: p) }
                    }
                    prev = (b.ts, p, isStrong)
                }
                ctx.stroke(strong, with: .color(baseColor), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
                ctx.stroke(weakPath, with: .color(baseColor.opacity(0.55)),
                           style: StrokeStyle(lineWidth: 1, lineJoin: .round, dash: [2, 3]))
                // A short gap, in dashes from reading to reading.
                for gap in gaps where gap.isEstimated {
                    guard let a = buckets.last(where: { Double($0.ts) <= gap.from }),
                          let b = buckets.first(where: { Double($0.ts) >= gap.to }) else { continue }
                    var bridge = Path()
                    bridge.move(to: point(a)); bridge.addLine(to: point(b))
                    ctx.stroke(bridge, with: .color(baseColor), style: ChartLook.estimated(width: 1.2))
                }
                // Selected-stage trace overlay: the HR line re-drawn in the stage colour, only
                // inside that stage's intervals.
                if let sel = selectedStage {
                    let ranges = intervals.filter { $0.stage == sel }.map { ($0.start, $0.end) }
                    var overlay = Path()
                    var lastIn: Int? = nil
                    for b in buckets {
                        let rel = TimeInterval(b.ts) - nightStartTs
                        let inside = ranges.contains { rel >= $0.0 && rel <= $0.1 }
                        if inside {
                            let p = point(b)
                            if let last = lastIn, !broken(last, b.ts, gaps) { overlay.addLine(to: p) } else { overlay.move(to: p) }
                            lastIn = b.ts
                        } else {
                            lastIn = nil
                        }
                    }
                    ctx.stroke(overlay, with: .color(StrandPalette.sleepStageColor(sel)),
                               style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                }
                // Dashed onset/wake rules (WHOOP's sleep-window markers).
                for x in [CGFloat(0.75), size.width - 0.75] {
                    var rule = Path()
                    rule.move(to: CGPoint(x: x, y: 0)); rule.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(rule, with: .color(StrandPalette.textTertiary.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                companions.shown?.draw(in: &ctx, plot: CGRect(origin: .zero, size: size), from: from, to: to)
            }
            .overlay { if let companion = companions.shown { ChartCompanionScale(companion) } }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                GeometryReader { geo in
                    ChartReadMark(reader, height: geo.size.height) { i in
                        guard spots.indices.contains(i) else { return nil }
                        let x = CGFloat((spots[i].at - nightStartTs - origin) / span) * geo.size.width
                        return (x, spots[i].value.map { geo.size.height * (1 - CGFloat(($0 - lo) / max(1, hi - lo))) }, StrandPalette.restColor)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .chartReadable(reader, count: spots.count) { point in
                        ChartReadingMath.spot(at: nightStartTs + origin + span * Double(point.x / max(1, geo.size.width)), in: spots)
                    }
                }
            }
            .frame(height: Self.height)
            .spokenChart(String(localized: "Sleeping heart rate through the night"), .dated(nightHR.filter { $0.bpm > 0 }.map {
                (date: Date(timeIntervalSince1970: TimeInterval($0.ts)), value: $0.bpm)
            }, as: .time), as: .number(unit: "bpm"), steps: ChartStepSource(reader: reader, count: spots.count, reading: reading))
            HStack(spacing: 8) {
                ChartCompanionButtons(companions: companions)
                Spacer(minLength: 0)
                NightPulseLargeButton(beats: buckets, night: from...to, gaps: gaps, companion: companions.shown)
            }
        } else {
            Text("No heart-rate detail for this night")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
                .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .center)
        }
    }

    /// Whether a gap lies between two neighbouring readings.
    private func broken(_ a: Int, _ b: Int, _ gaps: [ChartGapMark]) -> Bool {
        gaps.contains { Double(a) <= $0.from && Double(b) >= $0.to }
    }

    private func reading(_ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index) else { return nil }
        let spot = spots[index], date = Date(timeIntervalSince1970: spot.at)
        let note = [spot.note, companions.shown?.said(at: date)].compactMap { $0 }.joined(separator: " · ")
        return ChartReading(value: spot.value.map { String(localized: "\(Int($0.rounded())) bpm") } ?? "",
                            when: timeFormatter.string(from: date), note: note.isEmpty ? nil : note)
    }
}

/// Opens the pulse of a night over the whole screen, with the same reading, the same gaps and the same second curve.
struct NightPulseLargeButton: View {
    @FollowsSettings private var followed
    let beats: [HRBucket]
    let night: ClosedRange<Date>
    let gaps: [ChartGapMark]
    let companion: ChartCompanion?

    var body: some View {
        if beats.count >= 2 {
            LargeChartButton(title: String(localized: "Heart rate through the night"), full: night, closest: 1_800) { height, looked in
                let values = beats.map(\.bpm)
                OverviewHRChart(points: beats.map { TrendPoint(date: Date(timeIntervalSince1970: TimeInterval($0.ts)), value: $0.bpm) },
                                valueRange: max(0, (values.min() ?? 40) - 5)...((values.max() ?? 90) + 5), xRange: looked ?? night,
                                height: height, valueFormat: { String(localized: "\(Int($0.rounded())) bpm") },
                                dateFormat: { ChartMoment.time($0.timeIntervalSince1970) }, gaps: gaps, companion: companion)
            }
        }
    }
}
