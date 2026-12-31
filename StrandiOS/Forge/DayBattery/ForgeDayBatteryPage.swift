#if os(iOS)
import SwiftUI
import Charts
import StrandAnalytics
import StrandCore
import StrandDesign

/// Forgecore: the wearer's energy for today as a battery, out of 100, and what has used it. It stands on its own: it feeds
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
                    FigureBesideEmpty { ForgeStateLine(.empty(EnergyBatteryText.reason(why).words)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            case .ready(let r):
                ForEach(DayBatteryPageBlock.allCases, id: \.self) { block($0, r) }
            }
            Text(verbatim: EnergyBatteryText.estimate.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .readsForgecore()
    }

    /// The page's blocks stand in the core for both phones (`DayBatteryPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: DayBatteryPageBlock, _ r: EnergyBattery.Reading) -> some View {
        switch block {
        case .now: now(r)
        case .uses: uses(r)
        case .notes: notes(r)
        }
    }

    /// The value, where the day began, and the way between.
    private func now(_ r: EnergyBattery.Reading) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 24) {
                ForgecoreBattery(picture: r.picture, upright: true).frame(width: 84, height: 184)
                VStack(alignment: .leading, spacing: 2) {
                    Text.forgeFigure(EnergyBatteryText.value(r.now).words, 38).foregroundStyle(ForgeColor.text)
                    Text(verbatim: EnergyBatteryText.morning(r.start).words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    FigureCompanion(spot: .battery, above: 8).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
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
                        // The colour its slice has in the battery; what gave something back has none there.
                        Circle().fill(portion.points < 0 ? ForgecoreBattery.color(portion.cause) : ForgeColor.accent)
                            .frame(width: 10, height: 10).accessibilityHidden(true)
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

    private func date(_ ts: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(ts)) }
    private var end: Int { reading.forecast.last?.ts ?? reading.curve.last?.ts ?? reading.wakeTs }
    /// A name, so it is said as it is and never looked up.
    private static let name = "Core Battery"
    private var domain: ClosedRange<Date> { date(reading.wakeTs)...date(max(end, reading.wakeTs + 3_600)) }

    var body: some View {
        chart.frame(height: 170)
            .readableChart("Core Battery", .dated(reading.curve.map { (date: date($0.ts), value: $0.value) }, as: .time),
                           as: .number(), style: ReadableChartStyle(color: ForgeColor.accent, showsRest: false))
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
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.hour().minute().locale(AppLanguage.activeLocale)).foregroundStyle(ForgeColor.secondary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0, 50, 100]) { _ in
                AxisGridLine(stroke: ChartLook.grid).foregroundStyle(ForgeColor.separator)
                AxisValueLabel().foregroundStyle(ForgeColor.secondary)
            }
        }
    }
}

/// The battery itself: filled to now, above it what the day took since this morning, and a mark where a calm rest of the
/// day would end. A thin case with the charge lying inside it: slim on Today, standing on its page. Its shares come from the core (`EnergyBattery.Picture`).
struct ForgecoreBattery: View {
    let picture: EnergyBattery.Picture
    var upright = false
    private static let gap: CGFloat = 2

    static func color(_ cause: EnergyBattery.Cause) -> Color {
        switch cause {
        case .load: return ForgeColor.trainingAccent
        case .stress: return ForgeColor.nutrientRose
        case .awake, .quiet, .nap: return ForgeColor.tertiary
        }
    }

    var body: some View {
        GeometryReader { g in
            let long = upright ? g.size.height : g.size.width, short = upright ? g.size.width : g.size.height
            let line: CGFloat = upright ? 2 : 1.5, wall = line + (upright ? 4 : 2.5)
            let cap: CGFloat = upright ? 6 : 3, radius = short * (upright ? 0.24 : 0.36)
            let shell = ForgeColor.secondary.opacity(0.45)
            let inner = long - cap - Self.gap - 2 * wall
            ZStack(alignment: upright ? .bottom : .leading) {
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(shell, lineWidth: line)
                    .frame(width: upright ? short : long - cap - Self.gap, height: upright ? long - cap - Self.gap : short)
                Capsule().fill(shell)
                    .frame(width: upright ? short * 0.36 : cap, height: upright ? cap : short * 0.36)
                    .frame(width: g.size.width, height: g.size.height, alignment: upright ? .top : .trailing)
                cells(inner)
                    .clipShape(RoundedRectangle(cornerRadius: radius - wall, style: .continuous))
                    .overlay(alignment: upright ? .bottom : .leading) { evening(inner) }
                    .padding(wall)
                    .frame(width: upright ? short : nil, height: upright ? nil : short)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: upright ? .bottom : .leading)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// Now first, then each cause outwards to this morning's level.
    @ViewBuilder private func cells(_ inner: CGFloat) -> some View {
        let now = cell(ForgeColor.accentShape, picture.filled, inner)
        if upright {
            VStack(spacing: Self.gap) {
                ForEach(Array(picture.used.reversed()), id: \.cause) { cell(Self.color($0.cause), $0.share, inner) }
                now
            }
            .frame(height: inner, alignment: .bottom)
        } else {
            HStack(spacing: Self.gap) {
                now
                cell(ForgeColor.accentShape.opacity(0.25), max(0, picture.morning - picture.filled), inner)
            }
            .frame(width: inner, alignment: .leading)
        }
    }

    private func cell(_ color: Color, _ share: Double, _ inner: CGFloat) -> some View {
        let size = max(0, inner * share - Self.gap)
        return color.frame(width: upright ? nil : size, height: upright ? size : nil)
    }

    @ViewBuilder private func evening(_ inner: CGFloat) -> some View {
        if let bedtime = picture.bedtime, picture.filled - bedtime > 0.02 {
            Capsule().fill(ForgeColor.onAccent.opacity(0.75))
                .frame(width: upright ? nil : 2, height: upright ? 2 : nil)
                .padding(upright ? .horizontal : .vertical, upright ? 12 : 3)
                .offset(x: upright ? 0 : inner * bedtime, y: upright ? -inner * bedtime : 0)
        }
    }
}

/// Forgecore under the rings on Today, on the page's own reading, while it is switched on. Without any night it says nothing.
struct ForgecoreOnToday: View {
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var model = ForgecoreModel.shared
    @AppStorage(ExtraFeatures.forgecoreKey) private var isOn = true

    private var speaks: Bool {
        if case .missing(.night) = model.phase { return false }
        return PageReady.forgecore && isOn
    }

    var body: some View {
        // The reading goes on while the card is silent, so it comes back with the first night.
        VStack(spacing: 0) { if speaks { card } }
            .modifier(ForgecoreReads(on: PageReady.forgecore && isOn))
    }

    /// One line: the battery, its name and where it stands. Everything else is on its page (owner 2026-12-31).
    private var card: some View {
        LumenOpening(open: .page(.forgecore)) {
            HStack(spacing: 12) {
                if case .ready(let r) = model.phase { ForgecoreBattery(picture: r.picture).frame(width: 52, height: 22) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: ForgePageCard.forgecore.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    if let why {
                        Text(verbatim: why).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                switch model.phase {
                case .ready(let r):
                    Text.forgeFigure(EnergyBatteryText.value(r.now).words, 22).foregroundStyle(ForgeColor.text)
                case .loading: ProgressView().controlSize(.small)
                default: EmptyView()
                }
                Image(systemName: "chevron.right").font(ForgeFont.caption).foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 24)
            .contentShape(Rectangle())
            .forgeCard(radius: ForgeRadius.card, padding: 16, wash: ForgeColor.accent)
            .accessibilityElement(children: .combine)
        }
    }

    /// Why there is no level yet, in the core's words.
    private var why: String? {
        switch model.phase {
        case .failed: return String(localized: "This could not be read.")
        case .missing(let reason): return EnergyBatteryText.reason(reason).words
        default: return nil
        }
    }
}

private struct ForgecoreReads: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.readsForgecore() } else { content }
    }
}
#endif
