#if os(iOS)
import SwiftUI
import StrandDesign

/// The redesign's one search (prototype board "Search"): metrics, screens and settings in one list, with
/// the last searches kept on this iPhone. Metrics come from `MetricCatalog`, settings from
/// `SettingsSearchCatalog`; the screen index below is the redesign's own map of where things live.
struct ForgeSearchView: View {
    @EnvironmentObject private var repo: Repository
    @State private var query = ""
    @AppStorage("forge.search.recent") private var recentRaw = ""
    @FocusState private var focused: Bool
    @State private var scrolledPast = false
    @AppStorage(RhythmAgeFeature.defaultsKey) private var rhythmAgeEnabled = false
    /// Daily rhythm is found only while its Lab switch is on and the strap can feed it (`RhythmAgeFeature.isShown`).
    @State private var dailyRhythmShown = false
    @EnvironmentObject private var profile: ProfileStore
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleEnabled = false
    @AppStorage(AppModel.cycleAwarenessHiddenKey) private var cycleHidden = false
    /// The cycle page is found where Health's list shows it (`ForgeHealthAllIn`).
    private var cycleShown: Bool { !cycleHidden && (cycleEnabled || profile.cycleAwarenessApplies) }

    /// Where a screen result goes. Each case pushes the value its stack already knows.
    enum Target: Hashable {
        case forge(ForgeRoute)
        case tab(TabRoute)
        case more(MoreDestination)

        /// The page an "All in" row opens; nil for an action.
        init?(_ entry: ForgeAllInEntry.Target) {
            switch entry {
            case .forge(let r): self = .forge(r)
            case .tab(let r): self = .tab(r)
            case .more(let r): self = .more(r)
            case .action: return nil
            }
        }
    }

    struct Screen: Identifiable {
        let title: String
        let place: String
        let symbol: String
        let target: Target
        let keywords: [String]
        var id: String { title }
    }

    /// Every screen the redesign reaches, by the words a person would type. Titles are the screens' own.
    /// The rows below carry search words of their own. Every other page of the tabs' "All in" lists is added from those
    /// lists, so a page that is given a home there is found here without a second entry.
    static func screens(dailyRhythm: Bool = false, cycle: Bool = false) -> [Screen] {
        let training = String(localized: "Training"), health = String(localized: "Health"), profile = String(localized: "Profile")
        let today = String(localized: "Today"), nutrition = String(localized: "Nutrition"), lab = String(localized: "Lab")
        let strap = String(localized: "Strap")
        var all = [
            Screen(title: String(localized: "Workouts"), place: training, symbol: "figure.run", target: .forge(.workouts), keywords: ["sessions", "history", "activity"]),
            Screen(title: String(localized: "Strength"), place: training, symbol: "dumbbell.fill", target: .forge(.strength),
                   keywords: ["lifting", "gym", "volume", "routine", "records", "sessions", "muscle load", "strength analysis"]),
            Screen(title: String(localized: "Muscles"), place: training, symbol: "figure.strengthtraining.traditional", target: .forge(.muscles), keywords: ["body map", "fatigue", "balance", "soreness"]),
            Screen(title: String(localized: "This week's plan"), place: training, symbol: "calendar", target: .forge(.weekPlan), keywords: ["plan", "schedule", "week"]),
            Screen(title: String(localized: "Goals"), place: training, symbol: "flag.fill", target: .tab(.goals), keywords: ["target", "milestone"]),
            Screen(title: String(localized: "Endurance"), place: training, symbol: "figure.run", target: .tab(.cardio), keywords: ["cardio", "running", "pace", "ride"]),
            Screen(title: String(localized: "Training load"), place: training, symbol: "chart.bar.fill", target: .tab(.trainingLoad), keywords: ["load", "injury", "acute"]),
            Screen(title: String(localized: "Live heart rate"), place: training, symbol: "heart.fill", target: .more(.live), keywords: ["live", "zones", "bpm"]),
            Screen(title: String(localized: "Breathe"), place: health, symbol: "wind", target: .more(.breathe), keywords: ["breathing", "calm", "relax"]),
            Screen(title: String(localized: "Stress"), place: health, symbol: "waveform.path.ecg", target: .tab(.stress), keywords: ["tension", "calm"]),
            Screen(title: String(localized: "ECG"), place: health, symbol: "waveform.path.ecg.rectangle", target: .more(.ecg), keywords: ["ekg", "rhythm", "heart"]),
            Screen(title: String(localized: "Body"), place: health, symbol: "figure.arms.open", target: .more(.body), keywords: ["photos", "waist", "measurements", "blood pressure"]),
            Screen(title: String(localized: "Weight"), place: health, symbol: "scalemass.fill", target: .tab(.weight), keywords: ["weigh-in", "kg", "scale"]),
            Screen(title: String(localized: "Energy"), place: nutrition, symbol: "flame.fill", target: .tab(.energy), keywords: ["calories", "kcal", "food", "eaten"]),
            Screen(title: String(localized: "Energy plan"), place: nutrition, symbol: "target", target: .more(.energyPlan),
                   keywords: ["maintenance", "deficit", "diet", "tdee", "surplus"]),
            Screen(title: String(localized: "Water"), place: nutrition, symbol: "drop.fill", target: .tab(.hydration), keywords: ["hydration", "drink"]),
            Screen(title: String(localized: "Health records"), place: health, symbol: "testtube.2", target: .more(.labBook),
                   keywords: ["lab book", "biomarkers", "blood tests", "blood pressure", "cholesterol", "imaging", "appointment"]),
            Screen(title: String(localized: "What works"), place: health, symbol: "wand.and.sparkles", target: .more(.insightsHub),
                   keywords: ["insights", "habits", "alcohol", "patterns", "effects"]),
            Screen(title: String(localized: "Journal"), place: profile, symbol: "book.closed.fill", target: .more(.insights),
                   keywords: ["log", "behaviour", "experiment", "caffeine", "alcohol", "supplement", "medication", "mood", "habit"]),
            Screen(title: String(localized: "Momentum"), place: today, symbol: "bolt.horizontal", target: .more(.momentum), keywords: ["priority", "what matters", "levers"]),
            Screen(title: String(localized: "Your scoring model"), place: profile, symbol: "brain.head.profile", target: .more(.intelligence),
                   keywords: ["how scoring works", "intelligence", "forecast", "tomorrow"]),
            Screen(title: String(localized: "Values by source"), place: profile, symbol: "square.stack.3d.up.fill", target: .more(.fusedRecord),
                   keywords: ["your data, fused", "fused", "sources"]),
            Screen(title: String(localized: "Heart rhythm"), place: health, symbol: "waveform.path", target: .more(.rhythm), keywords: ["beat rhythm", "irregular", "beta"]),
            Screen(title: "Apple Health", place: profile, symbol: "heart.text.square.fill", target: .more(.appleHealth), keywords: ["health app", "sync", "import"]),
            Screen(title: "Mi Band", place: profile, symbol: "figure.walk.motion", target: .more(.miBand), keywords: ["xiaomi", "zepp"]),
            Screen(title: String(localized: "Coach"), place: health, symbol: "bubble.left.and.text.bubble.right.fill", target: .more(.coach), keywords: ["chat", "ask", "svea"]),
            Screen(title: String(localized: "Trends"), place: health, symbol: "chart.line.uptrend.xyaxis", target: .tab(.trends), keywords: ["months", "history", "recap"]),
            Screen(title: "Test Centre", place: profile, symbol: "stethoscope", target: .more(.testCentre), keywords: ["bug", "log", "diagnostics"]),
            Screen(title: String(localized: "Power saving"), place: strap, symbol: "battery.25percent", target: .more(.settingsPage(.batteryRecording)), keywords: ["battery", "recording"]),
            Screen(title: String(localized: "Siri and Shortcuts"), place: profile, symbol: "mic.fill", target: .more(.siriShortcuts), keywords: ["voice", "shortcut"]),
            Screen(title: String(localized: "What NOOP reads"), place: profile, symbol: "list.bullet.rectangle", target: .more(.noopLimitations), keywords: ["limitations", "4.0", "5.0", "mg"]),
            Screen(title: "AgeLess", place: health, symbol: "hourglass", target: .forge(.ageless), keywords: ["age", "healthspan", "fitness age"]),
            Screen(title: String(localized: "Your vitals"), place: health, symbol: "heart", target: .forge(.vitalBands),
                   keywords: ["heart and vitals", "usual range", "hrv", "resting heart rate", "blood oxygen", "skin temperature"]),
            Screen(title: String(localized: "Messages"), place: today, symbol: "bell", target: .forge(.inbox),
                   keywords: ["inbox", "letters", "coach letter", "updates", "notifications", "news"]),
            Screen(title: String(localized: "The whole day"), place: health, symbol: "chart.xyaxis.line", target: .tab(.fullDayChart), keywords: ["day chart", "timeline"]),
            Screen(title: String(localized: "All metrics"), place: health, symbol: "list.bullet", target: .more(.explore), keywords: ["explore", "metrics"]),
            Screen(title: String(localized: "Compare"), place: health, symbol: "arrow.left.arrow.right", target: .more(.compare), keywords: ["correlation", "two metrics"]),
            Screen(title: String(localized: "Alarms"), place: String(localized: "Sleep"), symbol: "alarm.fill", target: .more(.alarms), keywords: ["alarm", "wake", "nap"]),
            Screen(title: String(localized: "Strap"), place: profile, symbol: "sensor.tag.radiowaves.forward", target: .more(.settingsPage(.strap)),
                   keywords: ["sync now", "sync", "connection", "strap actions", "heart rate sharing"]),
            Screen(title: String(localized: "Devices"), place: strap, symbol: "sensor.tag.radiowaves.forward", target: .more(.devices),
                   keywords: ["strap", "pair", "battery", "bluetooth", "strap health", "training sensors", "power meter", "smart trainer", "chest strap"]),
            Screen(title: String(localized: "Data sources"), place: profile, symbol: "square.stack.3d.up", target: .more(.dataSources), keywords: ["import", "apple health", "conflict"]),
            Screen(title: "intervals.icu", place: profile, symbol: "figure.run", target: .more(.intervalsICU),
                   keywords: ["intervals", "icu", "wellness", "upload", "training plan", "activities", "sync"]),
            Screen(title: String(localized: "Backup"), place: profile, symbol: "externaldrive.fill", target: .more(.backupSync), keywords: ["restore", "export", "icloud"]),
            Screen(title: String(localized: "Self-hosted push"), place: lab, symbol: "arrow.up.forward.app.fill", target: .more(.selfHostedPush), keywords: ["push", "server", "agent", "tailscale", "inbox", "export"]),
            Screen(title: String(localized: "Automations"), place: profile, symbol: "bolt.fill", target: .more(.automations), keywords: ["shortcuts", "rules"]),
        ]
        // A Lab feature is found only while its switch is on (decision 13).
        if dailyRhythm {
            all.append(Screen(title: String(localized: "Daily rhythm"), place: lab, symbol: "sun.and.horizon",
                              target: .more(.rhythmAge), keywords: ["rhythm age", "circadian"]))
        }
        let lists: [(String, [ForgeAllInGroup])] = [
            (today, ForgeAllIn.today(openInbox: {}, arrange: {})), (training, ForgeAllIn.training(openSettings: {})),
            (nutrition, ForgeAllIn.nutrition(openSettings: {})), (String(localized: "Sleep"), ForgeAllIn.sleep(addSleep: {})),
            (health, ForgeAllIn.health(cycle: cycle, ageless: HealthspanFeature.isEnabled, dailyRhythm: dailyRhythm)),
        ]
        for (place, groups) in lists {
            for entry in groups.flatMap(\.entries) {
                // An action belongs to its tab (arranging it, its settings sheet) and has no page to open from here.
                guard let target = Target(entry.target), !all.contains(where: { $0.target == target || $0.title == entry.title })
                else { continue }
                all.append(Screen(title: entry.title, place: place, symbol: entry.symbol, target: target, keywords: entry.keywords))
            }
        }
        return all
    }

    private var recents: [String] { recentRaw.split(separator: "|").map(String.init).filter { !$0.isEmpty } }

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForgeDetailHeader(overline: nil, title: String(localized: "Search"), scrolledPast: $scrolledPast)
                field
                if q.isEmpty {
                    recentSection
                } else {
                    results(q)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(ForgeBackground(tab: .health))
        .forgeDetailBar(title: String(localized: "Search"), showsTitle: scrolledPast)
        .onAppear { focused = true }
        .task(id: rhythmAgeEnabled) { dailyRhythmShown = RhythmAgeFeature.isShown(repo: repo, enabled: rhythmAgeEnabled) }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(ForgeColor.secondary)
            TextField("Metrics, screens, settings", text: $query)
                .focused($focused)
                .submitLabel(.search)
                .onSubmit { remember(query) }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(ForgeColor.tertiary).tapArea(12) }
                    .accessibilityLabel(Text("Clear search"))
            }
        }
        .font(.system(.body))
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
    }

    // MARK: Results

    @ViewBuilder private func results(_ q: String) -> some View {
        // One matcher for all three lists, in the reader's language (`SearchWords`, shared with Android).
        let words = SearchMatch.query(q)
        let metrics = MetricCatalog.all.filter { words.matches([$0.title, $0.category]) }.prefix(8)
        // The beat-to-beat picture reads a strap's R-R intervals and motion, which a watch never stores.
        let screens = Self.screens(dailyRhythm: dailyRhythmShown, cycle: cycleShown).filter { words.matches([$0.title] + $0.keywords) }
            .filter { !(repo.activeDeviceIsAppleWatch && $0.target == .more(.rhythm)) }
        let settings = SettingsSearchCatalog.matching(q, watchActive: repo.activeDeviceIsAppleWatch).prefix(6)
        if metrics.isEmpty && screens.isEmpty && settings.isEmpty {
            Text("Nothing found for “\(q)”.").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).padding(.horizontal, 4)
        }
        if !metrics.isEmpty {
            ForgeSectionTitle(title: "Metrics")
            ForgeGroup {
                ForEach(Array(metrics.enumerated()), id: \.element.id) { index, m in
                    if index > 0 { ForgeRowDivider() }
                    NavigationLink(value: TabRoute.metricSourced(key: m.key, source: m.source)) {
                        ForgeRow(systemImage: m.icon, tint: ForgeColor.charge, title: m.title, subtitle: m.sourceLabel)
                    }
                    .simultaneousGesture(TapGesture().onEnded { remember(q) })
                }
            }
            .buttonStyle(.plain)
        }
        if !screens.isEmpty {
            ForgeSectionTitle(title: "Screens")
            ForgeGroup {
                ForEach(Array(screens.enumerated()), id: \.element.id) { index, s in
                    if index > 0 { ForgeRowDivider() }
                    link(s.target) {
                        ForgeRow(systemImage: s.symbol, tint: ForgeColor.accent, title: s.title, subtitle: s.place)
                    }
                    .simultaneousGesture(TapGesture().onEnded { remember(q) })
                }
            }
            .buttonStyle(.plain)
        }
        if !settings.isEmpty {
            ForgeSectionTitle(title: "Settings")
            ForgeGroup {
                ForEach(Array(settings.enumerated()), id: \.offset) { index, entry in
                    if index > 0 { ForgeRowDivider() }
                    // The page that holds the setting, in the new design; the old settings menu is gone from search.
                    NavigationLink(value: MoreDestination.settingsPage(entry.page)) {
                        ForgeRow(systemImage: "gearshape.fill", tint: .gray, title: String(localized: entry.title),
                                 subtitle: String(localized: entry.page.title))
                    }
                    .simultaneousGesture(TapGesture().onEnded { remember(q) })
                }
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private func link<L: View>(_ target: Target, @ViewBuilder label: () -> L) -> some View {
        switch target {
        case .forge(let r): NavigationLink(value: r, label: label)
        case .tab(let r): NavigationLink(value: r, label: label)
        case .more(let r): NavigationLink(value: r, label: label)
        }
    }

    // MARK: Recent

    @ViewBuilder private var recentSection: some View {
        if !recents.isEmpty {
            ForgeSectionTitle(title: "Recent", action: ("Clear", { recentRaw = "" }))
            FlowRows(spacing: 8) {
                ForEach(recents, id: \.self) { r in
                    ForgeChip(title: r) { query = r }
                }
            }
        } else {
            VStack(spacing: 14) {
                CoachPicture(main: "magnifyingglass", accentA: "sparkle", accentB: "star.fill", tint: ForgeColor.accent)
                    .frame(width: CoachPictureSize.large, height: CoachPictureSize.large)
                Text("Search for a metric like HRV, a screen like Workouts, or a setting like the alarm.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
        }
    }

    private func remember(_ q: String) {
        let term = q.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { return }
        recentRaw = ([term] + recents.filter { $0.caseInsensitiveCompare(term) != .orderedSame }).prefix(8).joined(separator: "|")
    }
}
/// The magnifier every redesigned tab carries in its header: one search for metrics, screens and settings.
struct ForgeSearchButton: View {
    var body: some View {
        NavigationLink(value: ForgeRoute.search) {
            Image(systemName: "magnifyingglass")
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
                .frame(width: 36, height: 36)
                .forgeGlassCapsule()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Search"))
    }
}
#endif
