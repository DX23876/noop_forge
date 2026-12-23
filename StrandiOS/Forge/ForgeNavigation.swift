#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

// The navigation round of 2026-12-17 (package F): every function has one home and one page. This file holds the
// pieces every tab shares: the header's buttons, the "All in <tab>" list at the foot of each tab, the quiet
// "From the Lab" note and the few pages the round needed (the vitals against the usual, one strength session).

/// The plus in every tab's header. A closure in the environment never compares equal, so it is wrapped as the
/// coach's opener is, and each pass of the tab shell does not redraw every page that reads it.
struct ForgeLogOpener: Equatable {
    let open: () -> Void
    static func == (lhs: Self, rhs: Self) -> Bool { true }
    func callAsFunction() { open() }
}

extension EnvironmentValues {
    /// Opens the Add entry sheet from a tab's header; set once by the tab shell.
    @Entry var forgeOpenLog: ForgeLogOpener? = nil
}

/// The buttons every tab's header carries (decision 11): search, plus and the coach, the bell on Today only. The
/// gear is `ForgeLargeHeader`'s own and opens the "You" page. One view, so the five headers cannot drift apart.
struct ForgeTabActions: View {
    let tab: ForgeTab
    let page: CoachEntryPage.Kind
    /// The day the page shows, `yyyy-MM-dd`, for the coach.
    var day: String? = nil
    @Environment(\.forgeOpenLog) private var openLog

    var body: some View {
        if tab == .today { ForgeBellButton() }
        ForgeSearchButton()
        if let openLog {
            Button {
                HelpTour.mark(.logEntry, coachAvailable: CoachFeaturePrefs.isEnabled)
                openLog()
            } label: {
                ForgeHeaderIcon(symbol: "plus", prominent: true)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Add entry"))
        }
        ForgeCoachButton(page: page, day: day)
    }
}

// MARK: - All in <tab>

/// One row of a tab's "All in" list: a page by the route its stack already knows, or an action of the tab itself.
struct ForgeAllInEntry: Identifiable {
    enum Target {
        case forge(ForgeRoute)
        case tab(TabRoute)
        case more(MoreDestination)
        case action(() -> Void)
    }
    let title: String
    let subtitle: String
    let symbol: String
    let target: Target
    /// The topic whose colour the symbol takes (`MenuTopic`), written at each entry so a check can read them.
    let topic: MenuTopic
    /// A Lab feature: the row says so before its subtitle.
    var lab = false
    /// A free hue in place of the topic's, where another row of the same list already shows that colour.
    var hue: AppleInspiredColorRole? = nil
    /// English search words for the app's search, which takes every page of these lists (`ForgeSearchView.screens`).
    /// Only on rows the search does not already carry with words of its own.
    var keywords: [String] = []
    var id: String { title }
}

struct ForgeAllInGroup: Identifiable {
    /// Nil for a short list that needs no headings.
    let title: String?
    let entries: [ForgeAllInEntry]
    var id: String { title ?? entries.first?.title ?? "" }
}

/// "All in <tab>" (package F, item 6): everything a tab holds, one tap each, as one quiet list at the foot of its
/// start page. Each tab builds its groups below; this view only draws them, so the five lists look alike.
struct ForgeAllInFooter: View {
    let tab: ForgeTab
    let groups: [ForgeAllInGroup]
    /// Whole titles, one key each, so a language can word "All in" per tab.
    private var title: LocalizedStringKey {
        switch tab {
        case .today: return "All in Today"
        case .training: return "All in Training"
        case .sleep: return "All in Sleep"
        case .health: return "All in Health"
        case .nutrition: return "All in Nutrition"
        }
    }

    var body: some View {
        let shown = groups.filter { !$0.entries.isEmpty }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForgeSectionTitle(title: title)
                ForEach(shown) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        if let title = group.title {
                            Text(title).font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
                                .padding(.horizontal, 4)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForgeGroup {
                            ForEach(Array(group.entries.enumerated()), id: \.element.id) { i, e in
                                if i > 0 { ForgeRowDivider(inset: ForgeRowDivider.menuInset) }
                                row(e)
                            }
                        }
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder private func row(_ e: ForgeAllInEntry) -> some View {
        // Each symbol on the menu tile in its topic's colour (menu colours, 2026-12-18).
        let role = e.hue ?? e.topic.role
        let label = ForgeRow(systemImage: e.symbol, tint: role.color,
                             title: e.title,
                             subtitle: e.lab ? String(localized: "From the Lab · \(e.subtitle)") : e.subtitle,
                             compact: true, menuRole: role)
        switch e.target {
        case .forge(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .tab(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .more(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .action(let run): Button(action: run) { label }.buttonStyle(.plain)
        }
    }
}

/// The groups of each tab's list. Every entry names the page it opens, and no page is listed under two tabs, except
/// goals, which the owner wants under Training as well as on the "You" page (decision 2). Every entry names its
/// topic, and a `hue` where its list already shows the topic's colour: no colour twice in one list, except in
/// Health's, which holds more rows than there are hues (each of its groups keeps its colours apart).
enum ForgeAllIn {
    static func today(openInbox: @escaping () -> Void, arrange: @escaping () -> Void) -> [ForgeAllInGroup] {
        [ForgeAllInGroup(title: nil, entries: [
            ForgeAllInEntry(title: String(localized: "Charge"), subtitle: String(localized: "Why it is where it is"),
                            symbol: "bolt.heart", target: .forge(.charge), topic: .heart, keywords: ["recovery", "charge", "readiness"]),
            ForgeAllInEntry(title: String(localized: "Momentum"), subtitle: String(localized: "What is next"),
                            symbol: "bolt.horizontal", target: .more(.momentum), topic: .goals),
            ForgeAllInEntry(title: String(localized: "Messages"), subtitle: String(localized: "Letters from the coach and app messages"),
                            symbol: "bell", target: .action(openInbox), topic: .coach),
            ForgeAllInEntry(title: String(localized: "Arrange Today"), subtitle: String(localized: "Choose and order the tiles"),
                            symbol: "square.grid.2x2", target: .action(arrange), topic: .device),
        ])]
    }

    static func training(openSettings: @escaping () -> Void) -> [ForgeAllInGroup] {
        [ForgeAllInGroup(title: String(localized: "Train"), entries: [
            ForgeAllInEntry(title: String(localized: "This week's plan"), subtitle: String(localized: "What is planned for each day"),
                            symbol: "calendar", target: .forge(.weekPlan), topic: .training),
            ForgeAllInEntry(title: String(localized: "Routines and exercises"), subtitle: String(localized: "Plans, library and imports"),
                            symbol: "list.bullet.rectangle", target: .more(.training), topic: .training, hue: .brown,
                            keywords: ["routine", "exercise library", "import", "hevy"]),
            ForgeAllInEntry(title: String(localized: "Goals"), subtitle: String(localized: "Week, month and long term"),
                            symbol: "flag", target: .tab(.goals), topic: .goals),
         ]),
         ForgeAllInGroup(title: String(localized: "Understand"), entries: [
            ForgeAllInEntry(title: String(localized: "Workouts"), subtitle: String(localized: "Thirteen weeks at a glance"),
                            symbol: "figure.run", target: .forge(.workouts), topic: .training, hue: .green),
            ForgeAllInEntry(title: String(localized: "Strength"), subtitle: String(localized: "Volume, sessions and muscles"),
                            symbol: "dumbbell", target: .forge(.strength), topic: .training, hue: .indigo),
            ForgeAllInEntry(title: String(localized: "Muscles"), subtitle: String(localized: "Balance, fatigue and strength on a body map"),
                            symbol: "figure.strengthtraining.traditional", target: .forge(.muscles), topic: .body),
            ForgeAllInEntry(title: String(localized: "Endurance"), subtitle: String(localized: "Load, pace and bests"),
                            symbol: "figure.run.circle", target: .tab(.cardio), topic: .heart),
            ForgeAllInEntry(title: String(localized: "Training load"), subtitle: String(localized: "Both lanes against your usual"),
                            symbol: "chart.bar", target: .tab(.trainingLoad), topic: .training, hue: .teal),
            ForgeAllInEntry(title: String(localized: "Fitness and progress"), subtitle: String(localized: "What your training builds"),
                            symbol: "chart.line.uptrend.xyaxis", target: .forge(.fitnessProgress), topic: .training, hue: .purple,
                            keywords: ["fitness test", "walk test", "vo2max", "progress"]),
         ]),
         ForgeAllInGroup(title: String(localized: "Settings"), entries: [
            ForgeAllInEntry(title: TrainingFlagshipText.trainingSettings, subtitle: String(localized: "Sets, rest timers and weights"),
                            symbol: "slider.horizontal.3", target: .action(openSettings), topic: .device),
         ])]
    }

    static func nutrition(openSettings: @escaping () -> Void) -> [ForgeAllInGroup] {
        [ForgeAllInGroup(title: nil, entries: [
            ForgeAllInEntry(title: String(localized: "Energy"), subtitle: String(localized: "Burned and eaten"),
                            symbol: "flame", target: .tab(.energy), topic: .food),
            ForgeAllInEntry(title: String(localized: "Energy plan"), subtitle: String(localized: "Maintenance, deficit and what it takes"),
                            symbol: "target", target: .more(.energyPlan), topic: .goals),
            ForgeAllInEntry(title: String(localized: "Water"), subtitle: String(localized: "Today and the last week"),
                            symbol: "drop", target: .tab(.hydration), topic: .water),
            ForgeAllInEntry(title: String(localized: "Food data"), subtitle: String(localized: "Targets, sources and reminders"),
                            symbol: "slider.horizontal.3", target: .action(openSettings), topic: .device),
        ])]
    }

    static func sleep(addSleep: @escaping () -> Void) -> [ForgeAllInGroup] {
        [ForgeAllInGroup(title: nil, entries: [
            ForgeAllInEntry(title: String(localized: "Alarms"), subtitle: String(localized: "Wake alarm and wind-down"),
                            symbol: "alarm", target: .more(.alarms), topic: .sleep),
            ForgeAllInEntry(title: String(localized: "Add a sleep"), subtitle: String(localized: "A night or a nap the strap missed"),
                            symbol: "plus", target: .action(addSleep), topic: .sleep, hue: .purple),
            ForgeAllInEntry(title: String(localized: "Plan a time zone change"),
                            subtitle: String(localized: "Light and sleep times for a trip"),
                            symbol: "airplane", target: .forge(.jetLag), topic: .sleep, hue: .teal,
                            keywords: ["jet lag", "time zone", "travel", "trip", "flight"]),
        ])]
    }

    /// Health's groups (decisions 8 and 10): heart, body, mind, the long view and what to discover. Lab features
    /// appear only while their switch is on and the strap can feed them.
    static func health(cycle: Bool, ageless: Bool, dailyRhythm: Bool, beatToBeat: Bool = true) -> [ForgeAllInGroup] {
        var heart = [
            ForgeAllInEntry(title: String(localized: "Your vitals"), subtitle: String(localized: "Each vital against your usual"),
                            symbol: "heart", target: .forge(.vitalBands), topic: .heart),
            ForgeAllInEntry(title: String(localized: "Live readings"), subtitle: String(localized: "Heart rate as it happens"),
                            symbol: "waveform.path.ecg", target: .more(.live), topic: .heart, hue: .orange),
            ForgeAllInEntry(title: String(localized: "Heart rate"), subtitle: String(localized: "The whole day, beat by beat"),
                            symbol: "chart.xyaxis.line", target: .tab(.fullDayChart), topic: .heart, hue: .yellow),
            ForgeAllInEntry(title: String(localized: "ECG"), subtitle: String(localized: "Saved readings"),
                            symbol: "heart.text.square", target: .more(.ecg), topic: .heart, hue: .cyan),
        ]
        // The beat-to-beat picture reads a strap's R-R intervals and motion, which a watch never stores.
        if beatToBeat {
            heart.append(ForgeAllInEntry(title: String(localized: "Heart rhythm"), subtitle: String(localized: "Beat to beat, experimental"),
                                         symbol: "waveform.path", target: .more(.rhythm), topic: .heart, hue: .indigo))
        }
        var body = [
            ForgeAllInEntry(title: String(localized: "Weight"), subtitle: String(localized: "Weigh-ins and trend"),
                            symbol: "scalemass", target: .tab(.weight), topic: .body),
            ForgeAllInEntry(title: String(localized: "Body"), subtitle: String(localized: "Measurements and composition"),
                            symbol: "figure.stand", target: .more(.body), topic: .body, hue: .teal),
            ForgeAllInEntry(title: String(localized: "Health records"), subtitle: String(localized: "Blood tests, blood pressure"),
                            symbol: "testtube.2", target: .more(.labBook), topic: .body, hue: .blue),
        ]
        if cycle {
            body.append(ForgeAllInEntry(title: String(localized: "Cycle"), subtitle: String(localized: "Phase, period and your nights"),
                                        symbol: "drop.circle", target: .forge(.cycle), topic: .body, hue: .brown,
                                        keywords: ["cycle awareness", "period"]))
        }
        let mind = [
            ForgeAllInEntry(title: String(localized: "Stress"), subtitle: String(localized: "Through the day"),
                            symbol: "bolt.heart", target: .tab(.stress), topic: .mind),
            ForgeAllInEntry(title: String(localized: "Mood"), subtitle: String(localized: "How your days felt"),
                            symbol: "face.smiling", target: .tab(.metricSourced(key: "mood", source: "noop-mood")), topic: .mind, hue: .green,
                            keywords: ["mood", "feeling"]),
            ForgeAllInEntry(title: String(localized: "Breathe"), subtitle: String(localized: "Guided breathing"),
                            symbol: "wind", target: .more(.breathe), topic: .mind, hue: .indigo),
        ]
        var long = [
            ForgeAllInEntry(title: String(localized: "Trends"), subtitle: String(localized: "Charge, Effort and Rest over months"),
                            symbol: "chart.line.uptrend.xyaxis", target: .tab(.trends), topic: .neutral),
            ForgeAllInEntry(title: String(localized: "Weekly report"), subtitle: String(localized: "Your week read back"),
                            symbol: "calendar", target: .forge(.weeklyReport), topic: .journal,
                            keywords: ["weekly report", "week in review", "recap", "summary"]),
        ]
        if ageless {
            long.insert(ForgeAllInEntry(title: "AgeLess", subtitle: String(localized: "Your health age and fitness age"),
                                        symbol: "hourglass", target: .forge(.ageless), topic: .goals), at: 0)
        }
        if dailyRhythm {
            long.append(ForgeAllInEntry(title: String(localized: "Daily rhythm"), subtitle: String(localized: "Your rhythm age"),
                                        symbol: "sun.and.horizon", target: .more(.rhythmAge), topic: .sleep, lab: true))
        }
        let discover = [
            ForgeAllInEntry(title: String(localized: "What works"), subtitle: String(localized: "What went together with your scores"),
                            symbol: "lightbulb", target: .more(.insightsHub), topic: .coach),
            ForgeAllInEntry(title: String(localized: "All metrics"), subtitle: String(localized: "Every measure and its history"),
                            symbol: "square.grid.2x2", target: .more(.explore), topic: .device),
            ForgeAllInEntry(title: String(localized: "Compare"), subtitle: String(localized: "Measures side by side"),
                            symbol: "arrow.left.arrow.right", target: .more(.compare), topic: .water),
        ]
        return [ForgeAllInGroup(title: String(localized: "Heart"), entries: heart),
                ForgeAllInGroup(title: String(localized: "Body"), entries: body),
                ForgeAllInGroup(title: String(localized: "Mind"), entries: mind),
                ForgeAllInGroup(title: String(localized: "Over time"), entries: long),
                ForgeAllInGroup(title: String(localized: "Discover"), entries: discover)]
    }
}

/// Health's list with the switches it reads. Its own view so a Lab switch flipped elsewhere redraws only this list.
struct ForgeHealthAllIn: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @AppStorage(RhythmAgeFeature.defaultsKey) private var rhythmAgeEnabled = false
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleEnabled = false
    @AppStorage(AppModel.cycleAwarenessHiddenKey) private var cycleHidden = false
    /// Daily rhythm's door, by `RhythmAgeFeature.isShown`: read once per refresh, not on every redraw.
    @State private var dailyRhythm = false

    var body: some View {
        ForgeAllInFooter(tab: .health, groups: ForgeAllIn.health(
            cycle: !cycleHidden && (cycleEnabled || profile.cycleAwarenessApplies),
            ageless: HealthspanFeature.isEnabled,
            dailyRhythm: dailyRhythm, beatToBeat: !repo.activeDeviceIsAppleWatch))
            // empty-card: Health's groups always hold entries
            .task(id: "\(repo.refreshSeq)|\(rhythmAgeEnabled)") {
                dailyRhythm = RhythmAgeFeature.isShown(repo: repo, enabled: rhythmAgeEnabled)
            }
    }
}

/// Today's list. "Messages" asks the bell to open (`presentUpdatesInbox`), so the inbox has one presenter.
struct ForgeTodayAllIn: View {
    @EnvironmentObject private var router: NavRouter

    var body: some View {
        ForgeAllInFooter(tab: .today, groups: ForgeAllIn.today(openInbox: { router.presentUpdatesInbox = true },
                                                               arrange: { router.presentTodayCustomization = true }))
    }
}

/// The inbox as a page, for search (decision 5): the same `UpdatesInboxView` the bell opens, so letters and app
/// messages stay one list. It carries its own header and close button.
struct ForgeInboxPage: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        UpdatesInboxView(onClose: { dismiss() })
            .toolbar(.hidden, for: .navigationBar)
    }
}

/// Sleep's list. "Add a sleep" asks the Sleep tab to open its add sheet (`forgeSleepAddRequest`).
struct ForgeSleepAllIn: View {
    @EnvironmentObject private var router: NavRouter

    var body: some View {
        ForgeAllInFooter(tab: .sleep, groups: ForgeAllIn.sleep(addSleep: { router.presentSleepAdd = true }))
    }
}

// MARK: - From the Lab

/// A quiet line under a value that a Lab switch changes on an ordinary page (decision 13): which switch, and the
/// way to it. It never explains the method; the Lab page does that beside the switch.
struct ForgeLabNote: View {
    /// The switch's name as the Lab page lists it.
    let feature: String

    var body: some View {
        NavigationLink(value: MoreDestination.settingsPage(.lab)) {
            HStack(spacing: 6) {
                Image(systemName: "flask").font(.system(.caption2, weight: .semibold)).accessibilityHidden(true)
                Text("From the Lab: \(feature)").font(ForgeFont.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(.caption2, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(ForgeColor.secondary)
            .padding(.horizontal, 4)
            .frame(minHeight: 32)
            .tapArea(6)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens the Lab, where this can be switched off."))
    }
}

/// Effort's note while "Strength in Effort" is on. Its own view, so the Effort page reads no Lab switch itself.
struct ForgeEffortLabNote: View {
    @AppStorage(PuffinExperiment.effortStrengthBonusKey) private var on = false
    var body: some View { if on { ForgeLabNote(feature: String(localized: "Strength in Effort")) } }
}

/// The vitals' note while a WHOOP 4.0's blood oxygen comes from the Lab switch, and only on a 4.0, the one strap
/// the switch acts on.
struct ForgeSpo2LabNote: View {
    @AppStorage(PuffinExperiment.whoop4Spo2CandidateKey) private var on = false
    var body: some View {
        if on, WhoopModel.persisted.deviceFamily == .whoop4 {
            ForgeLabNote(feature: String(localized: "Blood oxygen on a WHOOP 4.0"))
        }
    }
}

/// Training's note while the training-based VO₂max is on.
struct ForgeVO2LabNote: View {
    @AppStorage(PuffinExperiment.exerciseVO2maxKey) private var on = false
    var body: some View { if on { ForgeLabNote(feature: String(localized: "Training-based VO₂max")) } }
}

// MARK: - Pages

/// Each vital on its own band against the wearer's usual: what the "Heart and vitals" area page showed above its
/// tiles, now the one page behind "Your vitals" (the area pages are gone, decision 8). Reads the shared vitals
/// snapshot, so a dot inside the band here is a tile that says "In your range" on the Health tab.
struct ForgeVitalBandsPage: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var engine: IntelligenceEngine
    @ObservedObject private var vitals = ForgeVitalsReadout.shared
    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForgeDetailHeader(overline: nil, title: String(localized: "Your vitals"), scrolledPast: $scrolledPast,
                                  picture: PagePicture(symbol: "heart.fill", accent: "waveform.path.ecg", tint: StrandPalette.liquidHeart))
                ForgeVitalBandsSection(snapshot: vitals.snapshot, recalculating: ForgeVitalsReadout.isRecalculating(engine))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .health))
        .forgeDetailBar(title: String(localized: "Your vitals"), showsTitle: scrolledPast)
        .task(id: vitals.key(repo: repo, now: Date())) { await vitals.resolve(repo: repo) }
    }
}

/// One logged strength session, opened from the Strength page's recent list: its own analysis, not the old
/// strength overview (package F, item 3). Matches the strap's workout row by the same overlap rule the
/// Strength page uses, so the heart rate joins in when the strap covered the window.
struct ForgeStrengthSessionHost: View {
    let workoutId: String
    @EnvironmentObject private var repo: Repository
    @StateObject private var model = StrengthModel()
    @State private var looked = false

    var body: some View {
        Group {
            if let summary = model.summaries.first(where: { $0.workoutId == workoutId }),
               let breakdown = model.breakdown(for: workoutId) {
                StrengthSessionDetailView(breakdown: breakdown, matchedRow: model.matchedRow(for: summary),
                                          source: model.source(for: workoutId), embedded: true)
            } else if looked {
                Text("This session is no longer stored.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForgePageLoading(cards: 3).padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .background(ForgeBackground(tab: .training))
        .task {
            await model.load(repo: repo)
            looked = true
        }
    }
}

// MARK: - Plus › Sleep

extension View {
    /// The Sleep tab opens its own "Add a sleep" sheet when Plus › Sleep or the tab's list asks for it, so the
    /// old sleep page is no longer the way to add one.
    func forgeSleepAddRequest(_ editor: SleepNightEditor) -> some View {
        modifier(ForgeSleepAddRequest(editor: editor))
    }
}

private struct ForgeSleepAddRequest: ViewModifier {
    @ObservedObject var editor: SleepNightEditor
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var router: NavRouter

    func body(content: Content) -> some View {
        content
            .onChange(of: router.presentSleepAdd) { _, asked in if asked { consume() } }
            // The tab may be drawn for the first time by the very request that selects it.
            .onAppear { if router.presentSleepAdd { consume() } }
    }

    private func consume() {
        router.presentSleepAdd = false
        let anchor = Date()
        let day = Repository.localDayKey(anchor)
        let hasMain = repo.sleeps.contains {
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval($0.endTs))) == day
        }
        editor.startAdding(dayStart: anchor, hasMainSleep: hasMain)
    }
}
#endif

#if os(iOS)
// MARK: - Tab and page across a restart

/// The open tab and each tab's pushed pages, kept in the scene's storage so they survive the system ending the app in
/// the background (item 8 of the navigation round; Android keeps both the same way, with `rememberSaveable`). Only
/// pages whose routes are `Codable` (`TabRoute`, `ForgeRoute`, `MoreDestination`) are kept, and a stack is kept only
/// up to the page before the first route marked `NotKeptAcrossLaunch` (figures of the moment, an add sheet).
enum ForgeShellMemory {
    /// The tabs whose stacks are kept: the five tab tags. Tag 4 is the "You" sheet's stack, which opens closed.
    static let keptTabs = [0, 1, 2, 3, 5]

    static func encode(_ paths: [NavigationPath]) -> Data {
        var kept: [String: NavigationPath.CodableRepresentation] = [:]
        for tab in keptTabs where paths.indices.contains(tab) && !paths[tab].isEmpty {
            if let codable = keptPart(of: paths[tab]) { kept[String(tab)] = codable }
        }
        return (try? JSONEncoder().encode(kept)) ?? Data()
    }

    /// The longest part of `path` from its root that encodes: pages are taken off the top until none of the rest
    /// refuses, so the stack ends just before its first `NotKeptAcrossLaunch` route. Nil when not even the first
    /// page can be kept.
    static func keptPart(of path: NavigationPath) -> NavigationPath.CodableRepresentation? {
        var part = path
        let encoder = JSONEncoder()
        while !part.isEmpty {
            if let codable = part.codable, (try? encoder.encode(codable)) != nil { return codable }
            part.removeLast()
        }
        return nil
    }

    /// The stored stacks laid over `paths`; a stack that no longer decodes (a route renamed since) stays at its root.
    static func decode(_ data: Data, into paths: [NavigationPath]) -> [NavigationPath] {
        guard !data.isEmpty,
              let kept = try? JSONDecoder().decode([String: NavigationPath.CodableRepresentation].self, from: data)
        else { return paths }
        var out = paths
        for (key, codable) in kept {
            guard let tab = Int(key), keptTabs.contains(tab), out.indices.contains(tab) else { continue }
            out[tab] = NavigationPath(codable)
        }
        return out
    }
}
#endif
