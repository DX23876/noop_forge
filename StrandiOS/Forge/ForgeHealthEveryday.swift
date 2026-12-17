#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

/// Navigation prototype (feature/nav-prototype): the daily body and mind measures straight on the Health tab, two
/// to a row, instead of two taps deep behind the "Areas" tiles. Each tile opens the page its measure already has.
struct ForgeHealthEverydayTiles: View {
    @EnvironmentObject private var repo: Repository
    @State private var weight: [(day: String, value: Double)] = []
    @State private var stress: [(day: String, value: Double)] = []
    @State private var mood: [(day: String, value: Double)] = []
    /// Not read here: it redraws the tiles when the wearer changes their units.
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForgeSectionTitle(title: "Body and mind")
            HStack(spacing: 12) {
                NavigationLink(value: TabRoute.weight) {
                    ForgeMetricTile(label: String(localized: "Weight"), value: weightText, unit: massUnit,
                                    trend: weight.suffix(30).map(\.value), tint: .indigo,
                                    note: weight.last.map { Self.dayNote($0.day) })
                }
                .buttonStyle(LiquidPressStyle())
                NavigationLink(value: TabRoute.stress) {
                    ForgeMetricTile(label: String(localized: "Stress"), value: stress.last.map { Self.oneDecimal($0.value) },
                                    unit: "/3", trend: stress.suffix(30).map(\.value), tint: .orange,
                                    note: stress.last.map { Self.dayNote($0.day) })
                }
                .buttonStyle(LiquidPressStyle())
            }
            HStack(spacing: 12) {
                NavigationLink(value: TabRoute.metricSourced(key: "mood", source: "noop-mood")) {
                    ForgeMetricTile(label: String(localized: "Mood"), value: mood.last.map { Self.oneDecimal($0.value) },
                                    unit: "/5", trend: mood.suffix(30).map(\.value), tint: .yellow,
                                    note: mood.last.map { Self.dayNote($0.day) } ?? String(localized: "Log it with +"))
                }
                .buttonStyle(LiquidPressStyle())
                NavigationLink(value: MoreDestination.breathe) { breatheTile }
                    .buttonStyle(LiquidPressStyle())
            }
        }
        .task(id: repo.refreshSeq) { await load() }
    }

    /// Breathing has no figure to show, so its tile is an invitation with the length of a session.
    private var breatheTile: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Breathe").font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 0)
            Image(systemName: "wind").font(.system(size: 30, weight: .medium)).foregroundStyle(.teal)
                .accessibilityHidden(true)
            Text("One calm minute").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private var massUnit: String { UnitFormatter.massUnit(UnitPrefs.currentSystem()) }

    private var weightText: String? {
        guard let kg = weight.last?.value else { return nil }
        let v = UnitPrefs.currentSystem() == .imperial ? UnitFormatter.kgToPounds(kg) : kg
        return v.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.activeLocale))
    }

    private static func oneDecimal(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.activeLocale))
    }

    /// "Today", "Yesterday" or the date the figure is from, so a stale value never passes for today's.
    private static func dayNote(_ key: String) -> String {
        let today = Repository.logicalDayKey(Date())
        if key == today { return String(localized: "Today") }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: key) else { return key }
        if Calendar.current.isDateInYesterday(d) { return String(localized: "Yesterday") }
        return d.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }

    private func load() async {
        let own = await repo.exploreSeries(key: "weight", source: "noop-weight", days: 120)
        weight = own.isEmpty ? await repo.exploreSeries(key: "weight", source: "apple-health", days: 120) : own
        stress = await repo.exploreSeries(key: "stress", source: Repository.whoopSource, days: 60)
        mood = await repo.exploreSeries(key: "mood", source: "noop-mood", days: 60)
    }
}

/// Navigation prototype: everything the Health tab holds, as one quiet list at the foot of the page. It replaces
/// the three area pages and the unreachable "All features" index, so every health feature has one visible door.
struct ForgeHealthEverything: View {
    @AppStorage(RhythmAgeFeature.defaultsKey) private var rhythmAgeEnabled = false
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleEnabled = false
    private var healthspanEnabled: Bool { HealthspanFeature.isEnabled }

    private struct Entry: Identifiable {
        enum Target { case forge(ForgeRoute), tab(TabRoute), more(MoreDestination) }
        let title: String
        let subtitle: String
        let symbol: String
        let target: Target
        var lab = false
        var id: String { title }
    }

    private var groups: [(title: String, entries: [Entry])] {
        var heart = [Entry(title: String(localized: "Heart and vitals"), subtitle: String(localized: "Each vital against your usual"),
                           symbol: "heart", target: .forge(.focus(.vitals))),
                     Entry(title: String(localized: "Heart rate"), subtitle: String(localized: "The whole day, beat by beat"),
                           symbol: "waveform.path.ecg", target: .tab(.fullDayChart)),
                     Entry(title: String(localized: "ECG"), subtitle: String(localized: "Saved readings"),
                           symbol: "heart.text.square", target: .more(.ecg))]
        if rhythmAgeEnabled {
            heart.append(Entry(title: String(localized: "Heart rhythm"), subtitle: String(localized: "Beat to beat"),
                               symbol: "waveform.path", target: .more(.rhythm), lab: true))
        }
        var body = [Entry(title: String(localized: "Weight"), subtitle: String(localized: "Weigh-ins and trend"),
                          symbol: "scalemass", target: .tab(.weight)),
                    Entry(title: String(localized: "Body"), subtitle: String(localized: "Measurements and composition"),
                          symbol: "figure.stand", target: .more(.body)),
                    Entry(title: String(localized: "Health records"), subtitle: String(localized: "Blood tests, blood pressure"),
                          symbol: "testtube.2", target: .more(.labBook))]
        if cycleEnabled {
            body.append(Entry(title: String(localized: "Cycle"), subtitle: String(localized: "Phase, period and your nights"),
                              symbol: "drop.circle", target: .forge(.cycle)))
        }
        let mind = [Entry(title: String(localized: "Stress"), subtitle: String(localized: "Through the day"),
                          symbol: "bolt.heart", target: .tab(.stress)),
                    Entry(title: String(localized: "Breathe"), subtitle: String(localized: "Guided breathing"),
                          symbol: "wind", target: .more(.breathe)),
                    Entry(title: String(localized: "What works"), subtitle: String(localized: "What helps you, what hurts you"),
                          symbol: "lightbulb", target: .more(.insightsHub))]
        var long = [Entry(title: String(localized: "Trends"), subtitle: String(localized: "Charge, Effort and Rest over months"),
                          symbol: "chart.line.uptrend.xyaxis", target: .tab(.trends)),
                    Entry(title: String(localized: "Weekly report"), subtitle: String(localized: "Your week read back"),
                          symbol: "calendar", target: .forge(.weeklyReport)),
                    Entry(title: String(localized: "All metrics"), subtitle: String(localized: "Every measure, compare freely"),
                          symbol: "square.grid.2x2", target: .tab(.metricExplorer))]
        if healthspanEnabled {
            long.insert(Entry(title: "AgeLess", subtitle: String(localized: "Your health age"),
                              symbol: "hourglass", target: .forge(.ageless)), at: 0)
        }
        if rhythmAgeEnabled {
            long.append(Entry(title: String(localized: "Daily rhythm"), subtitle: String(localized: "Your rhythm age"),
                              symbol: "sun.and.horizon", target: .more(.rhythmAge), lab: true))
        }
        return [(String(localized: "Heart"), heart), (String(localized: "Body"), body),
                (String(localized: "Mind"), mind), (String(localized: "Over time"), long)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForgeSectionTitle(title: "Everything in Health")
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.title).font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForgeGroup {
                        ForEach(Array(group.entries.enumerated()), id: \.element.id) { i, e in
                            if i > 0 { ForgeRowDivider() }
                            row(e)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func row(_ e: Entry) -> some View {
        let label = ForgeRow(systemImage: e.symbol, tint: ForgeColor.charge, title: e.title,
                             subtitle: e.lab ? String(localized: "From the Lab · \(e.subtitle)") : e.subtitle,
                             compact: true, plainMark: true)
        switch e.target {
        case .forge(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .tab(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .more(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        }
    }
}
#endif
