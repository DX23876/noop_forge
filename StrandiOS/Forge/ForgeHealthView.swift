#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

/// The redesign's Health tab (reordered 2026-12-05): the vitals against the wearer's own range first, then the
/// cycle when it is on, the long view (AgeLess, the week as rings into Trends, the weekly report) and the three
/// areas that have no tab of their own (heart, body, mind).
///
/// The vitals come from `BodyVitalSigns.readings`, the same resolver the shipped Health screen draws its
/// tiles from, so both designs always agree on what is in range.
struct ForgeHealthView: View {
    let onProfile: () -> Void
    var onAsk: (String) -> Void = { _ in }
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    @AppStorage(RhythmAgeFeature.defaultsKey) private var rhythmAgeEnabled = false

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.scrollToTopSignal) private var scrollToTopSignal
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.temperatureKey) private var temperatureRaw = ""
    @AppStorage(UnitPrefs.skinTempDisplayKey) private var skinTempDisplayRaw = ""
    private var healthspanEnabled: Bool { HealthspanFeature.isEnabled }
    @State private var healthspan: HealthspanWeek?
    private var unitSystem: UnitSystem { UnitSystem(rawValue: unitSystemRaw) ?? .metric }

    @State private var hrvOverCountByDay: [String: Double] = [:]
    /// The strap's own nightly blood-oxygen estimate, read the way Today reads it.
    @State private var spo2CandidateByDay: [String: Double] = [:]
    @State private var restByDay: [String: Double] = [:]
    /// The resolved vitals, kept between redraws: resolving walks every stored day of every source, and the
    /// tab redraws for many reasons that do not touch the vitals (editing tiles, a tile store change, a
    /// Repository publish of something else). Rebuilt only when `vitalsInputs` changes.
    @State private var vitalsCache: VitalsCache?
    @ObservedObject private var tileStore = ForgeVitalTileStore.shared
    @AppStorage(ForgeVitalTileStore.columnsKey) private var tileColumnsRaw = 2
    @State private var editingTiles = false
    @State private var tilePick: ForgeVitalTilePick?
    /// Everything the vitals resolve from. `refreshSeq` stands for the source rows: the Repository assigns
    /// `vitalRows` only in the publish that bumps it; `days.count` covers previews, which set `days` alone.
    private struct VitalsInputs: Hashable {
        let refreshSeq: Int
        let dayCount: Int
        let logicalDay: String
        let unitSystem: String
        let temperature: String
        let skinTemp: String
        let spo2Candidate: [String: Double]
        let hrvOverCount: [String: Double]
    }

    private struct VitalsCache {
        let inputs: VitalsInputs
        let all: [BodyVitalReading]
    }

    private var vitalsInputs: VitalsInputs {
        VitalsInputs(refreshSeq: repo.refreshSeq, dayCount: repo.days.count,
                     logicalDay: Repository.logicalDayKey(Date()), unitSystem: unitSystemRaw,
                     temperature: temperatureRaw, skinTemp: skinTempDisplayRaw,
                     spo2Candidate: spo2CandidateByDay, hrvOverCount: hrvOverCountByDay)
    }

    private func resolveVitals() -> [BodyVitalReading] {
        BodyVitalSigns.readings(
            sourceRows: repo.vitalMetricRows,
            temperatureUnit: UnitPrefs.resolveTemperature(system: unitSystem, override: temperatureRaw),
            spo2CandidateByDay: spo2CandidateByDay,
            hrvOverCountByDay: hrvOverCountByDay,
            skinTempPreferred: SkinTempDisplay.Kind(rawValue: skinTempDisplayRaw) ?? .absolute)
    }

    /// Every vital the resolver knows, empty ones included: a chosen tile shows "–" rather than vanishing.
    /// Read from the cache when it matches; the first frame, before the cache is filled, resolves once.
    private var allReadings: [BodyVitalReading] {
        if let vitalsCache, vitalsCache.inputs == vitalsInputs { return vitalsCache.all }
        return resolveVitals()
    }

    private func refreshVitalsCache() {
        let inputs = vitalsInputs
        guard vitalsCache?.inputs != inputs else { return }
        vitalsCache = VitalsCache(inputs: inputs, all: resolveVitals())
    }

    private static func ordered(_ all: [BodyVitalReading]) -> [BodyVitalReading] {
        all
            // The raw optical reading is an experimental instrument; an empty one is noise on this tab.
            .filter { !($0.key == "spo2raw" && $0.value == nil) }
            // The prototype's order: HRV, resting heart rate, blood oxygen, breathing, then the rest.
            .sorted { Self.order($0.key) < Self.order($1.key) }
    }

    private func vitalTile(_ r: BodyVitalReading, compact: Bool = false) -> some View {
        NavigationLink(value: TabRoute.metric(r.key == "spo2raw" ? "spo2" : r.key)) {
            // Three to a row leave no room for the state words; the hero above still names what is out.
            ForgeMetricTile(label: compact ? r.label : Self.plainLabel(r), value: r.value.map(r.format), unit: r.unit,
                            trend: r.sparkline, tint: r.metricColor,
                            badge: compact ? nil : badge(r), minHeight: compact ? 96 : 132)
        }
        .buttonStyle(LiquidPressStyle())
    }

    private static func order(_ key: String) -> Int {
        ["hrv", "rhr", "spo2", "resp", "skin", "spo2raw"].firstIndex(of: key) ?? 99
    }

    var body: some View {
        let all = allReadings
        let readings = Self.ordered(all)
        let scored = readings.filter { $0.banding.band != .noData && $0.key != "spo2raw" }
        let inRange = scored.filter { $0.banding.band == .inRange }.count
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForgeLargeHeader(title: "Health", onProfile: onProfile) {
                        ForgeCoachButton(page: .health, day: Repository.logicalDayKey(Date()))
                        ForgeSearchButton()
                    }
                    .id("forge-health-top")
                    VStack(alignment: .leading, spacing: 14) {
                        // One head for the vitals (owner, 2026-12-05): how many sit in the wearer's range, and the
                        // tiles straight under it. The chip list that named each vital a second time is gone, as
                        // is "last night": the tiles carry their own state, and the night itself lives on Sleep.
                        vitalsHead(scored: scored, inRange: inRange)

                        if let off = scored.first(where: { $0.banding.band == .outOfRange }) {
                            offRangeCard(off)
                        }

                        vitalTiles(readings, all: all)

                        // The cycle at a glance, only while cycle tracking is on.
                        ForgeCycleSummaryCard()

                        // Where the body stands over months: AgeLess when it is on, then the last week as rings
                        // (the way into Trends), then the read-backs.
                        ForgeSectionTitle(title: "Long term")
                        if healthspanEnabled { ForgeAgeLessHero(week: healthspan) }
                        weekInRings
                        longTermLinks

                        // The three areas that have no tab of their own. Fitness, Sleep and the old "More" tile are
                        // gone: Training and Sleep are tabs, and Explore and Compare live on the profile page.
                        ForgeSectionTitle(title: "Areas")
                        HStack(alignment: .top, spacing: 10) {
                            ForEach([ForgeFocusArea.vitals, .body, .mind]) { area in
                                NavigationLink(value: ForgeRoute.focus(area)) { ForgeAreaTile(area: area) }
                                    .buttonStyle(LiquidPressStyle())
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .forgeDemoScrollAnchor()
            .onChange(of: scrollToTopSignal) { _, _ in
                withAnimation(.smooth) { proxy.scrollTo("forge-health-top", anchor: .top) }
            }
        }
        .background(ForgeBackground(tab: .health))
        .overlay { ForgeStatusBarScrim(tab: .health) }
        .refreshable { await ForgeConnectedRefresh.shared.pull(); await repo.refresh() }
        .overlay(alignment: .top) { ForgeRefreshStrips() }
        .sheet(item: $tilePick) { pick in tilePicker(pick) }
        .task(id: repo.days.count) { await load() }
        .onAppear(perform: refreshVitalsCache)
        .onChange(of: vitalsInputs) { _, _ in refreshVitalsCache() }
        .task(id: "\(repo.refreshSeq)|\(healthspanEnabled)") {
            guard healthspanEnabled, let sex = HealthspanEngine.Sex(profileValue: profile.sex) else { healthspan = nil; return }
            healthspan = await HealthspanSnapshot.load(repo: repo, age: profile.age, sex: sex)?.weeks.last
        }
    }

    /// The vitals' head: how many of them sit in the wearer's own range, and Edit beside it, so the tiles under
    /// it need no title of their own.
    private func vitalsHead(scored: [BodyVitalReading], inRange: Int) -> some View {
        HStack(alignment: .bottom, spacing: NoopMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your vitals").font(.system(.subheadline, weight: .medium)).foregroundStyle(ForgeColor.secondary)
                Text(scored.isEmpty ? String(localized: "No readings yet")
                     : String(localized: "\(inRange) of \(scored.count) in range"))
                    .font(.system(.title2, weight: .bold)).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            // The head takes the width before Edit does, so a short line is not hyphenated beside empty space.
            .layoutPriority(1)
            Spacer(minLength: NoopMetrics.space2)
            if !editingTiles {
                Button { withAnimation(.snappy) { editingTiles = true } } label: {
                    Text("Edit").font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.accent)
                        .padding(.horizontal, 14).frame(minHeight: 34)
                        .background(Capsule().fill(StrandPalette.surfaceRaised.opacity(0.72)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
    }

    /// The last seven days' Charge, Effort and Rest as small stacked rings under the name of the page they open:
    /// the week is the near end of Trends, so the card is its door rather than a second list row beside it.
    private var weekInRings: some View {
        let days = Array(repo.days.suffix(7))
        return NavigationLink(value: TabRoute.trends) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: NoopMetrics.space3) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ForgeColor.charge)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trends").font(.system(.headline)).foregroundStyle(ForgeColor.text)
                        Text("Charge, Effort and Rest over months").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: NoopMetrics.space2)
                    Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.tertiary)
                }
                if !days.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Last 7 days").font(.system(.caption, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
                        HStack(spacing: 0) {
                            ForEach(days, id: \.day) { d in
                                VStack(spacing: 4) {
                                    ForgeMiniRings(charge: d.recovery, effort: d.strain, rest: restByDay[d.day])
                                        .frame(width: 34, height: 34)
                                    Text(Self.weekday(d.day)).font(.system(.caption2)).foregroundStyle(ForgeColor.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding(12)
                    .background(ForgeCardSurface(radius: ForgeRadius.inner))
                }
            }
            // No wash: AgeLess right above already carries the green, and two green cards ran together.
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
        .buttonStyle(LiquidPressStyle())
    }

    /// The read-backs of the long view: the weekly report, and Daily rhythm while it is switched on in the Lab.
    /// Two sit side by side; one alone takes the row as a wide card.
    @ViewBuilder private var longTermLinks: some View {
        let report = ForgeLongTermTile(route: AnyHashable(ForgeRoute.weeklyReport), symbol: "calendar", tint: ForgeColor.accent,
                                       title: String(localized: "Weekly report"), subtitle: String(localized: "Your week read back"),
                                       wide: !rhythmAgeEnabled)
        if rhythmAgeEnabled {
            HStack(alignment: .top, spacing: 10) {
                report
                ForgeLongTermTile(route: AnyHashable(MoreDestination.rhythmAge), symbol: "sun.and.horizon", tint: ForgeColor.food,
                                  title: String(localized: "Daily rhythm"),
                                  subtitle: String(localized: "Your rhythm age from movement over the day"))
            }
        } else {
            report
        }
    }

    private static let dayKeyParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func weekday(_ key: String) -> String {
        guard let date = dayKeyParser.date(from: key) else { return "" }
        return date.formatted(.dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
    }

    /// The first vital outside the wearer's range, as the prototype's card: what it is, last night's value
    /// and its recent nights large, with the coach's questions when the coach is on. Works with it off.
    private func offRangeCard(_ r: BodyVitalReading) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Outside your usual range", systemImage: "waveform.path.ecg")
                .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.accent)
            Text("\(Self.plainLabel(r)) is outside your usual range").font(.system(.title3, weight: .bold))
                .foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            if let value = r.value {
                Text("**\(r.format(value)) \(r.unit)** last night. \(r.stateText).")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            if let line = r.sparkline, line.count > 1 {
                Sparkline(values: line, gradient: Gradient(colors: [ForgeColor.effort.opacity(0.6), ForgeColor.effort]),
                          lineWidth: 2, showsArea: true)
                    .frame(height: 90)
                    .padding(12)
                    .background(ForgeCardSurface(radius: ForgeRadius.inner))
                    .accessibilityHidden(true)
            }
            if coachFeatureEnabled {
                FlowRows(spacing: 8) {
                    ForgeChip(title: String(localized: "What's causing it?")) {
                        onAsk(String(localized: "My \(r.label) was outside my usual range last night. What could be causing it?"))
                    }
                    ForgeChip(title: String(localized: "Should I rest?")) {
                        onAsk(String(localized: "My \(r.label) was outside my usual range last night. Should I rest or train lighter today?"))
                    }
                }
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// The strap's blood-oxygen figure is an estimate, not a calibrated reading, and the tile says so.
    private func badge(_ r: BodyVitalReading) -> (text: String, tone: ForgeBadge.Tone) {
        if Self.isEstimate(r) { return (String(localized: "Estimated"), .neutral) }
        return (r.stateText, badgeTone(r))
    }

    /// A blood-oxygen value NOOP resolved itself is the strap's estimate: a calibrated one only arrives by import.
    static func isEstimate(_ r: BodyVitalReading) -> Bool {
        r.key == "spo2" && r.value != nil && r.source == .noopComputed
    }

    private func badgeTone(_ r: BodyVitalReading) -> ForgeBadge.Tone {
        switch r.banding.band {
        case .inRange: return .good
        case .outOfRange: return .attention
        case .noData: return .neutral
        }
    }

    private func load() async {
        // Same flags the shipped Health tiles read, so an over-counted night is captioned identically.
        let oc = await repo.exploreSeries(key: "hrv_rr_overcount", source: "my-whoop", days: 14)
        hrvOverCountByDay = Dictionary(oc.map { ($0.day, $0.value) }, uniquingKeysWith: { a, _ in a })
        let cand = await repo.exploreSeries(key: "spo2_candidate", source: "my-whoop", days: 30)
        spo2CandidateByDay = Dictionary(cand.map { ($0.day, $0.value) }, uniquingKeysWith: { _, last in last })
        let rest = await repo.exploreSeries(key: "sleep_performance", source: Repository.whoopSource, days: 14)
        restByDay = Dictionary(rest.map { ($0.day, $0.value) }, uniquingKeysWith: { _, last in last })
    }
}

extension ForgeHealthView {
    /// The vitals in whole words on this tab ("Resting heart rate", not "Resting HR"): the shared labels are
    /// abbreviated for the denser shipped screens.
    static func plainLabel(_ r: BodyVitalReading) -> String {
        switch r.key {
        case "rhr": return String(localized: "Resting heart rate")
        case "resp": return String(localized: "Breathing rate")
        case "spo2", "spo2raw": return String(localized: "Blood oxygen")
        case "skin": return String(localized: "Skin temperature")
        default: return r.label
        }
    }
}
#endif

#if os(iOS)
extension ForgeHealthView {
    private var tileColumns: Int { KeyMetricPrefs.columns(tileColumnsRaw) }

    /// The tiles before the wearer chose any: the night's vitals in the prototype's order.
    private func defaultTiles(_ readings: [BodyVitalReading]) -> [ForgeVitalTile] {
        readings.compactMap { ForgeVitalTile(rawValue: $0.key) }
    }

    /// The tiles on show: AgeLess only while AgeLess is switched on.
    private func shownTiles(_ readings: [BodyVitalReading]) -> [ForgeVitalTile] {
        tileStore.tiles(default: defaultTiles(readings)).filter { $0 != .ageless || healthspanEnabled }
    }

    private func offeredTiles() -> [ForgeVitalTile] {
        ForgeVitalTile.allCases.filter { $0 != .ageless || healthspanEnabled }
    }

    func tileTitle(_ t: ForgeVitalTile, all: [BodyVitalReading]) -> String {
        if let r = all.first(where: { $0.key == t.rawValue }) {
            return t == .spo2raw ? r.label : Self.plainLabel(r)
        }
        switch t {
        case .ageless: return "AgeLess"
        case .vo2max: return String(localized: "VO₂ Max")
        case .weight: return String(localized: "Weight")
        case .stress: return String(localized: "Stress")
        case .steps: return String(localized: "Steps")
        default: return t.rawValue
        }
    }

    /// Rows of two or three; a short last row stretches its tiles instead of leaving a hole.
    @ViewBuilder func vitalTiles(_ readings: [BodyVitalReading], all: [BodyVitalReading]) -> some View {
        let tiles = shownTiles(readings)
        let current = tileStore.tiles(default: defaultTiles(readings))
        let rows = stride(from: 0, to: tiles.count, by: tileColumns).map { Array(tiles[$0..<min($0 + tileColumns, tiles.count)]) }
        VStack(alignment: .leading, spacing: 10) {
            if editingTiles {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Edit Vitals").font(.system(.headline)).foregroundStyle(ForgeColor.text)
                        Spacer()
                        Button { withAnimation(.snappy) { editingTiles = false } } label: {
                            Text("Done").font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.onAccent)
                                .padding(.horizontal, 16).frame(minHeight: 36)
                                .background(Capsule().fill(ForgeColor.accent))
                        }
                        .buttonStyle(.plain)
                    }
                    Text("Tap a tile to swap it, drag to reorder. Up to nine tiles.")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tiles per row").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
                        Picker("Tiles per row", selection: Binding(get: { tileColumns }, set: { tileColumnsRaw = $0 })) {
                            ForEach(KeyMetricPrefs.columnChoices, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                }
                .padding(14)
                .background(ForgeCardSurface(radius: 22))
            }
            ForEach(rows, id: \.first!.id) { row in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(row) { t in tileCell(t, all: all, current: current) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if editingTiles && current.count < ForgeVitalTileStore.maxTiles {
                Button { tilePick = .add } label: {
                    Label("Add a tile", systemImage: "plus.circle.fill")
                        .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.accent)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(ForgeCardSurface(radius: 22))
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.impact, trigger: editingTiles)
    }

    @ViewBuilder private func tileContent(_ t: ForgeVitalTile, all: [BodyVitalReading]) -> some View {
        let compact = tileColumns > 2
        if t.isVital {
            if let r = all.first(where: { $0.key == t.rawValue }) {
                vitalTile(r, compact: compact)
            } else {
                ForgeMetricTile(label: tileTitle(t, all: all), value: nil, unit: "", minHeight: compact ? 96 : 132)
            }
        } else if t == .ageless {
            NavigationLink(value: ForgeRoute.ageless) {
                ForgeMetricTile(label: "AgeLess",
                                value: healthspan.map { HealthspanSection.years($0.result.healthspanAge) },
                                unit: String(localized: "years"),
                                tint: ForgeColor.accent,
                                badge: compact ? nil : healthspan.map {
                                    let younger = $0.result.healthspanAge <= $0.result.chronologicalAge
                                    return (String(localized: "Age \(HealthspanSection.years($0.result.chronologicalAge))"),
                                            younger ? .good : .attention)
                                },
                                minHeight: compact ? 96 : 132)
            }
            .buttonStyle(LiquidPressStyle())
        } else if let m = t.measure {
            ForgeHealthMeasureTile(key: m.key, source: m.source, label: tileTitle(t, all: all), compact: compact)
        }
    }

    @ViewBuilder private func tileCell(_ t: ForgeVitalTile, all: [BodyVitalReading], current: [ForgeVitalTile]) -> some View {
        let content = tileContent(t, all: all).frame(maxWidth: .infinity)
        if editingTiles {
            content
                .allowsHitTesting(false)
                .overlay {
                    // The whole tile swaps it; the badge in the corner removes it.
                    Color.clear.contentShape(Rectangle()).onTapGesture { tilePick = .replace(t) }
                }
                .overlay(alignment: .topLeading) {
                    Button {
                        withAnimation(.snappy) { tileStore.set(current.filter { $0 != t }) }
                    } label: {
                        Image(systemName: "minus.circle.fill").font(.title2)
                            .symbolRenderingMode(.palette).foregroundStyle(.white, ForgeColor.secondary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -14, y: -14)
                    .accessibilityLabel(Text("Remove tile"))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: Text("Swap")) { tilePick = .replace(t) }
                .accessibilityAction(named: Text("Move earlier")) { shiftTile(t, by: -1, current: current) }
                .accessibilityAction(named: Text("Move later")) { shiftTile(t, by: 1, current: current) }
                .draggable(t.rawValue)
                .dropDestination(for: String.self) { items, _ in
                    guard let raw = items.first, let moved = ForgeVitalTile(rawValue: raw), moved != t else { return false }
                    var list = current.filter { $0 != moved }
                    list.insert(moved, at: list.firstIndex(of: t) ?? list.count)
                    withAnimation(.snappy) { tileStore.set(list) }
                    return true
                }
        } else {
            // Held, a tile starts the editor, as on Today; a plain tap still opens its page.
            content
                .highPriorityGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                    withAnimation(.snappy) { editingTiles = true }
                })
                .accessibilityAction(named: Text("Edit Vitals")) { editingTiles = true }
        }
    }

    private func shiftTile(_ t: ForgeVitalTile, by delta: Int, current: [ForgeVitalTile]) {
        guard let from = current.firstIndex(of: t), current.indices.contains(from + delta) else { return }
        var list = current
        list.swapAt(from, from + delta)
        tileStore.set(list)
    }

    func tilePicker(_ pick: ForgeVitalTilePick) -> some View {
        let all = allReadings
        let current = tileStore.tiles(default: defaultTiles(Self.ordered(all)))
        return ForgeVitalTilePicker(pick: pick, placed: current, offered: offeredTiles(), title: { tileTitle($0, all: all) }) { chosen in
            withAnimation(.snappy) {
                switch pick {
                case .add:
                    tileStore.set(current + [chosen])
                case .replace(let old):
                    tileStore.set(current.map { $0 == old ? chosen : $0 })
                }
            }
        }
    }
}
#endif

#if os(iOS)
/// One of the three areas at the foot of the Health tab: its symbol in its colour, its name, and a soft wash of
/// the same colour from the top, as the tiles on the profile page, so the two pages read as one family.
struct ForgeAreaTile: View {
    let area: ForgeFocusArea
    @ScaledMetric(relativeTo: .title2) private var markSize: CGFloat = 26

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            Image(systemName: area.symbol)
                .font(.system(size: markSize, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(area.tint)
                .frame(height: markSize + 4, alignment: .leading)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(area.title)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
                .multilineTextAlignment(.leading)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .background {
            shape.fill(StrandPalette.surfaceRaised.opacity(0.72))
                .overlay(shape.fill(LinearGradient(colors: [area.tint.opacity(0.18), area.tint.opacity(0.03)],
                                                   startPoint: .top, endPoint: .bottom)))
        }
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(area.title))
        .accessibilityHint(Text(area.subtitle))
        .accessibilityAddTraits(.isButton)
    }
}

/// A read-back of the long view on the Health tab (weekly report, Daily rhythm): its symbol, name and one line of
/// what it holds. Beside a second one it stands as a tile; alone it takes the row with the symbol at its side.
struct ForgeLongTermTile: View {
    let route: AnyHashable
    let symbol: String
    let tint: Color
    let title: String
    let subtitle: String
    var wide = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }

    var body: some View {
        NavigationLink(value: route) {
            Group {
                if wide {
                    HStack(spacing: NoopMetrics.space3) {
                        mark
                        words
                        Spacer(minLength: NoopMetrics.space2)
                        Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(ForgeColor.tertiary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                        mark
                        Spacer(minLength: 0)
                        words
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
                }
            }
            .background {
                shape.fill(StrandPalette.surfaceRaised.opacity(0.72))
                    .overlay(shape.fill(LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.02)],
                                                       startPoint: .top, endPoint: .bottom)))
            }
            .contentShape(shape)
        }
        .buttonStyle(LiquidPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(subtitle))
        .accessibilityAddTraits(.isButton)
    }

    private var mark: some View {
        Image(systemName: symbol)
            .font(.system(size: 22, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .frame(width: 28, height: 28, alignment: .leading)
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                .lineLimit(1).minimumScaleFactor(0.85)
            Text(subtitle).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .lineLimit(2, reservesSpace: !wide)
        }
    }
}
#endif
