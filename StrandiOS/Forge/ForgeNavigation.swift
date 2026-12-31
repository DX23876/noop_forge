#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

// The navigation round of 2026-12-17 (package F): every function has one home and one page. This file holds the
// pieces every tab shares: the plus' opener, the "All in <tab>" list at the foot of each tab, the quiet
// "Experiment" note and the few pages the round needed (the vitals against the usual, one strength session).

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

// MARK: - All in <tab>

/// One row of a tab's "All in" list: a page by the route its stack already knows, or an action of the tab itself.
struct ForgeAllInEntry: Identifiable {
    enum Target {
        case forge(ForgeRoute)
        case tab(TabRoute)
        case more(MoreDestination)
        /// Something the app does rather than a page, by the way the help knows (`NavRouter.open(help:)`).
        case help(HelpTarget)
        case action(() -> Void)
    }
    let title: String
    let subtitle: String
    let symbol: String
    let target: Target
    /// The topic whose colour the symbol takes.
    let topic: MenuTopic
    /// A Lab feature: the row says so before its subtitle.
    var lab = false
    /// A free hue in place of the topic's, where another row of the same list already shows that colour.
    var hue: AppleInspiredColorRole? = nil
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
        if groups.contains(where: { !$0.entries.isEmpty }) {
            VStack(alignment: .leading, spacing: 12) {
                ForgeSectionTitle(title: title)
                ForgeAllInGroups(groups: groups)
            }
            .padding(.top, 8)
        }
    }
}

/// The groups of a list, each a card of rows under its heading: the foot of a tab, "History and comparison", "Data".
struct ForgeAllInGroups: View {
    let groups: [ForgeAllInGroup]
    @EnvironmentObject private var router: NavRouter

    var body: some View {
        ForEach(groups.filter { !$0.entries.isEmpty }) { group in
            VStack(alignment: .leading, spacing: 8) {
                if let title = group.title {
                    Text(title).font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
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

    @ViewBuilder private func row(_ e: ForgeAllInEntry) -> some View {
        // Each symbol on the menu tile in its topic's colour (menu colours, 2026-12-18).
        let role = e.hue ?? e.topic.role
        let label = ForgeRow(systemImage: e.symbol, tint: role.color,
                             title: e.title,
                             subtitle: e.lab ? String(localized: "Experiment · \(e.subtitle)") : e.subtitle,
                             compact: true, menuRole: role)
        switch e.target {
        case .forge(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .tab(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .more(let r): NavigationLink(value: r) { label }.buttonStyle(.plain)
        case .help(let target): Button { router.open(help: target) } label: { label }.buttonStyle(.plain)
        case .action(let run): Button(action: run) { label }.buttonStyle(.plain)
        }
    }
}

/// What the iPhone adds to the shared page table (`AppPages`): each page's symbol and the route that opens it. A page
/// added to the table does not compile here until it has both.
extension AppPages.ID {
    var symbol: String {
        switch self {
        case .charge: return "bolt.heart"
        case .momentum: return "bolt.horizontal"
        case .messages: return "bell"
        case .arrangeToday, .allMetrics: return "square.grid.2x2"
        case .trainingStudio: return "wand.and.stars"
        case .race: return "flag.checkered"
        case .exercises: return "figure.strengthtraining.functional"
        case .weekPlan, .weeklyReport: return "calendar"
        case .routines, .whatNoopReads: return "list.bullet.rectangle"
        case .goals: return "flag"
        case .workouts, .intervalsICU: return "figure.run"
        case .strength: return "dumbbell"
        case .muscles: return "figure.strengthtraining.traditional"
        case .endurance: return "figure.run.circle"
        case .trainingLoad: return "chart.bar"
        case .fitness, .trends: return "chart.line.uptrend.xyaxis"
        case .trainingSettings, .foodData: return "slider.horizontal.3"
        case .energyDay: return "flame"
        case .energyPlan: return "target"
        case .water: return "drop"
        case .alarms: return "alarm"
        case .addSleep: return "plus"
        case .jetLag: return "airplane"
        case .vitals: return "heart"
        case .live: return "waveform.path.ecg"
        case .heartDay: return "chart.xyaxis.line"
        case .ecg, .appleHealth: return "heart.text.square"
        case .heartRhythm: return "waveform.path"
        case .weight: return "scalemass"
        case .body: return "figure.stand"
        case .healthRecords: return "testtube.2"
        case .cycle: return "drop.circle"
        case .stress: return "bolt.heart"
        case .mood: return "face.smiling"
        case .breathe: return "wind"
        case .ageless: return "hourglass"
        case .dailyRhythm: return "sun.and.horizon"
        case .whatWorks: return "lightbulb"
        case .compare: return "arrow.left.arrow.right"
        case .food: return "fork.knife"
        case .journal: return "book.closed"
        case .coach: return "bubble.left.and.text.bubble.right"
        case .scoringModel: return "brain.head.profile"
        case .valuesBySource: return "square.stack.3d.up"
        case .dataSources: return "tray.and.arrow.down"
        case .devices, .strap: return "sensor.tag.radiowaves.forward"
        case .powerSaving: return "battery.25percent"
        case .backup: return "externaldrive"
        case .automations: return "bolt"
        case .selfHostedPush: return "arrow.up.forward.app"
        case .testCentre: return "stethoscope"
        case .miBand: return "figure.walk.motion"
        case .siri: return "mic"
        case .history: return "chart.xyaxis.line"
        case .achievements: return "medal"
        case .data: return "externaldrive"
        case .learned: return "lightbulb"
        case .help: return "questionmark.circle"
        case .sourceChoice: return "arrow.triangle.branch"
        case .exportAll: return "square.and.arrow.up"
        case .shortcutsExport: return "square.stack.3d.forward.dottedline"
        case .storage: return "chart.pie"
        case .deleteAll: return "trash"
        case .yourData: return "hand.raised"
        case .startWorkout: return "play"
        case .status: return "bandage"
        case .addDevice: return "plus.circle"
        case .extras: return "square.stack.3d.up.badge.automatic"
        case .programmes: return "figure.flexibility"
        case .movementCheck: return "ruler"
        case .daySession: return "figure.run"
        case .runWalk: return "figure.walk"
        case .planPause: return "pause.circle"
        case .speed: return "stopwatch"
        case .heat: return "thermometer.sun"
        case .strengthTest: return "scalemass"
        case .ways: return "map"
        case .planRoute: return "point.topleft.down.to.point.bottomright.curvepath"
        case .privatePlaces: return "eye.slash"
        case .newRoutes: return "point.topleft.down.to.point.bottomright.curvepath"
        case .yearInSport: return "sparkles.rectangle.stack"
        case .mealPlan: return "menucard"
        case .shoppingList: return "cart"
        case .labReport: return "doc.text.viewfinder"
        case .sober: return "leaf"
        case .medication: return "pills"
        case .ageSliders: return "slider.horizontal.below.rectangle"
        case .strapHelp: return "checklist"
        case .forgecore: return "circle.dotted.circle"
        case .bodyScan: return "figure.arms.open"
        case .recordDay: return "flag.checkered"
        case .skillLadders: return "stairs"
        case .repCounter: return "plus.circle"
        }
    }

    /// Nil for an action, which its tab hands over (`ForgeAllIn.groups`).
    var target: ForgeSearchView.Target? {
        if let opens { return .help(opens) }
        switch self {
        case .charge: return .forge(.charge)
        case .momentum: return .more(.momentum)
        case .messages: return .forge(.inbox)
        case .trainingStudio: return .forge(.trainingStudio)
        case .race: return .forge(.race)
        case .exercises: return .forge(.exercises)
        case .weekPlan: return .forge(.weekPlan)
        case .routines: return .more(.training)
        case .goals: return .tab(.goals)
        case .workouts: return .forge(.workouts)
        case .strength: return .forge(.strength)
        case .muscles: return .forge(.muscles)
        case .endurance: return .tab(.cardio)
        case .trainingLoad: return .tab(.trainingLoad)
        case .fitness: return .forge(.fitnessProgress)
        case .energyDay: return .tab(.energy)
        case .energyPlan: return .more(.energyPlan)
        case .water: return .tab(.hydration)
        case .alarms: return .more(.alarms)
        case .jetLag: return .forge(.jetLag)
        case .vitals: return .forge(.vitalBands)
        case .live: return .more(.live)
        case .heartDay: return .tab(.fullDayChart)
        case .ecg: return .more(.ecg)
        case .heartRhythm: return .more(.rhythm)
        case .weight: return .tab(.weight)
        case .body: return .more(.body)
        case .healthRecords: return .more(.labBook)
        case .cycle: return .forge(.cycle)
        case .stress: return .tab(.stress)
        case .mood: return .tab(.metricSourced(key: "mood", source: "noop-mood"))
        case .breathe: return .more(.breathe)
        case .ageless: return .forge(.ageless)
        case .trends: return .tab(.trends)
        case .weeklyReport: return .forge(.weeklyReport)
        case .dailyRhythm: return .more(.rhythmAge)
        case .whatWorks: return .more(.insightsHub)
        case .allMetrics: return .more(.explore)
        case .compare: return .more(.compare)
        case .food: return .forge(.food)
        case .journal: return .more(.insights)
        case .coach: return .more(.coach)
        case .scoringModel: return .more(.intelligence)
        case .valuesBySource: return .more(.fusedRecord)
        case .devices: return .more(.devices)
        case .dataSources: return .more(.dataSources)
        case .strap: return .more(.settingsPage(.strap))
        case .powerSaving: return .more(.settingsPage(.batteryRecording))
        case .backup: return .more(.backupSync)
        case .automations: return .more(.automations)
        case .intervalsICU: return .more(.intervalsICU)
        case .selfHostedPush: return .more(.selfHostedPush)
        case .testCentre: return .more(.testCentre)
        case .whatNoopReads: return .more(.noopLimitations)
        case .appleHealth: return .more(.appleHealth)
        case .miBand: return .more(.miBand)
        case .siri: return .more(.siriShortcuts)
        case .history: return .forge(.history)
        case .data: return .forge(.data)
        case .achievements: return .forge(.achievements)
        case .learned: return .forge(.learned)
        case .help: return .more(.settingsPage(.help))
        case .sourceChoice: return .forge(.sourceChoice)
        case .exportAll: return .forge(.exportAll)
        case .shortcutsExport: return .more(.shortcutsExport)
        case .storage: return .forge(.storage)
        case .deleteAll: return .forge(.deleteAll)
        case .yourData: return .forge(.yourData)
        case .extras: return .forge(.extras)
        case .programmes: return .forge(.programmes)
        case .movementCheck: return .forge(.movementCheck)
        case .daySession: return .forge(.daySession)
        case .runWalk: return .forge(.runWalk)
        case .planPause: return .forge(.planPause)
        case .speed: return .forge(.speed)
        case .heat: return .forge(.heat)
        case .strengthTest: return .forge(.strengthTest)
        case .ways: return .forge(.ways)
        case .planRoute: return .forge(.planRoute)
        case .privatePlaces: return .forge(.privatePlaces)
        case .newRoutes: return .forge(.newRoutes)
        case .yearInSport: return .forge(.yearInSport)
        case .mealPlan: return .forge(.mealPlan)
        case .shoppingList: return .forge(.shoppingList)
        case .labReport: return .forge(.labReport)
        case .sober: return .forge(.sober)
        case .medication: return .forge(.medication)
        case .ageSliders: return .forge(.ageSliders)
        case .forgecore: return .forge(.forgecore)
        case .bodyScan: return .forge(.bodyScan)
        case .recordDay: return .forge(.recordDay)
        case .skillLadders: return .forge(.skillLadders)
        case .repCounter: return .forge(.repCounter)
        case .strapHelp: return .forge(.strapHelp)
        // Things to do: `opens` has answered already, or the tab hands the action over.
        case .arrangeToday, .trainingSettings, .foodData, .addSleep, .startWorkout, .status, .addDevice: return nil
        }
    }
}

/// What a page needs to stand in the tab bar (`AppTabs.offered`).
extension AppPages.ID {
    var tabTitle: LocalizedStringKey {
        switch self {
        case .trends: return "Trends"
        case .coach: return "Coach"
        case .goals: return "Goals"
        case .journal: return "Journal"
        case .weight: return "Weight"
        default: return "Nutrition"
        }
    }

    /// The area whose colour the page takes as a tab.
    var forgeTab: ForgeTab {
        switch self {
        case .trends, .weight: return .health
        case .coach, .goals, .journal: return .today
        default: return .nutrition
        }
    }
}

/// A tab's "All in" list: the rows both phones share (`AppPages.list`), with this phone's symbols and routes.
enum ForgeAllIn {
    /// `actions` are the rows the tab itself carries out: its sheets, and a page it presents in its own way.
    /// `without` are the pages the tab opens higher up; a single group left needs no heading of its own.
    static func groups(_ tab: AppPages.Tab, _ switches: AppPages.Switches = AppPages.Switches(),
                       actions: [AppPages.ID: () -> Void] = [:], without: Set<AppPages.ID> = []) -> [ForgeAllInGroup] {
        let lists = AppPages.list(tab, switches).filter { $0.rows.contains { !without.contains($0.id) } }
        return lists.map { group in
            ForgeAllInGroup(title: lists.count > 1 ? group.title : nil, entries: group.rows.compactMap { row in
                guard !without.contains(row.id) else { return nil }
                let target: ForgeAllInEntry.Target
                if let action = actions[row.id] {
                    target = .action(action)
                } else if let page = row.id.target {
                    target = page.entry
                } else {
                    return nil
                }
                return ForgeAllInEntry(title: AppPages.title(row.id), subtitle: row.subtitle, symbol: row.id.symbol, target: target,
                                       topic: MenuTopic(rawValue: row.topic.rawValue) ?? .neutral, lab: row.lab,
                                       hue: row.hue.flatMap { AppleInspiredColorRole(rawValue: $0.rawValue) })
            })
        }
    }
}

/// Health's list with the switches it reads. Its own view so a Lab switch flipped elsewhere redraws only this list.
struct ForgeHealthAllIn: View {
    var without: Set<AppPages.ID> = []
    @WatchedRepository(.refresh) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @AppStorage(RhythmAgeFeature.defaultsKey) private var rhythmAgeEnabled = false
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleEnabled = false
    @AppStorage(AppModel.cycleAwarenessHiddenKey) private var cycleHidden = false
    var extras = ExtraSwitches()
    /// Daily rhythm's door, by `RhythmAgeFeature.isShown`: read once per refresh, not on every redraw.
    @State private var dailyRhythm = false

    var body: some View {
        ForgeAllInFooter(tab: .health, groups: ForgeAllIn.groups(.health, AppPages.Switches(
            cycle: !cycleHidden && (cycleEnabled || profile.cycleAwarenessApplies),
            ageless: HealthspanFeature.isEnabled,
            dailyRhythm: dailyRhythm, beatToBeat: !repo.activeDeviceIsAppleWatch, sober: extras.sober, medication: extras.medication),
            without: without))
            // empty-card: Health's groups always hold entries
            .task(id: "\(repo.refreshSeq)|\(rhythmAgeEnabled)") {
                dailyRhythm = RhythmAgeFeature.isShown(repo: repo, enabled: rhythmAgeEnabled)
            }
    }
}

/// Today's list. "Messages" asks the bell to open (`presentUpdatesInbox`), so the inbox has one presenter.
struct ForgeTodayAllIn: View {
    @EnvironmentObject private var router: NavRouter
    private var extras = ExtraSwitches()

    var body: some View {
        ForgeAllInFooter(tab: .today, groups: ForgeAllIn.groups(.today, AppPages.Switches(forgecore: extras.forgecore),
                                                                    actions: [.messages: { router.presentUpdatesInbox = true }]))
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
        ForgeAllInFooter(tab: .sleep, groups: ForgeAllIn.groups(.sleep, actions: [.addSleep: { router.presentSleepAdd = true }]))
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
                Text("Experiment: \(feature)").font(ForgeFont.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(.caption2, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(ForgeColor.secondary)
            .frame(minHeight: 32)
            .tapArea(6)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens Experiments, where this can be switched off."))
    }
}

/// Effort's note while "Strength in Effort" is on. Its own view, so the Effort page reads no Lab switch itself.
struct ForgeEffortLabNote: View {
    @AppStorage(PuffinExperiment.effortStrengthBonusKey) private var on = true
    var body: some View { if on { ForgeLabNote(feature: String(localized: "Strength in Effort")) } }
}

/// The vitals' note while a WHOOP 4.0's blood oxygen comes from the Lab switch, and only on a 4.0, the one strap
/// the switch acts on. The page shows it only beside such a value.
struct ForgeSpo2LabNote: View {
    @AppStorage(PuffinExperiment.whoop4Spo2CandidateKey) private var on = true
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
                ForgeDetailHeader(overline: nil, title: String(localized: "Your vitals"), scrolledPast: $scrolledPast)
                ForgeVitalBandsSection(snapshot: vitals.snapshot, recalculating: ForgeVitalsReadout.isRecalculating(engine))
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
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
/// pages whose routes are `Codable` (the types `decode` lists) are kept, and a stack is kept only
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
            out[tab] = RestoredPath.path(codable, of: [TabRoute.self, ForgeRoute.self, MoreDestination.self, SettingsPage.self])
        }
        return out
    }
}
#endif
