#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

/// Navigation prototype (feature/nav-prototype): the daily body and mind measures straight on the Health tab, two
/// to a row, instead of two taps deep behind the "Areas" tiles. Each tile opens the page its measure already has.
struct ForgeHealthEverydayTiles: View {
    @WatchedRepository(.refresh) private var repo: Repository
    @State private var weight: [(day: String, value: Double)] = []
    @State private var stress: [(day: String, value: Double)] = []
    @State private var mood: [(day: String, value: Double)] = []
    /// The first read has finished: until then the tiles show the loading treatment, not a dash (`LoadPhase`). A
    /// refresh keeps the figures on screen while it reads.
    @State private var read = false
    /// Not read here: it redraws the tiles when the wearer changes their units.
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForgeSectionTitle(title: "Body and mind")
            HStack(alignment: .top, spacing: 12) {
                NavigationLink(value: TabRoute.weight) {
                    ForgeMetricTile(label: String(localized: "Weight"), value: weightText, unit: massUnit,
                                    trend: weight.suffix(30).map(\.value), tint: ForgeColor.line("weight", on: .health),
                                    note: weight.last.map { Self.dayNote($0.day) }, loading: !read)
                }
                .buttonStyle(LiquidPressStyle())
                NavigationLink(value: TabRoute.stress) {
                    ForgeMetricTile(label: String(localized: "Stress"), value: stress.last.map { Self.oneDecimal($0.value) },
                                    unit: "/3", trend: stress.suffix(30).map(\.value), tint: ForgeColor.line("stress", on: .health),
                                    note: stress.last.map { Self.dayNote($0.day) }, loading: !read)
                }
                .buttonStyle(LiquidPressStyle())
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 12) {
                NavigationLink(value: TabRoute.metricSourced(key: "mood", source: "noop-mood")) {
                    ForgeMetricTile(label: String(localized: "Mood"), value: mood.last.map { Self.oneDecimal($0.value) },
                                    unit: "/5", trend: mood.suffix(30).map(\.value), tint: ForgeColor.line("mood", on: .health),
                                    note: mood.last.map { Self.dayNote($0.day) } ?? (read ? String(localized: "Log it with +") : nil),
                                    loading: !read)
                }
                .buttonStyle(LiquidPressStyle())
                NavigationLink(value: MoreDestination.breathe) { breatheTile }
                    .buttonStyle(LiquidPressStyle())
            }
            // The invitation takes its neighbour's height, whatever the type size.
            .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: repo.refreshSeq) { await load() }
    }

    /// Breathing has no figure to show, so its tile is an invitation with the length of a session.
    private var breatheTile: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Breathe").font(ForgeFont.text(.footnote, .medium)).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 0)
            Image(systemName: "wind").font(.system(size: 30, weight: .medium)).foregroundStyle(.teal)
                .accessibilityHidden(true)
            Text("One calm minute").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 100, maxHeight: .infinity, alignment: .leading)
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
        guard let d = StoreReader.localDay(fromKey: key) else { return key }
        if Calendar.current.isDateInYesterday(d) { return String(localized: "Yesterday") }
        return d.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }

    /// The three measures are read side by side, and land together.
    private func load() async {
        // The weigh-ins as Today's tile and the Weight page read them: every source, and a typed one wins its day. The
        // typed ones alone hid a newer weigh-in from the scale's app.
        async let weightRead = repo.tileHistory(key: "weight", days: TileMeasures.windowDays(forKey: "weight"))
        async let stressRead = repo.exploreSeries(key: "stress", source: Repository.whoopSource, days: 60)
        async let moodRead = repo.exploreSeries(key: "mood", source: "noop-mood", days: 60)
        let nextWeight = await weightRead.points.map { (day: $0.day, value: $0.value) }
        let nextStress = await stressRead, nextMood = await moodRead
        guard !Task.isCancelled else { return }
        weight = nextWeight
        stress = nextStress
        mood = nextMood
        read = true
    }
}

#endif
