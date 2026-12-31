import Charts
import StrandAnalytics
import StrandCore
import StrandDesign
import SwiftUI

/// The top of Training Load: one sentence on how it adds up and whether the wearer copes with it, then a card per lane
/// with the word, the amount and its line over eight weeks. Every word and figure comes from `TrainingLoadScale`
/// through `TrainingLoadScaleText`; Android draws the same reading (`ForgeLoadScale.kt`).
struct TrainingLoadScaleSection<Link: View>: View {
    let scale: TrainingLoadScale
    let nights: RecoveryState
    /// The last answer was not kept.
    let answerFailed: Bool
    let onFeeling: (WeekFeeling?) -> Void
    /// Wraps a lane's card in the way to its own page.
    @ViewBuilder let link: (TrainingLaneKind, TrainingLoadScaleCard) -> Link

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            statement
            if scale.asksFeeling { question }
            if let strength = scale.strength { link(.strength, TrainingLoadScaleCard(lane: strength, scale: scale)) }
            if let cardio = scale.cardio { link(.cardio, TrainingLoadScaleCard(lane: cardio, scale: scale)) }
        }
    }

    /// The verdict on a photo that fits the week. The text decides the height, so large type makes the picture taller.
    private var statement: some View {
        let ink = Color.white  // theme-ok: on a photo
        return VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Spacer(minLength: 84)
            Text(TrainingLoadScaleText.headline(scale))
                .font(StrandFont.title2)
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(TrainingLoadScaleText.reasons(scale, nights: nights), id: \.self) { reason in
                HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space2) {
                    Circle().fill(ink.opacity(0.7)).frame(width: 5, height: 5).accessibilityHidden(true)
                    Text(reason).font(StrandFont.subhead).foregroundStyle(ink.opacity(0.88))
                }
            }
            if let doctor = TrainingLoadScaleText.doctor(scale.strain) {
                Text(doctor).font(StrandFont.caption).foregroundStyle(ink.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(NoopMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // The people stand on the right with their heads at the upper edge, so a flat card crops from below.
            Color.black.overlay(alignment: .topTrailing) {  // theme-ok: on a photo
                Image("loadPhoto_" + TrainingLoadScaleText.photo(scale, person: person)).resizable().scaledToFill()
            }
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: .black.opacity(0.62), location: 0.6),  // theme-ok: on a photo
                                       .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)  // theme-ok: on a photo
            }
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
    }

    private var person: MedalSeries.Person? {
        let d = UserDefaults.standard
        return MedalSeries.Person(sex: d.string(forKey: "profile.sex") ?? "", bodyFormulaSex: d.string(forKey: "profile.bodyFormulaSex") ?? "")
    }

    /// The same corner the cards below take from the theme (`NoopCard`).
    private static var corner: CGFloat {
        NoopVisualStyle.skin == .forge ? CGFloat(ThemeStore.current.radii.card) : NoopMetrics.cardRadius
    }

    private static func symbol(_ feeling: WeekFeeling) -> String {
        switch feeling {
        case .fresh: return "battery.100percent"
        case .normal: return "battery.50percent"
        case .wornOut: return "battery.25percent"
        }
    }

    private var question: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(TrainingLoadScaleText.feelingQuestion).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    Spacer(minLength: NoopMetrics.space2)
                    Button(TrainingLoadScaleText.skip) { onFeeling(nil) }
                        .buttonStyle(.plain).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                }
                HStack(spacing: NoopMetrics.space2) {
                    ForEach([WeekFeeling.fresh, .normal, .wornOut], id: \.self) { feeling in
                        Button { onFeeling(feeling) } label: {
                            VStack(spacing: NoopMetrics.space1) {
                                Image(systemName: Self.symbol(feeling)).font(StrandFont.title2).accessibilityHidden(true)
                                Text(TrainingLoadScaleText.feeling(feeling)).font(StrandFont.subhead)
                                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(StrandPalette.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: CGFloat(ThemeStore.current.radii.inner), style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if answerFailed {
                    Text("Not saved. Try again.").font(StrandFont.caption).foregroundStyle(StrandPalette.statusCritical)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One lane, compact so that both stand on the first screen: word, amount and mark beside the line of its weeks. A sentence
/// follows only where the word alone does not say it.
struct TrainingLoadScaleCard: View {
    let lane: TrainingLoadScale.Lane
    let scale: TrainingLoadScale

    @Environment(\.dynamicTypeSize) private var typeSize
    private var kind: TrainingLaneKind { lane.reading.lane }
    private var tint: Color {
        kind == .strength ? StrandPalette.strengthLane(or: StrandPalette.forgeTrainingAccent) : StrandPalette.cardioLane(or: StrandPalette.metricCyan)
    }

    var body: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: NoopMetrics.space3))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: NoopMetrics.space4))
                layout {
                    facts.frame(maxWidth: .infinity, alignment: .leading)
                    if lane.points.contains(where: { $0.amount != nil }) {
                        TrainingLoadScaleLine(lane: lane, rated: !scale.unrated, tint: tint).frame(maxWidth: .infinity)
                    }
                }
                if let sentence = TrainingLoadScaleText.sentence(lane, scale: scale) {
                    Text(sentence).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
                if let gap = TrainingLoadScaleText.gap(lane) {
                    Text(gap).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TrainingLoadScaleText.spoken(lane, scale: scale))
        .accessibilityValue(TrainingLoadScaleText.sentence(lane, scale: scale) ?? "")
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: NoopMetrics.space1) {
                Text(TrainingLoadScaleText.lane(kind)).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                Image(systemName: "chevron.right").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
            if !scale.unrated {
                Text(TrainingLoadScaleText.word(lane.reading.word)).font(StrandFont.title2).foregroundStyle(StrandPalette.textPrimary)
            }
            Text(TrainingLoadScaleText.amount(lane.reading))
                .font(scale.unrated ? StrandFont.title2 : StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
            if let mark = scale.unrated ? TrainingLoadScaleText.usual(lane) : TrainingLoadScaleText.mark(lane) {
                Text(mark).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The seven days through each day of eight weeks, on the good band. Strength has no lower edge, its days are the dots.
private struct TrainingLoadScaleLine: View {
    let lane: TrainingLoadScale.Lane
    let rated: Bool
    let tint: Color

    private struct Dot: Identifiable { let id: Int; let amount: Int; let run: Int }

    /// Unmeasured days break the line instead of drawing a week nobody measured.
    private var dots: [Dot] {
        var run = 0, out: [Dot] = []
        for (i, point) in lane.points.enumerated() {
            guard let amount = point.amount else { run += 1; continue }
            out.append(Dot(id: i, amount: amount, run: run))
        }
        return out
    }

    private var edges: (good: Int?, aLot: Int) { AmountScale.edges(lane.reading.lane) }
    private var markInUnit: Int { lane.reading.lane == .cardio && rated ? lane.mark.value : 0 }

    // The chart in pieces, because the older compiler that builds the release gives up on one expression this long.
    @ChartContentBuilder private var band: some ChartContent {
        if rated, let good = edges.good {
            RectangleMark(yStart: .value("", good), yEnd: .value("", edges.aLot)).foregroundStyle(tint.opacity(0.10))
        }
        if rated {
            RuleMark(y: .value("", edges.aLot)).lineStyle(StrokeStyle(lineWidth: 1)).foregroundStyle(StrandPalette.hairline)
                .annotation(position: .top, alignment: .leading, spacing: 2) { edge(TrainingLoadScaleText.word(.aLot)) }
            if let good = edges.good {
                RuleMark(y: .value("", good)).lineStyle(StrokeStyle(lineWidth: 1)).foregroundStyle(StrandPalette.hairline)
            }
            if markInUnit > 0, markInUnit != edges.good {
                RuleMark(y: .value("", markInUnit)).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4])).foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }

    @ChartContentBuilder private func curve(_ shown: [Dot]) -> some ChartContent {
        ForEach(shown) { dot in
            AreaMark(x: .value("", dot.id), yStart: .value("", 0), yEnd: .value("", dot.amount), series: .value("", dot.run))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [tint.opacity(0.24), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("", dot.id), y: .value("", dot.amount), series: .value("", dot.run))
                .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).foregroundStyle(tint)
        }
        if let last = shown.last {
            PointMark(x: .value("", last.id), y: .value("", last.amount)).symbolSize(50).foregroundStyle(tint)
        }
    }

    @ChartContentBuilder private var strengthDays: some ChartContent {
        if lane.reading.lane == .strength {
            ForEach(lane.points.indices.filter { lane.points[$0].isStrengthDay }, id: \.self) { i in
                PointMark(x: .value("", i), y: .value("", 0)).symbolSize(9).foregroundStyle(tint.opacity(0.7))
            }
        }
    }

    private func top(_ shown: [Dot]) -> Double {
        let highest: Int = shown.map(\.amount).max() ?? 0, line: Int = rated ? edges.aLot : 0
        return Double(max(highest, markInUnit, line, 1)) * 1.15
    }

    var body: some View {
        let shown = dots
        VStack(alignment: .leading, spacing: NoopMetrics.space1) {
            Chart {
                band
                curve(shown)
                strengthDays
            }
            .chartXScale(domain: 0...max(lane.points.count, 1))
            .chartYScale(domain: 0...top(shown))
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { _ in
                    AxisValueLabel().font(StrandFont.captionNumber).foregroundStyle(StrandPalette.textTertiary)
                }
            }
            .chartLegend(.hidden)
            .frame(height: 84)
            Text("Last eight weeks")
            .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }

    private func edge(_ text: String) -> some View {
        Text(text).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
    }
}
