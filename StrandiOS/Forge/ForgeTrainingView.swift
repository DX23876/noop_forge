#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The redesign's Training tab (2026-11): this week at a glance, starting a session, routines, recent
/// activities and the analysis screens. The full planner (schedule, library, imports, past sessions) is
/// still the shipped Training hub, one tap away under "Plans and routines", so no feature is lost.
struct ForgeTrainingView: View {
    let onProfile: () -> Void
    let onStartWorkout: () -> Void
    /// What the theme's place behind the page is told.
    @State private var place = ForgePlaceState()
    @State private var addingWorkout = false
    @State private var settingsOpen = false
    /// The Training tab's several-file import: running while true, its summary once done.
    @State private var importing = false
    @State private var importSummary: ForgeWorkoutImport.Summary?
    /// Only for the import: watching it redrew this whole page with every heart rate.
    @UnobservedAppModel private var model: AppModel
    /// A recent workout opened for editing from its long press.
    @State private var editing: ForgeWorkoutEditor.Target?
    var onAsk: (String) -> Void = { _ in }
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false

    @WatchedRepository(.refresh, .guidance, .titles, .data(.strength), .data(.workouts), .data(.soreness), .data(.profile), .data(.daily)) private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
    @EnvironmentObject private var profileStore: ProfileStore
    @StateObject private var daySession = DaySessionModel()
    /// The mobility, stretching and core programmes the wearer keeps for today.
    @State private var programmes: [MovementShown.Row] = []
    @StateObject private var hub = TrainingHubModel()
    @Environment(\.scrollToTopSignal) private var scrollToTopSignal
    @AppStorage("training.weekStartsOn") private var weekStartRaw = TrainingWeekStart.monday.rawValue
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = EffortScale.hundred.rawValue
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""
    private var effortScale: EffortScale { UnitPrefs.resolveEffortScale(effortScaleRaw) }
    private var distanceSystem: UnitSystem {
        UnitPrefs.resolveDistance(system: UnitSystem(rawValue: unitSystemRaw) ?? .metric, override: distanceSystemRaw)
    }

    /// The Training tab's three pages (owner 2026-12-05): training itself (start, plans, body, week), then
    /// understanding it, then the sessions that happened. It always opens on "Workouts". The former "More" page
    /// is gone: the plan library and the body rows moved to Workouts, the interval timer into the start menu,
    /// Breathe to the "You" page and the plus menu.
    private enum Page: String, CaseIterable, Identifiable {
        case workouts, analysis, history
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .workouts: return "Workouts"
            case .analysis: return "Analysis"
            case .history: return "History"
            }
        }
    }
    @ObservedObject private var layoutStore = ForgePageLayoutStore.training
    @State private var page = Page.workouts
    /// Each page keeps its place while another one is open. Only the open page exists: the others are neither built
    /// nor read before they are shown.
    @State private var pageScroll = ForgePagerScroll()
    /// The small push with which a swiped page arrives; 0 at rest.
    @State private var pageShift: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Strength history for the body card's muscle map; nil until read. The last read in this run seeds it
    /// (`ForgeLastValues`), so the tab built again draws the map at once.
    @State private var muscleHistory: ResolvedStrengthHistory? = ForgeLastValues.value(ForgeLastValues.dayKey("training.muscles"))

    /// The last 30 days' sessions, from the last read in this run while the next read runs.
    @State private var recent: [WorkoutRow] = ForgeLastValues.value(ForgeLastValues.dayKey("training.recent")) ?? [] {
        didSet { weeksMemo.key = nil }
    }
    /// `historyWeeks` kept until `recent` or the first weekday changes: the page re-renders on every published
    /// change of the models it observes, and grouping a month of sessions by week each time was wasted.
    @State private var weeksMemo = WeeksMemo()
    private final class WeeksMemo {
        var key: Int?
        var weeks: [(start: Date, rows: [WorkoutRow])] = []
    }
    /// Yesterday's workout and how the night after it went, from this morning on (`SessionEcho`).
    @State private var morning: SessionEchoMorning?
    /// False until the first read: "nothing recorded" and "0 workouts" only once that is known, not while loading.
    @State private var recentLoaded = (ForgeLastValues.value(ForgeLastValues.dayKey("training.recent")) as [WorkoutRow]?) != nil

    private var weekStart: TrainingWeekStart { TrainingWeekStart(rawValue: weekStartRaw) ?? .monday }

    /// The day the week's head marks: the header's, until a session after midnight (`LogicalDay.trainingHead`).
    private var headDay: Date { LogicalDay.trainingHead(Date(), lastStart: recent.map(\.startTs).max()) }

    /// The days of the current training week, first day first.
    private var weekDays: [Date] {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .monday ? 2 : 1
        let today = headDay
        let start = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private var weekWorkouts: [WorkoutRow] {
        guard let first = weekDays.first else { return [] }
        return recent.filter { Date(timeIntervalSince1970: TimeInterval($0.startTs)) >= first }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForgeLargeHeader(content: ForgeHeaderContent(title: "Training", page: .training,
                                                                 day: Repository.logicalDayKey(Date()), onProfile: onProfile))
                        .id("forge-training-top")
                    // The tab is for acting (design round 2026-12-02): start, today's advice, every plan, the week,
                    // routines and recent sessions. Understanding lives one tap away, on Training Load and on
                    // Fitness & progress.
                    HStack(spacing: 4) {
                        Picker("Page", selection: Binding(get: { page }, set: { turn(to: $0) })) {
                            ForEach(Page.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        // The settings of this tab, where they apply; Settings has the same page (2026-12-26).
                        Button { settingsOpen = true } label: {
                            Image(systemName: "slider.horizontal.3").font(.system(.body, weight: .medium))
                                .foregroundStyle(ForgeColor.text)
                                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: AppPages.title(.trainingSettings)))
                    }
                    .padding(.horizontal, ForgeSpacing.gutter)
                    // Room under the page switch, so the big start button does not sit on it (owner 2026-12-09).
                    .padding(.bottom, 14)
                    VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
                        switch page {
                        case .workouts:
                            // The week, then the one action, then the rest. A wearer who hid "Your week" keeps it hidden.
                            if layoutStore.layout.isVisible("week") { weekHead } else { ForgePlaceRoom(state: place, tab: .training, height: 200) }
                            startHero
                            ForgeRecordDaySlot()
                            if !programmes.isEmpty { MovementTodayRows(rows: programmes) }
                            exercisesRow
                            routesRow
                            if let morning { morningRow(morning) }
                            // The wearer's order and choice of sections (#96), arranged by holding one (package 9); the
                            // start button stays on top.
                            if layoutStore.arranging {
                                ForgeArrangeBoard(store: layoutStore, tint: ForgeColor.trainingAccent)
                            } else {
                                ForgeArrangeHint()
                                if !layoutStore.layout.isVisible("plans"), let guidance = repo.trainingGuidance {
                                    // The safety notes ride with the plans; they show even when the plans are hidden.
                                    TrainingSafetyNotes(constraints: guidance.safety)
                                }
                                ForEach(layoutStore.layout.visible, id: \.self) { section in
                                    workoutsSection(section).forgeArrangeHold(layoutStore)
                                }
                                ForgeArrangeFoot(store: layoutStore)
                            }
                        case .analysis:
                            analysis
                        case .history:
                            history
                        }
                        // Every page of the tab has one door: what a card, a heading's link, Analysis or History opens is
                        // no row down here as well (owner's rule: a control in one place only).
                        if page == .workouts {
                            ForgeAllInFooter(tab: .training, groups: ForgeAllIn.groups(.training, without: pagesAbove))
                        }
                    }
                    .padding(.horizontal, ForgeSpacing.gutter)
                    .offset(x: pageShift)
                }
                .padding(.top, 6)
                .padding(.bottom, 32)
                .modifier(ForgePagerScrollReader(scroll: pageScroll))
                .id("forge-training-content")
            }
            .scrollIndicators(.hidden)
            .forgeDemoScrollAnchor()
            // Swiping turns one page (#128); the picker above stays the way without a gesture, for VoiceOver too.
            // Not while arranging, where a card is dragged.
            .simultaneousGesture(pageSwipe, including: page == .workouts && layoutStore.arranging ? .subviews : .all)
            .strandHaptic(.selection, trigger: page)
            .onChange(of: page) { _, new in
                ForgePagerScroll.trainingPage = Self.index(of: new)
                let share = pageScroll.share(of: Self.index(of: new))
                // After the new page is laid out: its own length decides where the share lies.
                Task { @MainActor in
                    proxy.scrollTo("forge-training-content", anchor: UnitPoint(x: 0.5, y: share))
                }
            }
            // Analysis and History leave the place no room, so it lies dark behind them.
            .onChange(of: page) { _, now in if now != .workouts { place.dim = 1 } }
            .onAppear { ForgePagerScroll.trainingPage = Self.index(of: page) }
            .onChange(of: scrollToTopSignal) { _, _ in
                withAnimation(reduceMotion ? nil : .smooth) { proxy.scrollTo("forge-training-top", anchor: .top) }
            }
        }
        .background(ForgeBackground(tab: .training, place: place))
        .overlay { ForgeStatusBarScrim(tab: .training, place: place) }
        .refreshable { await ForgeConnectedRefresh.shared.pull(); await repo.refresh() }
        .overlay(alignment: .top) { ForgeRefreshStrips() }
        .task(id: "\(repo.reloadKey(.strength, .workouts, .soreness, .profile, .daily))|\(weekStartRaw)") { await load() }
        .task(id: "\(repo.reloadKeyWithCaches(.strength, .workouts))|\(repo.trainingGuidance?.today ?? "")") {
            if PageReady.daySession { await daySession.load(repo: repo, hrMax: profileStore.hrMax) }
        }
        .task(id: "\(repo.reloadKey(.workouts))|\(repo.trainingGuidance?.today ?? "")") {
            guard PageReady.programmes, let book = await MovementReading.book(repo) else { return }
            programmes = MovementShown.today(book, today: MovementReading.today)
        }
        .modifier(RecordDayLoader())
        .sheet(isPresented: $addingWorkout) { ForgeWorkoutEditor() }
        .alert(item: $importSummary) { summary in
            Alert(title: Text(summary.title), message: Text(summary.message), dismissButton: .default(Text("OK")))
        }
        .sheet(isPresented: $settingsOpen) { TrainingSettingsSheet() }
        .sheet(item: $editing) { ForgeWorkoutEditor(target: $0) }
        .onChange(of: session.hasLiveSession) { _, live in
            if !live { Task { await load(force: true) } }
        }
    }

    /// The pages this tab already opens above its list. A section the wearer hid takes its door with it, so that page
    /// comes back as a row. Android keeps the same list (`trainingPagesAbove`).
    private var pagesAbove: Set<AppPages.ID> {
        // The two cards under the start button, "All" on History, the tiles on Analysis.
        var above: Set<AppPages.ID> = [.exercises, .ways, .programmes, .workouts, .strength, .endurance, .trainingLoad, .fitness]
        let visible = layoutStore.layout.visible
        if visible.contains("plans") { above.insert(.weekPlan) }
        if visible.contains("week") { above.insert(.goals) }
        if visible.contains("library") { above.insert(.routines) }
        return above
    }

    // MARK: Pages

    private static func index(of page: Page) -> Int { Page.allCases.firstIndex(of: page) ?? 0 }

    /// Notes where the open page stands before the next one takes its place.
    private func turn(to next: Page) {
        guard next != page else { return }
        pageScroll.leave(Self.index(of: page))
        page = next
    }

    /// One page per swipe, by the rule both phones share (`PageSwipe`). Vertical scrolling is untouched: a drag that is
    /// not clearly sideways is none of this gesture's business, nor is one that starts on a row that scrolls sideways
    /// itself (`forgeKeepsSideSwipe`).
    private var pageSwipe: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .global)
            .onEnded { value in
                guard !ChartReader.isHeld, !ForgeSideSwipeKeepers.keep(value.startLocation), let next = PageSwipe.target(page: Self.index(of: page), count: Page.allCases.count,
                                                  dx: value.translation.width, dy: value.translation.height) else { return }
                ForgePagerScroll.turned()
                turn(to: Page.allCases[next])
                guard !reduceMotion else { return }
                pageShift = value.translation.width < 0 ? 48 : -48
                // In its own update: both values in one would leave nothing to animate.
                Task { @MainActor in withAnimation(.snappy) { pageShift = 0 } }
            }
    }

    // MARK: Week

    /// The page's head: how long the wearer trained this week, large, and a bar per day. Only today wears the tab's
    /// full colour; the days before it are a quiet step of the same tone.
    private var weekHead: some View {
        let workouts = weekWorkouts
        func minutes(_ rows: [WorkoutRow]) -> Double {
            rows.reduce(0.0) { $0 + ($1.durationS ?? Double(max($1.endTs - $1.startTs, 0))) / 60 }
        }
        let cal = Calendar.current
        let byDay = weekDays.map { day in
            workouts.filter { cal.isDate(Date(timeIntervalSince1970: TimeInterval($0.startTs)), inSameDayAs: day) }
        }
        let top = max(byDay.map(minutes).max() ?? 0, 1)
        let plan = zip(weekDays, byDay).filter { isPlanned($0.0) }
        // The share the line below says in words.
        let share: Double? = plan.isEmpty || !recentLoaded ? nil : Double(plan.filter { !$0.1.isEmpty }.count) / Double(plan.count)
        return VStack(alignment: .leading, spacing: 4) {
            Text("This week").font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
                .onAppear { place.way = share }
                .onChange(of: share) { _, new in place.way = new }
            if !recentLoaded {
                // Still reading: the figure's place, never "No workouts yet" before the week is known (W2-7).
                LoadingBar(width: 170, height: 40).padding(.vertical, 8)
                    .accessibilityElement()
                    .accessibilityLabel(Text("loading"))
            } else if workouts.isEmpty {
                FigureBesideEmpty { Text("No workouts yet").font(ForgeFont.section).foregroundStyle(ForgeColor.text) }
            } else {
                Text.forgeFigure(Self.duration(minutes(workouts)), 48).foregroundStyle(ForgeColor.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text("\(workouts.count) workouts").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            // How much of the plan's week is still open, counted on the days the plan names (openGym review
            // 2026-12-05): "2 workouts" says what happened, not whether the week is on track.
            let planned = zip(weekDays, byDay).filter { isPlanned($0.0) }
            if !planned.isEmpty {
                let open = planned.filter { $0.1.isEmpty }.count
                Text(open == 0 ? String(localized: "Every planned session done")
                               : String(localized: "\(open) of \(planned.count) planned sessions left"))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            // The mountain, with the week's way up on it.
            ForgePlaceRoom(state: place, tab: .training, height: 150)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(zip(weekDays, byDay)), id: \.0) { day, rows in
                    weekBar(day, rows: rows, share: minutes(rows) / top)
                }
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func weekBar(_ day: Date, rows: [WorkoutRow], share: Double) -> some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: headDay)
        let plannedOpen = rows.isEmpty && isPlanned(day)
        let bar = Capsule(style: .continuous)
        return VStack(spacing: 6) {
            // The day's sport over its bar, as the calendar shows it.
            if let first = rows.first {
                WorkoutTypeIcon(workoutType: first.sport, size: 13, weight: .semibold,
                                color: isToday ? ForgeColor.trainingAccent : ForgeColor.secondary)
            }
            if rows.isEmpty {
                // Nothing trained: a stub, dashed in the tab's colour where the plan still names a session.
                bar.fill(plannedOpen ? Color.clear : ForgeColor.text.opacity(0.1))
                    .overlay {
                        if plannedOpen {
                            bar.strokeBorder(ForgeColor.trainingAccent.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        }
                    }
                    .frame(height: plannedOpen ? 16 : 4)
            } else {
                bar.fill(isToday ? ForgeColor.trainingAccent : ForgeColor.trainingAccent.opacity(0.35))
                    .frame(height: max(8, 56 * CGFloat(share)))
            }
            Text(day, format: .dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
                .font(ForgeFont.text(.caption, isToday ? .bold : .regular))
                .foregroundStyle(isToday ? ForgeColor.text : ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day.formatted(.dateTime.weekday(.wide).locale(AppLanguage.activeLocale))))
        .accessibilityValue(Text(!rows.isEmpty ? String(localized: "Trained")
                                 : plannedOpen ? String(localized: "Planned")
                                 : recentLoaded ? String(localized: "No workout") : String(localized: "loading")))
    }

    /// Whether the strength plan names a session on this day.
    private func isPlanned(_ day: Date) -> Bool {
        hub.loaded && !hub.routines(on: day).isEmpty
    }

    static func duration(_ minutes: Double) -> String { DurationText.words(minutes) }

    /// "Start training" as the tab's one big button (owner 2026-12-02): it opens the shared start sheet that picks
    /// the activity. Importing workout files and logging a past session sit under it, side by side.
    private var startHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onStartWorkout) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(ForgeColor.onTrainingAccent.opacity(0.18)))
                        .accessibilityHidden(true)
                    Text(TrainingFlagshipText.startTraining).font(ForgeFont.section)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(.subheadline, weight: .bold))
                        .opacity(0.7).accessibilityHidden(true)
                }
                .foregroundStyle(ForgeColor.onTrainingAccent)
                .padding(.leading, 10).padding(.trailing, 20)
                .frame(maxWidth: .infinity, minHeight: 52)
                // A flat fill without a glow beneath it (design round 2026-12-02): the button is the tab's one
                // action and needs no halo to say so.
                .background(Capsule().fill(ForgeColor.trainingFill))
                .contentShape(Capsule())
            }
            .buttonStyle(LiquidPressStyle())
            // On a day without a plan one line says what would do today; it takes the place of the coach's chip.
            if PageReady.daySession { ForgeDaySessionLine(model: daySession) }
            // Two buttons with one job each (owner 2026-12-12): workout files from a watch or another app, and a
            // session that already happened but was not recorded. Live readings moved to Health; intervals are
            // part of starting a workout.
            // Side by side at equal widths while both titles fit on one line there; otherwise one under the
            // other, so a long title ("Training nachtragen") never wraps next to a one-line neighbour.
            ForgeChipPairLayout(spacing: 10) {
                Button {
                    guard !importing else { return }
                    importing = true
                    Task {
                        importSummary = await ForgeWorkoutImport.run(repo: repo, model: model)
                        importing = false
                    }
                } label: {
                    chipLabel(importing ? "Importing…" : "Import", "square.and.arrow.down")
                }
                .disabled(importing)
                Button { addingWorkout = true } label: { chipLabel("Log past workout", "plus") }
            }
            .buttonStyle(.plain)
        }
    }

    /// The way to every ready programme and to every exercise, right under the start button: the exercises used to sit behind
    /// the plans' plus menu, where nobody found them (owner 2026-12-26). It is no section to arrange, so it cannot be hidden
    /// by accident.
    private var exercisesRow: some View {
        ForgeGroup {
            if PageReady.programmes {
                libraryRow(.programmes, to: .programmes, line: MovementText.rowLine.words)
                ForgeRowDivider(inset: 56)
            }
            libraryRow(.exercises, to: .exercises, line: String(localized: "Find exercises, instructions and your records"))
        }
    }

    private func libraryRow(_ page: AppPages.ID, to route: ForgeRoute, line: String) -> some View {
        NavigationLink(value: route) {
            ForgeRow(systemImage: page.symbol, tint: ForgeColor.trainingData, title: AppPages.title(page), subtitle: line, plainMark: true)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The way to the routes, for the run, the walk and the ride: planning one, the own ones, files.
    private var routesRow: some View {
        NavigationLink(value: ForgeRoute.ways) {
            rowCard(symbol: AppPages.ID.ways.symbol, title: AppPages.title(.ways),
                    line: String(localized: "Plan a route or take one of yours"))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// One row the morning after a workout; the workout's own page has the whole card.
    private func morningRow(_ morning: SessionEchoMorning) -> some View {
        NavigationLink(value: ForgeRoute.workout(startTs: morning.startTs, sport: morning.sport)) {
            rowCard(symbol: "moon.stars", title: morning.title, line: morning.line)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func rowCard(symbol: String, title: String, line: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                .foregroundStyle(ForgeColor.trainingData).frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                Text(verbatim: line).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.secondary).accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 0)
        .contentShape(Rectangle())
    }

    /// The prototype's quick-start chip: a light glass capsule with a dark icon and title.
    private func chipLabel(_ title: LocalizedStringKey, _ image: String) -> some View {
        Label(title, systemImage: image)
            .font(ForgeFont.text(.subheadline, .semibold))
            .foregroundStyle(ForgeColor.text)
            // Two lines rather than an ellipsis where a translation is long.
            .lineLimit(2).minimumScaleFactor(0.85)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Capsule().fill(ForgeColor.card.opacity(0.75)))
    }

    // MARK: The week

    /// The two measures of "enough" for the week; its days and hours lead the page (`weekHead`). The week's single goals
    /// live on the Goals page, one tap away from the heading, or on a row of its own while nothing can be measured yet.
    @ViewBuilder private var yourWeek: some View {
        if let guidance = repo.trainingGuidance, guidance.thisWeek != nil {
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader("Your week", link: "Goals", route: TabRoute.goals)
                ForgeEnoughWeekCard(guidance: guidance, embedded: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        } else {
            ForgeGroup {
                NavigationLink(value: TabRoute.goals) {
                    ForgeRow(systemImage: "target", tint: ForgeColor.trainingData, title: String(localized: "Goals"), plainMark: true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func sectionHeader<R: Hashable>(_ title: LocalizedStringKey, link: LocalizedStringKey, route: R) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
            Spacer()
            NavigationLink(value: route) {
                Text(link).font(ForgeFont.body).foregroundStyle(ForgeColor.trainingAccent)
            }
        }
        .padding(.top, 12)
    }

    // MARK: Sections

    @ViewBuilder private func workoutsSection(_ section: String) -> some View {
        switch TrainingPageBlock(rawValue: section) {
        case .advice?:
            if let guidance = repo.trainingGuidance {
                TrainingAdviceCard(guidance: guidance, showPlanned: false, showAdvice: false, showYesterday: false)
            }
        case .plans?:
            ForgeTrainingFlagship(guidance: repo.trainingGuidance, hub: hub,
                                  onStartRoutine: { session.requestStrength(routines: [$0]) },
                                  onStartRoutineFromSheet: { session.requestStrength(routines: [$0], closingSheet: true) },
                                  onAsk: coachFeatureEnabled ? onAsk : nil,
                                  daySuggested: PageReady.daySession && daySession.line != nil)
        case .library?: routines
        case .muscles?: bodyCard
        case .body?: ForgeTrainingBodySection(guidance: repo.trainingGuidance)
        case .week?: yourWeek
        case nil: EmptyView()
        }
    }

    // MARK: Body

    /// The muscles' state as one card. It opens on the load each muscle took (owner 2026-12-09); the remaining
    /// stimulus is one tap away in the same switch. Hidden until the strength history is read and while there is none.
    @ViewBuilder private var bodyCard: some View {
        if let history = muscleHistory {
            VStack(alignment: .leading, spacing: 8) {
                Text("Muscles").themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 12)
                MuscleAnalyticsSurface(history: history, compact: true, mode: .balance)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
    }

    // MARK: Routines

    /// The library of routines, one quiet row under the plans: the strip of cards repeated what the plan card already
    /// shows for today (design round 2026-12-05).
    @ViewBuilder private var routines: some View {
        // Also while the followed plan holds none: this is the way to a first routine and to what rests in other plans.
        if hub.loaded {
            ForgeGroup {
                NavigationLink(value: MoreDestination.training) {
                    ForgeRow(systemImage: "list.bullet", tint: ForgeColor.trainingData, title: String(localized: "Plans and routines"),
                             plainMark: true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: History

    /// Every session of the last 30 days, a week at a time with the week's count and time at its head, newest
    /// first. The full list stays one tap away under "All".
    @ViewBuilder private var history: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 30 days").themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                Spacer()
                NavigationLink(value: ForgeRoute.workouts) {
                    Text("All").font(ForgeFont.body).foregroundStyle(ForgeColor.trainingAccent)
                }
            }
            .padding(.top, 12)
            YearInSportRow()
            if recent.isEmpty, recentLoaded {
                Text("Workouts you record or import appear here.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            if recent.isEmpty, !recentLoaded { ForgePageLoading(cards: 2) }
            ForEach(historyWeeks, id: \.start) { week in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(weekTitle(week.start))
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(ForgeColor.secondary)
                        Spacer(minLength: 8)
                        Text(weekSummary(week.rows))
                            .font(StrandFont.caption).monospacedDigit()
                            .foregroundStyle(ForgeColor.tertiary)
                    }
                    .padding(.horizontal, 6).padding(.top, 10)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    ForgeGroup {
                        ForEach(Array(week.rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 { ForgeRowDivider() }
                            HStack(spacing: 0) {
                                NavigationLink(value: ForgeRoute.workout(startTs: row.startTs, sport: row.sport)) {
                                    workoutRow(row)
                                }
                                .buttonStyle(.plain)
                                // Visible, as in the shipped list: the redesign had no way to delete from here. Holding a
                                // row opens nothing: holding is for arranging pages (package 9), the button is the menu.
                                ForgeWorkoutActionsButton(row: row).padding(.trailing, 4)
                            }
                        }
                    }
                }
            }
        }
    }

    /// `recent` cut into the training weeks it falls in, newest week first.
    private var historyWeeks: [(start: Date, rows: [WorkoutRow])] {
        let key = weekStart == .sunday ? 1 : 2
        if weeksMemo.key == key { return weeksMemo.weeks }
        let weeks = groupedWeeks()
        weeksMemo.key = key
        weeksMemo.weeks = weeks
        return weeks
    }

    private func groupedWeeks() -> [(start: Date, rows: [WorkoutRow])] {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .sunday ? 1 : 2
        let grouped = Dictionary(grouping: recent) { row -> Date in
            let day = Date(timeIntervalSince1970: TimeInterval(row.startTs))
            return cal.dateInterval(of: .weekOfYear, for: day)?.start ?? cal.startOfDay(for: day)
        }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0]!.sorted { $0.startTs > $1.startTs }) }
    }

    private func weekTitle(_ start: Date) -> String {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .sunday ? 1 : 2
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: headDay)?.start
        if start == thisWeek { return String(localized: "This week") }
        if let thisWeek, let last = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek), start == last {
            return String(localized: "Last week")
        }
        let end = cal.date(byAdding: .day, value: 6, to: start) ?? start
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale)
        return "\(start.formatted(style)) – \(end.formatted(style))"
    }

    private func weekSummary(_ rows: [WorkoutRow]) -> String {
        let minutes = rows.reduce(0.0) { $0 + ($1.durationS ?? Double(max($1.endTs - $1.startTs, 0))) } / 60
        let count = rows.count == 1 ? String(localized: "1 workout") : String(localized: "\(rows.count) workouts")
        return count + " · " + String(localized: "\(Int(minutes.rounded())) min")
    }

    /// One session: its sport icon in a tinted circle, name, when and how long, and its Effort.
    private func workoutRow(_ row: WorkoutRow) -> some View {
        // One colour for every sport on this tab (design round 2026-12-05); the sport's own colour stays on its detail page.
        let tint = ForgeColor.trainingData
        return HStack(spacing: 12) {
            // The list rows' one mark: the sport's symbol alone in its colour (design review 2026-11-28).
            WorkoutTypeIcon(workoutType: row.sport, size: 20, weight: .semibold, color: tint)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                // Two lines each, so a long name or a distance is not cut ("Funktionelles Krafttraini…",
                // "10,1…"), design critique 2026-11-28.
                Text(Repository.sessionName(row, titles: repo.sessionTitles))
                    .font(ForgeFont.text(.callout, .semibold)).foregroundStyle(ForgeColor.text).lineLimit(2)
                Text(detail(row)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            if let strain = row.strain {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(ForgeToday.effortText(strain, scale: effortScale))
                        .font(ForgeFont.figure(19)).foregroundStyle(ForgeColor.text)
                    Text(DomainTheme.effort.productName).font(ForgeFont.text(.caption2)).foregroundStyle(ForgeColor.secondary)
                }
            }
        }
        .padding(.leading, 14).padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detail(_ row: WorkoutRow) -> String {
        let start = Date(timeIntervalSince1970: TimeInterval(row.startTs))
        var parts = [LiquidTodayView.workoutDayText(start) + " " + start.formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))]
        let secs = row.durationS ?? Double(max(row.endTs - row.startTs, 0))
        // Rounded as in the workouts list: one session, one length.
        parts.append(String(localized: "\(Int((secs / 60).rounded())) min"))
        if let dm = row.distanceM, dm > 0 { parts.append(UnitFormatter.distanceFromMeters(dm, system: distanceSystem)) }
        return parts.joined(separator: " · ")
    }

    // MARK: Analysis

    /// The pages for understanding as four tiles, each in its lane's colour with one line of what it answers
    /// (owner 2026-12-05: its own page, and nicer than a list). Training Load reads the week's load; Fitness &
    /// progress what it builds; Strength and Cardio the two lanes in depth.
    private var analysis: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            analysisTile(TabRoute.trainingLoad, symbol: "chart.bar.fill", tint: ForgeColor.food,
                         title: AppPages.title(.trainingLoad), caption: String(localized: "How much you train"))
            analysisTile(ForgeRoute.fitnessProgress, symbol: "chart.line.uptrend.xyaxis", tint: ForgeColor.charge,
                         title: AppPages.title(.fitness), caption: String(localized: "What your training builds"))
            analysisTile(ForgeRoute.strength, symbol: "dumbbell.fill", tint: TrainingLane.strength.color,
                         title: AppPages.title(.strength), caption: String(localized: "Sets, volume and records"))
            analysisTile(TabRoute.cardio, symbol: "figure.run", tint: TrainingLane.cardio.color,
                         title: AppPages.title(.endurance), caption: String(localized: "Pace, distance and endurance"))
        }
        .padding(.top, 12)
    }

    private func analysisTile<R: Hashable>(_ route: R, symbol: String, tint: Color, title: String, caption: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: ForgeRadius.feature, style: .continuous)
        return NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(tint)
                    .frame(height: 44, alignment: .leading)
                    .accessibilityHidden(true)
                Spacer(minLength: 12)
                Text(title)
                    .font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                    .lineLimit(2).minimumScaleFactor(0.85)
                Text(caption)
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
            .background {
                ForgeCardSurface(radius: ForgeRadius.feature)
                    .overlay(shape.fill(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.03)],
                                                       startPoint: .top, endPoint: .bottom)))
            }
            .contentShape(shape)
        }
        .buttonStyle(LiquidPressStyle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Load

    /// The three reads run side by side; the week's sessions land first, as they lead the page.
    private func load(force: Bool = false) async {
        let repo = repo, hub = hub, session = session, weekStart = weekStart
        async let hubRead: Void = hub.load(repo: repo, session: session, weekStartsOn: weekStart, force: force)
        async let strengthRead = repo.resolvedStrengthHistory(days: 120)
        async let rowsRead = repo.workoutRows(days: 30, reconcileHrCap: 0)
        let rows = (await rowsRead).sorted { $0.startTs > $1.startTs }
        if !Task.isCancelled {
            recent = rows
            recentLoaded = true
            ForgeLastValues.keep(rows, ForgeLastValues.dayKey("training.recent"))
            let days = repo.days
            morning = await Task.detached(priority: .utility) { SessionEchoMorning(workouts: rows, days: days) }.value
        }
        let strength = await strengthRead
        if !Task.isCancelled {
            muscleHistory = strength
            ForgeLastValues.keep(strength, ForgeLastValues.dayKey("training.muscles"))
        }
        await hubRead
    }
}
/// Two chips in one row at equal widths when the wider one's single-line width fits half the row; otherwise
/// stacked at full width. A plain `HStack` gave each half the row and let the longer title wrap to two lines.
private struct ForgeChipPairLayout: Layout {
    var spacing: CGFloat

    private func fitsInRow(_ width: CGFloat?, _ subviews: Subviews) -> Bool {
        guard let width, subviews.count > 1 else { return true }
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let cell = (width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        return widest <= cell
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let gaps = spacing * CGFloat(max(subviews.count - 1, 0))
        if fitsInRow(proposal.width, subviews) {
            let cell = (width - gaps) / CGFloat(max(subviews.count, 1))
            let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: height)
        }
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.reduce(0, +)
        return CGSize(width: width, height: height + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let gaps = spacing * CGFloat(max(subviews.count - 1, 0))
        if fitsInRow(bounds.width, subviews) {
            let cell = (bounds.width - gaps) / CGFloat(max(subviews.count, 1))
            let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0
            var x = bounds.minX
            for subview in subviews {
                subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: cell, height: height))
                x += cell + spacing
            }
        } else {
            var y = bounds.minY
            for subview in subviews {
                let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
                subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: size.height))
                y += size.height + spacing
            }
        }
    }
}

#endif
