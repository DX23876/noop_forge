#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The redesign's Training tab (2026-11): this week at a glance, starting a session, routines, recent
/// activities and the analysis screens. The full planner (schedule, library, imports, past sessions) is
/// still the shipped Training hub, one tap away under "Plan and library", so no feature is lost.
struct ForgeTrainingView: View {
    let onProfile: () -> Void
    let onStartWorkout: () -> Void
    @State private var addingWorkout = false
    @State private var settingsOpen = false
    /// A recent workout opened for editing from its long press.
    @State private var editing: ForgeWorkoutEditor.Target?
    var onAsk: (String) -> Void = { _ in }
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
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

    @State private var recent: [WorkoutRow] = []
    /// False until the first read: "nothing recorded" and "0 workouts" only once that is known, not while loading.
    @State private var recentLoaded = false

    private var weekStart: TrainingWeekStart { TrainingWeekStart(rawValue: weekStartRaw) ?? .monday }

    /// The days of the current training week, first day first.
    private var weekDays: [Date] {
        var cal = Calendar.current
        cal.firstWeekday = weekStart == .monday ? 2 : 1
        let today = cal.startOfDay(for: Date())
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
                    ForgeLargeHeader(title: "Training", onProfile: onProfile) {
                        ForgeCoachButton(page: .training, day: Repository.logicalDayKey(Date()))
                        ForgeSearchButton()
                    }.id("forge-training-top")
                    // The tab is for acting (design round 2026-12-02): start, today's advice, every plan, the week,
                    // routines and recent sessions. Understanding lives one tap away, on Training Load and on
                    // Fitness & progress.
                    VStack(alignment: .leading, spacing: 14) {
                        startHero
                        if let guidance = repo.trainingGuidance { TrainingAdviceCard(guidance: guidance, showPlanned: false) }
                        // Every plan in one place, strength beside walking and running, with the safety notes, the
                        // way back after a break, today's moments and "Not feeling well?" always in reach.
                        ForgeTrainingFlagship(guidance: repo.trainingGuidance, hub: hub,
                                              onStartRoutine: { session.requestStrength(routines: [$0]) },
                                              onAsk: coachFeatureEnabled ? onAsk : nil)
                        yourWeek
                        routines
                        recentActivities
                        ForgeTrainingBodySection(guidance: repo.trainingGuidance)
                        analysis
                        tools
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .forgeDemoScrollAnchor()
            .onChange(of: scrollToTopSignal) { _, _ in
                withAnimation(.smooth) { proxy.scrollTo("forge-training-top", anchor: .top) }
            }
        }
        .background(ForgeBackground(tab: .training))
        .overlay { ForgeStatusBarScrim(tab: .training) }
        .refreshable { await ForgeConnectedRefresh.shared.pull(); await repo.refresh() }
        .overlay(alignment: .top) { ForgeRefreshStrips() }
        .task(id: "\(repo.refreshSeq)|\(weekStartRaw)") { await load() }
        .sheet(isPresented: $addingWorkout) { ForgeWorkoutEditor() }
        .sheet(isPresented: $settingsOpen) { TrainingSettingsSheet() }
        .sheet(item: $editing) { ForgeWorkoutEditor(target: $0) }
        .onChange(of: session.hasLiveSession) { _, live in
            if !live { Task { await load(force: true) } }
        }
    }

    // MARK: Week

    private var weekHero: some View {
        let workouts = weekWorkouts
        let minutes = workouts.reduce(0.0) { $0 + ($1.durationS ?? Double(max($1.endTs - $1.startTs, 0))) / 60 }
        let cal = Calendar.current
        return VStack(alignment: .leading, spacing: 4) {
            Text("This week").font(.system(.subheadline, weight: .medium)).foregroundStyle(ForgeColor.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(workouts.isEmpty ? String(localized: "No workouts yet")
                                      : String(localized: "\(workouts.count) workouts"))
                    .font(.system(.title2, weight: .bold)).foregroundStyle(ForgeColor.text)
                if !workouts.isEmpty {
                    Text(Self.duration(minutes)).font(.system(.body, weight: .medium))
                        .foregroundStyle(ForgeColor.secondary)
                }
            }
            HStack(spacing: 0) {
                ForEach(weekDays, id: \.self) { day in
                    let first = workouts.first { cal.isDate(Date(timeIntervalSince1970: TimeInterval($0.startTs)), inSameDayAs: day) }
                    let done = first != nil
                    let isToday = cal.isDateInToday(day)
                    VStack(spacing: 4) {
                        // A trained day shows that day's sport, as in the prototype; an open day stays light.
                        Circle()
                            .fill(done ? ForgeColor.trainingAccent.opacity(ForgeOpacity.band) : ForgeColor.fill)
                            .overlay(Circle().strokeBorder(isToday ? ForgeColor.trainingAccent : ForgeColor.hairline,
                                                           lineWidth: isToday ? 1.5 : 1))
                            .frame(width: 36, height: 36)
                            .overlay {
                                if let first {
                                    WorkoutTypeIcon(workoutType: first.sport, size: 14, weight: .semibold, color: ForgeColor.trainingAccent)
                                }
                            }
                        Text(day, format: .dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
                            .font(.system(.caption, weight: isToday ? .bold : .regular))
                            .foregroundStyle(isToday ? ForgeColor.text : ForgeColor.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(day.formatted(.dateTime.weekday(.wide).locale(AppLanguage.activeLocale))))
                    .accessibilityValue(Text(done ? String(localized: "Trained") : String(localized: "No workout")))
                }
            }
            .padding(.top, 8)
        }
    }

    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        if total < 60 { return String(localized: "\(total) min") }
        return String(localized: "\(total / 60) h \(String(format: "%02d", total % 60)) min")
    }

    /// "Start training" as the tab's one big button (owner 2026-12-02): it opens the shared start sheet that picks
    /// the activity. Adding a session that already happened and live heart rate sit under it as quiet chips.
    private var startHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onStartWorkout) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(ForgeColor.onTrainingAccent.opacity(0.18)))
                        .accessibilityHidden(true)
                    Text(TrainingFlagshipText.startTraining).font(.system(.title3, weight: .bold))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(.subheadline, weight: .bold))
                        .opacity(0.7).accessibilityHidden(true)
                }
                .foregroundStyle(ForgeColor.onTrainingAccent)
                .padding(.leading, 12).padding(.trailing, 20)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Capsule().fill(ForgeColor.trainingAccent.gradient))
                .shadow(color: ForgeColor.trainingAccent.opacity(0.28), radius: 16, y: 8)
                .contentShape(Capsule())
            }
            .buttonStyle(LiquidPressStyle())
            HStack(spacing: 8) {
                // A session that already happened, for one the strap missed or that was forgotten.
                Button { addingWorkout = true } label: {
                    chipLabel("Add workout", "plus")
                }
                .buttonStyle(.plain)
                quickChip("Live", "heart.fill", MoreDestination.live)
            }
        }
    }

    private func quickChip(_ title: LocalizedStringKey, _ image: String, _ destination: MoreDestination) -> some View {
        NavigationLink(value: destination) { chipLabel(title, image) }
            .buttonStyle(.plain)
    }

    /// The prototype's quick-start chip: a light glass capsule with a dark icon and title.
    private func chipLabel(_ title: LocalizedStringKey, _ image: String) -> some View {
        Label(title, systemImage: image)
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(ForgeColor.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 46)
            .background(Capsule().fill(ForgeColor.card.opacity(0.75)))
    }

    // MARK: The week

    /// "Your week": the week's training goals with a link to all goals.
    private var yourWeek: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Your week", link: "Goals", route: TabRoute.goals)
            weekHero.forgeCard(radius: ForgeRadius.card, padding: 16)
            GoalsContextCard(context: .training)
            // Under the goals, as the plan decided (Q33): an own weekly goal comes first.
            if let guidance = repo.trainingGuidance { ForgeEnoughWeekCard(guidance: guidance) }
        }
    }

    private func sectionHeader<R: Hashable>(_ title: LocalizedStringKey, link: LocalizedStringKey, route: R) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
            Spacer()
            NavigationLink(value: route) {
                Text(link).font(.system(.subheadline)).foregroundStyle(ForgeColor.trainingAccent)
            }
        }
        .padding(.horizontal, 4).padding(.top, 12)
    }

    // MARK: Routines

    @ViewBuilder private var routines: some View {
        if hub.loaded, !hub.plan.routines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Routines").font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    Spacer()
                    NavigationLink(value: MoreDestination.training) {
                        Text("All").font(.system(.subheadline)).foregroundStyle(ForgeColor.trainingAccent)
                    }
                }
                .padding(.horizontal, 4).padding(.top, 12)
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(hub.plan.routines) { routine in
                            Button { session.requestStrength(routines: [routine]) } label: {
                                routineCard(title: routine.title,
                                            subtitle: String(localized: "\(routine.exercises.count) exercises"),
                                            systemImage: "dumbbell.fill",
                                            muscles: TrainingMuscleProjection.routine(routine, exercises: hub.exerciseById))
                            }
                            .buttonStyle(LiquidPressStyle())
                            .accessibilityLabel(Text("Start \(routine.title)"))
                        }
                        if coachFeatureEnabled {
                            Button {
                                onAsk(String(localized: "Help me create a new strength routine that fits my week and my goals."))
                            } label: {
                                routineCard(title: String(localized: "Create with the coach"),
                                            subtitle: String(localized: "from your goals"),
                                            systemImage: "wand.and.stars")
                            }
                            .buttonStyle(LiquidPressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    /// Every routine in one light wash of Effort, the tab's colour: the title tells them apart.
    /// `muscles` lights the card's figure with what the routine trains; without it the card falls back
    /// to the glowing disc, which is all a routine with no mapped exercises can honestly show.
    private func routineCard(title: String, subtitle: String, systemImage: String,
                             muscles: [String: Double] = [:]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if muscles.values.contains(where: { $0 > 0 }) {
                // The routine's own picture: the body it works, in the training colour. It is the card's
                // subject, so it takes the room a subject gets.
                TrainingMusclePicture(values: muscles, showsBack: true, height: CoachPictureSize.medium)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                CoachPicture(main: systemImage, accentA: "flame.fill", accentB: "sparkle", tint: ForgeColor.trainingData)
                    .frame(width: CoachPictureSize.small, height: CoachPictureSize.small)
                    .padding(.leading, -4)
            }
            Spacer(minLength: 4)
            Text(title)
                .font(.system(.callout, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(subtitle).font(.system(.caption)).foregroundStyle(ForgeColor.secondary).lineLimit(1)
        }
        .padding(14)
        .frame(width: 150, height: 158, alignment: .topLeading)
        .background(ForgeCardSurface(radius: ForgeRadius.inner))
    }

    // MARK: Recent

    @ViewBuilder private var recentActivities: some View {
        let rows = Array(recent.prefix(5))
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent activities").font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                Spacer()
                NavigationLink(value: ForgeRoute.workouts) {
                    Text("All").font(.system(.subheadline)).foregroundStyle(ForgeColor.trainingAccent)
                }
            }
            .padding(.horizontal, 4).padding(.top, 12)
            if rows.isEmpty, recentLoaded {
                Text("Workouts you record or import appear here.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).padding(.horizontal, 4)
            } else {
                ForgeGroup {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        if index > 0 { ForgeRowDivider() }
                        HStack(spacing: 0) {
                            NavigationLink(value: ForgeRoute.workout(startTs: row.startTs, sport: row.sport)) {
                                workoutRow(row)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { ForgeWorkoutMenuItems(row: row, edit: { editing = $0 }) }
                            // Visible, as in the shipped list: the redesign had no way to delete from here.
                            ForgeWorkoutActionsButton(row: row).padding(.trailing, 4)
                        }
                    }
                }
            }
        }
    }

    /// One session: its sport icon in a tinted circle, name, when and how long, and its Effort.
    private func workoutRow(_ row: WorkoutRow) -> some View {
        let tint = AppleInspiredColors.role(forSport: row.sport).color
        return HStack(spacing: 12) {
            // The list rows' one mark: the sport's symbol alone in its colour (design review 2026-11-28).
            WorkoutTypeIcon(workoutType: row.sport, size: 20, weight: .semibold, color: tint)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                // Two lines each, so a long name or a distance is not cut ("Funktionelles Krafttraini…",
                // "10,1…"), design critique 2026-11-28.
                Text(Repository.sessionName(row, titles: repo.sessionTitles))
                    .font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text).lineLimit(2)
                Text(detail(row)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            if let strain = row.strain {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(ForgeToday.effortText(strain, scale: effortScale))
                        .font(ForgeFont.figure(19)).foregroundStyle(ForgeColor.text)
                    Text(DomainTheme.effort.productName).font(.system(.caption2)).foregroundStyle(ForgeColor.secondary)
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
        parts.append(String(localized: "\(Int(secs / 60)) min"))
        if let dm = row.distanceM, dm > 0 { parts.append(UnitFormatter.distanceFromMeters(dm, system: distanceSystem)) }
        return parts.joined(separator: " · ")
    }

    // MARK: Analysis and tools

    /// The two pages for understanding (design round 2026-12-02), then the deep pages. Training Load reads the week's
    /// load; Fitness & progress reads what it builds.
    private var analysis: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeSectionTitle(title: "Analysis")
            ForgeGroup {
                NavigationLink(value: TabRoute.trainingLoad) {
                    ForgeRow(systemImage: "chart.bar.fill", tint: .red, title: String(localized: "Training Load"),
                             subtitle: String(localized: "Both lanes against your usual"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: ForgeRoute.fitnessProgress) {
                    ForgeRow(systemImage: "chart.line.uptrend.xyaxis", tint: ForgeColor.charge,
                             title: TrainingFlagshipText.fitnessProgress,
                             subtitle: TrainingFlagshipText.fitnessProgressCaption, plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: ForgeRoute.strength) {
                    ForgeRow(systemImage: "dumbbell.fill", tint: .orange, title: String(localized: "Strength"),
                             subtitle: String(localized: "Exercises, volume and muscle groups"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: TabRoute.cardio) {
                    ForgeRow(systemImage: "figure.run", tint: .green, title: String(localized: "Cardio"),
                             subtitle: String(localized: "Runs, rides, swims and rows"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: TabRoute.goals) {
                    ForgeRow(systemImage: "flag.fill", tint: .blue, title: String(localized: "Goals"),
                             subtitle: String(localized: "This week, this month, long term"), plainMark: true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeSectionTitle(title: "Tools")
            ForgeGroup {
                NavigationLink(value: ForgeRoute.weekPlan) {
                    ForgeRow(systemImage: "calendar.day.timeline.left", tint: ForgeColor.trainingAccent, title: String(localized: "This week's plan"),
                             subtitle: String(localized: "Done and planned, day by day"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: MoreDestination.training) {
                    ForgeRow(systemImage: "calendar", tint: ForgeColor.trainingAccent, title: String(localized: "Plan and library"),
                             subtitle: String(localized: "Schedule, routines, imports, past sessions"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: MoreDestination.intervals) {
                    ForgeRow(systemImage: "timer", tint: .orange, title: String(localized: "Interval timer"),
                             subtitle: String(localized: "Rounds and breaks"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                NavigationLink(value: MoreDestination.breathe) {
                    ForgeRow(systemImage: "wind", tint: .teal, title: String(localized: "Breathe"),
                             subtitle: String(localized: "Guided breathing"), plainMark: true)
                }
                ForgeRowDivider(inset: 56)
                Button { settingsOpen = true } label: {
                    ForgeRow(systemImage: "gearshape.fill", tint: .gray, title: TrainingFlagshipText.trainingSettings,
                             subtitle: TrainingFlagshipText.trainingSettingsCaption, plainMark: true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Load

    private func load(force: Bool = false) async {
        await hub.load(repo: repo, session: session, weekStartsOn: weekStart, force: force)
        recent = (await repo.workoutRows(days: 30, reconcileHrCap: 0)).sorted { $0.startTs > $1.startTs }
        recentLoaded = true
    }
}
#endif
