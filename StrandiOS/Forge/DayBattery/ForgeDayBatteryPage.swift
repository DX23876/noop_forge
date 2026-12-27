#if os(iOS)
import SwiftUI
import Charts
import StrandAnalytics
import StrandCore
import StrandDesign

/// Forgecore: what is left for today, out of 100, and what has used it. An experiment, so it stands on its own: it feeds
/// no score and no message. Never a percentage and never a ring, which belong to the three scores. Training is a good use
/// of it, so nothing here warns or turns red.
///
/// Analysis migration required: no. Presentation only.
struct ForgeDayBatteryPage: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var model = ForgecoreModel.shared

    var body: some View {
        ForgePlainPage(title: AppPages.title(.forgecore), tab: .today, refresh: { await model.read(repo, profile, force: true) }) {
            Text(verbatim: EnergyBatteryText.what.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            switch model.phase {
            case .loading:
                ForgeStateLine(.loading(lines: 5)).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .failed:
                ForgeStateLine(.failed { Task { await model.read(repo, profile, force: true) } }).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .missing(let why):
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: EnergyBatteryText.missing.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    ForgeStateLine(.empty(EnergyBatteryText.reason(why).words))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            case .ready(let r):
                now(r)
                uses(r)
                notes(r)
            }
            Text(verbatim: EnergyBatteryText.estimate.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .readsForgecore()
    }

    /// The value, where the day began, and the way between.
    private func now(_ r: EnergyBattery.Reading) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text.forgeFigure(EnergyBatteryText.value(r.now).words, 38).foregroundStyle(ForgeColor.text)
                Text(verbatim: EnergyBatteryText.morning(r.start).words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            ForgecoreCurve(reading: r)
            if let evening = r.atBedtime {
                Text(verbatim: EnergyBatteryText.atBedtime(evening).words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let gaps = EnergyBatteryText.gaps(r) {
                Text(verbatim: gaps.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// Every cause with its whole points; they add up to the way from the morning to now.
    @ViewBuilder private func uses(_ r: EnergyBattery.Reading) -> some View {
        let shown = r.portions.filter { $0.shown != 0 }
        if !shown.isEmpty {
            ForgeSectionTitle(title: "Since you woke up")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(shown, id: \.cause) { portion in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: EnergyBatteryText.cause(portion.cause).words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(verbatim: portion.shown.formatted(.number.sign(strategy: .always()).locale(AppLanguage.activeLocale)))
                            .font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text)
                    }
                    .accessibilityElement(children: .combine)
                }
                if r.points(.load) < -0.5 {
                    Text(verbatim: EnergyBatteryText.training.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    /// What helps to read the value today, only when it is true.
    @ViewBuilder private func notes(_ r: EnergyBattery.Reading) -> some View {
        let lines = [EnergyBatteryText.morningNote(r), EnergyBatteryText.maximum(r), r.stressKnown ? nil : EnergyBatteryText.noStress].compactMap { $0 }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines, id: \.id) { line in
                    Text(verbatim: line.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }
}

/// The day from waking to now as a line, and from now on as a broken one: that part has not happened. The scale is always
/// 0 to 100, so a calm day looks calm.
struct ForgecoreCurve: View {
    let reading: EnergyBattery.Reading
    /// On Today: lower, without its scale and not read by touch, as the whole card opens the page.
    var small = false

    private func date(_ ts: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(ts)) }
    private var end: Int { reading.forecast.last?.ts ?? reading.curve.last?.ts ?? reading.wakeTs }
    /// A name, so it is said as it is and never looked up.
    private static let name = "Forgecore"
    private var domain: ClosedRange<Date> { date(reading.wakeTs)...date(max(end, reading.wakeTs + 3_600)) }

    var body: some View {
        if small {
            chart.frame(height: 56).accessibilityHidden(true)
        } else {
            chart.frame(height: 170)
                .readableChart("Forgecore", .dated(reading.curve.map { (date: date($0.ts), value: $0.value) }, as: .time),
                               as: .number(), style: ReadableChartStyle(color: ForgeColor.accent, showsRest: false))
        }
    }

    private var chart: some View {
        Chart {
            ForEach(reading.curve, id: \.ts) { p in
                LineMark(x: .value("Time", date(p.ts)), y: .value(Self.name, p.value), series: .value("Part", "day"))
                    .foregroundStyle(ForgeColor.accent)
                    .lineStyle(ChartLook.line)
            }
            ForEach(reading.forecast, id: \.ts) { p in
                LineMark(x: .value("Time", date(p.ts)), y: .value(Self.name, p.value), series: .value("Part", "ahead"))
                    .foregroundStyle(ForgeColor.tertiary)
                    .lineStyle(ChartLook.estimated())
            }
            if let last = reading.curve.last {
                PointMark(x: .value("Time", date(last.ts)), y: .value(Self.name, last.value))
                    .foregroundStyle(ForgeColor.accent)
                    .symbolSize(ChartLook.endSymbol)
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: 0...100)
        .chartXAxis {
            if !small {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.hour().minute().locale(AppLanguage.activeLocale)).foregroundStyle(ForgeColor.secondary)
                }
            }
        }
        .chartYAxis {
            if !small {
                AxisMarks(position: .trailing, values: [0, 50, 100]) { _ in
                    AxisGridLine(stroke: ChartLook.grid).foregroundStyle(ForgeColor.separator)
                    AxisValueLabel().foregroundStyle(ForgeColor.secondary)
                }
            }
        }
    }
}

/// Forgecore's card on Today, on the page's own reading. Drawn only while the experiment is on.
struct ForgecoreOnToday: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var model = ForgecoreModel.shared

    var body: some View {
        ForgeWidgetCard(title: ForgePageCard.forgecore.title, symbol: "circle.dotted.circle", open: .page(.forgecore)) {
            switch model.phase {
            case .loading: ForgeLinesLoading(lines: 2)
            case .failed: said(String(localized: "This could not be read."))
            case .missing(let why): said(EnergyBatteryText.reason(why).words)
            case .ready(let r):
                Text.forgeFigure(EnergyBatteryText.value(r.now).words, 26).foregroundStyle(ForgeColor.text)
                ForgecoreCurve(reading: r, small: true)
            }
        }
        .readsForgecore()
    }

    private func said(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
#endif
