#if os(iOS)
import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics
import WhoopStore
import StrandCore

/// Routes that only exist in the redesign. Registered on the redesign's tab stacks next to `TabRoute`. `Codable` so a
/// tab's open page survives a restart (`ForgeShellMemory`).
enum ForgeRoute: Hashable, Codable {
    case charge
    /// Effort as the Today ring shows it, with the Charge its target comes from.
    /// `charge` is today's own Charge, nil when the ring carries an earlier night's: a carried night sets no target.
    case effort(stored: Double?, charge: Double?, notKept: NotKeptAcrossLaunch = .init())
    /// Rest as the ring shows it, with whose night it is when it is carried.
    case rest(Double?, carriedCaption: String? = nil, notKept: NotKeptAcrossLaunch = .init())
    /// A score page opened on a past day ("yyyy-MM-dd"), from Trends and the weekly report.
    case scoreDay(ScoreDay.Kind, day: String)
    /// A past day's three scores, readings and workouts, from the date in Today's header.
    case day(String)
    case weeklyReport
    /// Training › Strength and its body map.
    case strength
    case muscles
    case workouts
    case weekPlan
    case search
    /// The redesigned AgeLess page. Routing this case to `AgeLessScreen()` restores the shipped page.
    case ageless
    /// Each vital on its band against the wearer's usual (it was the Health tab's "Heart and vitals" area page).
    case vitalBands
    /// One logged strength session, opened from the Strength page's recent list.
    case strengthSession(workoutId: String)
    /// Letters from the coach and app messages, one inbox (the bell's sheet, as a page for search).
    case inbox
    /// One workout's detail page, straight from a list (the shipped route goes through the old list first).
    case workout(startTs: Int, sport: String)
    /// The cycle page: dial, logging, phase cards, nightly temperature and calendar.
    case cycle
    /// The food log for a day (decision 2026-11-08).
    case food
    /// The food log with its add sheet open: Today's Log sheet and the Health card's button.
    case foodAdd(notKept: NotKeptAcrossLaunch = .init())
    /// Training › Fitness & progress: what the training builds (design round 2026-12-02).
    case fitnessProgress
    /// The jet-lag plan: a trip's days of light and sleep, or the form for one ahead (Forge wave 2).
    case jetLag
    /// What a workout, the coach or an offer changed in the training plan, each with its undo.
    case strengthChanges
    /// Strength beside running or cycling, by the distance to the race.
    case enduranceStrength
    /// The followed Studio plan, or the way to one.
    case trainingStudio
    /// The race of the followed plan, or the way to one.
    case race
    /// Every exercise with its figure, instructions and records.
    case exercises
    /// Trends, the weekly report and every measure side by side: the page behind Health's "History and comparison".
    case history
    /// Everything about the stored data: bringing in, backing up, taking along or deleting, privacy.
    case data
    /// The pages behind Data and You that have no route of their own elsewhere.
    case sourceChoice, exportAll, storage, deleteAll, yourData, learned, achievements
    /// What the short setup left for later, and the ready looks it offers.
    case finishSetup, readyLooks
    /// What is still coming in the first weeks (`WhatIsComing`), opened from its message on Today.
    case whatIsComing
    /// What a person has to want first, each with its switch and its lock.
    case extras
    /// The pages of round B. Each is filled by its package; `PageReady` says which can already be found.
    case programmes, movementCheck
    /// One ready programme, by its id.
    case programme(String)
    case daySession, runWalk, planPause, speed, heat, strengthTest, ways, planRoute, privatePlaces, newRoutes, yearInSport
    case mealPlan, shoppingList, labReport, ageSliders, strapHelp, forgecore
    /// The record in reach today, skills step by step, repetitions in between.
    case recordDay, skillLadders, repCounter
    /// The private pages. They open behind their switch and their lock.
    case sober, medication, bodyScan
}

extension View {
    func forgeRouteDestinations(coach: AICoachEngine, onAsk: @escaping (String) -> Void) -> some View {
        navigationDestination(for: ForgeRoute.self) { route in
            switch route {
            case .charge: ForgeScoreDayHost(kind: .charge) { ForgeChargeDetailView(onAsk: onAsk) }
            // Opened without the ring's figure (a tile, a link), the page reads it the way Today's ring does.
            case .effort(nil, _, _): ForgeScoreDayHost(kind: .effort) { ForgeScoreToday(kind: .effort, onAsk: onAsk) }
            case .rest(nil, _, _): ForgeScoreDayHost(kind: .rest) { ForgeScoreToday(kind: .rest, onAsk: onAsk) }
            case .effort(let stored, let charge, _):
                ForgeScoreDayHost(kind: .effort) { ForgeEffortDetailView(effortStored: stored, charge: charge, onAsk: onAsk) }
            case .rest(let rest, let caption, _):
                ForgeScoreDayHost(kind: .rest) { ForgeRestDetailView(rest: rest, carriedCaption: caption, onAsk: onAsk) }
            case .scoreDay(let kind, let day):
                ForgeScoreDayHost(kind: kind, day: day) { ForgeScoreToday(kind: kind, onAsk: onAsk) }
            case .day(let day): ForgeTodayDayPage(day: day)
            case .weeklyReport: ForgeWeeklyReportView(onAsk: onAsk, coach: coach)
            case .strength: ForgeStrengthView()
            case .strengthChanges: StrengthChangesView()
            case .enduranceStrength: StrengthEnduranceView()
            case .muscles: ForgeMusclesView()
            case .workouts: ForgeWorkoutsView()
            case .weekPlan: ForgeWeekPlanView(onAsk: onAsk)
            case .search: ForgeSearchView()
            case .ageless: ForgeAgeLessView()
            case .vitalBands: ForgeVitalBandsPage()
            case .strengthSession(let id): ForgeStrengthSessionHost(workoutId: id)
            case .inbox: ForgeInboxPage()
            case .workout(let startTs, let sport): ForgeWorkoutDetailHost(startTs: startTs, sport: sport)
            case .cycle: ForgePrivateGate(area: .cycle) { ForgeCycleView() }
            case .food: ForgeFoodView(onAsk: onAsk)
            case .foodAdd: ForgeFoodView(onAsk: onAsk, opensAdd: true)
            case .fitnessProgress: TrainingLoadView(page: .fitness)
            case .jetLag: ForgeJetLagView()
            case .trainingStudio: StudioHomePage(kind: .studio, onAsk: onAsk)
            case .race: StudioHomePage(kind: .race, onAsk: onAsk)
            case .exercises: ForgeExercisesPage()
            case .history: ForgeHistoryPage()
            case .data: ForgeDataPage()
            case .sourceChoice: ForgeDevicesSourcesView()
            case .exportAll: ExportEverythingView()
            case .storage: StorageView()
            case .deleteAll: DeleteEverythingView()
            case .yourData: YourDataView()
            case .learned: LearnedAboutYouView()
            case .achievements: GoalBadgesView()
            case .finishSetup: ForgeFinishSetupPage()
            case .readyLooks: ForgeReadyLooksView()
            case .whatIsComing: ForgeWhatIsComingPage()
            case .extras: ForgeExtrasPage()
            case .programmes: ForgeProgrammesPage()
            case .programme(let id): ForgeProgrammePage(id: id)
            case .movementCheck: ForgeMovementCheckPage()
            case .daySession: ForgeDaySessionPage()
            case .runWalk: ForgeRunWalkPage()
            case .planPause: ForgePlanPausePage()
            case .speed: ForgeSpeedPage()
            case .heat: ForgeHeatPage()
            case .strengthTest: StrengthTestWeekPage()
            case .ways: ForgeWaysPage()
            case .planRoute: PlanRoutePage()
            case .privatePlaces: ForgePrivatePlacesPage()
            case .newRoutes: ForgeNewRoutesPage()
            case .yearInSport: ForgeYearInSportPage()
            case .mealPlan: ForgeMealPlanPage()
            case .shoppingList: ForgeShoppingListPage()
            case .labReport: ForgeLabReportPage()
            case .sober: ForgeSwitchedPage(area: .sober) { ForgeSoberPage() }
            case .medication: ForgeSwitchedPage(area: .medication) { ForgeMedicationPage() }
            case .ageSliders: ForgeAgeSlidersPage()
            case .forgecore: ForgeDayBatteryPage()
            case .bodyScan: ForgeSwitchedPage(area: .bodyScan) { ForgeBodyScanPage() }
            case .recordDay: ForgeRecordDayPage()
            case .skillLadders: ForgeSkillLaddersPage()
            case .repCounter: ForgeRepCounterPage()
            case .strapHelp: ForgePlainPage(title: AppPages.title(.strapHelp), tab: .today) { StrapHelpList() }
            }
        }
    }
}

/// The redesign's Charge page: the ring, "Why N %?" with every driver against the wearer's own usual,
/// the last 14 days, and how Charge is made. The drivers are `ChargeBreakdownFormat.compute`, the SAME
/// composition the shipped Today's breakdown sheet reads, against the SAME row the ring shows.
struct ForgeChargeDetailView: View {
    /// How sure the breakdown is, in words: the shipped chip abbreviates it ("REL.", "EST.").
    static func confidenceWord(_ c: ScoreConfidence) -> String {
        switch c {
        case .calibrating: return String(localized: "Getting to know you")
        case .building: return String(localized: "Still building")
        case .solid: return String(localized: "Reliable")
        }
    }

    var onAsk: (String) -> Void = { _ in }

    @EnvironmentObject private var repo: Repository
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    @AppStorage(ScoreRingStyle.storageKey) private var ringStyleRaw = ScoreRingStyle.followsTheme
    /// Today's Rest from what the repository holds, read directly so the breakdown draws with it on the first frame.
    private var rest: Double? {
        DashboardRestScore.value(day: todayKey, days: repo.days, importedSleep: repo.importedSleep, restTraits: repo.restTraits)
    }
    @State private var scrolledPast = false

    private var todayKey: String { Repository.logicalDayKey(Date()) }
    private var displayDay: DailyMetric? {
        repo.today ?? repo.days.last(where: { $0.day == todayKey })
    }
    private var display: ChargeDisplay {
        ChargeDisplay.resolve(days: repo.days, displayDay: displayDay, selectedDayKey: todayKey, isToday: true)
    }
    /// The row the ring shows: today's own, else the carried last-scored night.
    private var row: DailyMetric? {
        let calibrating: Bool = { if case .calibrating = display { return true } else { return false } }()
        // Never a night from before a recalibration, as the ring's own carry (`TodaySnapshot.recalibrationFloor`).
        return CarriedRecovery.lastScored(days: repo.days, selectedDayKey: todayKey, isToday: true,
                                          todayScored: displayDay?.recovery != nil, isCalibrating: calibrating,
                                          notBefore: TodaySnapshot.storedRecalibrationFloor()) ?? displayDay
    }

    /// The night's figure for a driver, read from a day row, by the driver's label.
    static func driverFigure(_ label: String, _ d: DailyMetric) -> Double? { ScoreDay.figure(label, d) }

    /// A driver's usual range, the one its own page and the Health tab show (`ScoreDay.usualRange`), and the night's
    /// figure placed on a track around it. Nil until the usual is known, where the row keeps its single usual value.
    private func usualRange(_ label: String) -> (text: String, position: Double, band: ClosedRange<Double>)? {
        guard let row else { return nil }
        return Self.usualRange(label, row: row, days: repo.days)
    }

    /// The same range for any screen that shows a driver (Today's morning report and notices read it here,
    /// so the two can never place a night differently).
    static func usualRange(_ label: String, row: DailyMetric, days: [DailyMetric])
        -> (text: String, position: Double, band: ClosedRange<Double>)? {
        guard let value = Self.driverFigure(label, row) else { return nil }
        guard let q = ScoreDay.usualRange(label, row: row, days: days) else { return nil }
        let placed = ForgeToday.place(value, low: q.lowerBound, high: q.upperBound)
        let decimals = label == "Resting heart rate" || label == "Heart rate variability" ? 0 : 1
        func f(_ x: Double) -> String {
            x.formatted(.number.precision(.fractionLength(decimals)).locale(AppLanguage.activeLocale))
        }
        let unit: String = switch label {
        case "Heart rate variability": " ms"
        case "Resting heart rate": " bpm"
        case "Respiratory rate": " /min"
        default: " °C"
        }
        let span = String(localized: "\(f(q.lowerBound)) to \(f(q.upperBound))")
        return (String(localized: "usually \(span + unit)"), placed.position, placed.band)
    }

    var body: some View {
        let pct = display.pct
        let breakdown = ChargeBreakdownFormat.compute(row: row, baselines: repo.chargeBaselines(forDay: row?.day), restScore: rest)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Which night the score is from, in the overline as Effort ("Today") and Rest ("Last night")
                // name theirs; a carried score names its date there instead of again under the ring.
                ForgeDetailHeader(overline: display.carriedCaption ?? String(localized: "Last night"),
                                  title: DomainTheme.charge.productName, scrolledPast: $scrolledPast)
                VStack(spacing: 10) {
                    OrganicScoreHeroClock(dataReady: true) { frame in
                        ScoreRing(
                            model: OrganicScoreVisualModel.resolve(metric: .charge, value: pct, scaleMaximum: 100),
                            tint: ForgeScoreTint.living(.charge, score: pct),
                            score: pct, decimals: 0, frame: frame, diameter: 170, hitDiameter: 170, namesBand: false)
                            .frame(width: 170, height: 170)
                    }
                    // The band's colour, as Today's ring draws the same figure (`ForgeScoreTint`).
                    ForgeScoreCaption(name: DomainTheme.charge.productName,
                                      tint: ForgeScoreTint.shown(.charge, score: pct, style: ScoreRingStyle.resolve(ringStyleRaw)),
                                      detail: pct.map { ChargeBand.of(score: $0).word.lowercased(with: AppLanguage.activeLocale) })
                    MetricUsualLine(text: MetricUsual.sentence(latest: pct, readings: repo.days.compactMap { d in d.recovery.map { (d.day, $0) } }, key: "recovery") {
                        "\(Int($0.rounded())) %"
                    })
                    // Only today's own Charge sets today's target; a carried one names its night in the overline.
                    if let target = TodaySnapshot.effortTarget(advice: repo.trainingGuidance?.advice.effortTarget,
                                                               ownCharge: display.carriedCaption == nil ? pct : nil) {
                        let t = ForgeToday.targetText(target, scale: UnitPrefs.currentEffortScale())
                        Text("Today's Effort target: \(t.low) to \(t.high).")
                            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.effortInk)
                            .legibleOnPhoto()
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity)

                ForgeIllnessBlock()

                if let breakdown {
                    HStack(alignment: .firstTextBaseline) {
                        Text(pct.map { value -> LocalizedStringKey in
                            let figure = "\(Int(value.rounded())) %"
                            return "Why \(figure)?"
                        } ?? "What shaped it")
                            .font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                        Spacer()
                        ForgeBadge(text: Self.confidenceWord(breakdown.confidence), tone: .neutral)
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(breakdown.drivers.enumerated()), id: \.offset) { index, driver in
                            if index > 0 { Rectangle().fill(ForgeColor.separator).frame(height: 0.5) }
                            let range = usualRange(driver.label)
                            ForgeWhyRow(label: driver.label, value: ForgeToday.driverValue(driver.valueText), delta: driver.deltaPoints,
                                        usual: range?.text ?? (driver.baselineText.isEmpty ? nil : ForgeToday.driverUsual(driver.baselineText)),
                                        track: range.map { ($0.position, nil) }, band: range?.band)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(ChargeBreakdownFormat.driverAccessibilityLabel(driver)))
                        }
                    }
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                } else if case .calibrating(let nights) = display {
                    ForgeTabHero(overline: ChargeBreakdownFormat.calibrationProgress(banked: nights, seed: Baselines.minNightsSeed),
                                 headline: ChargeBreakdownFormat.calibrationCountdown(nightsRemaining: max(0, Baselines.minNightsSeed - nights)))
                }

                if coachFeatureEnabled {
                    HStack(spacing: 8) {
                        ForgeChip(title: String(localized: "What can I improve?")) {
                            onAsk(String(localized: "Look at what shaped my Charge today and tell me the one thing I could improve."))
                        }
                    }
                }

                ForgeScoreTrend(title: String(localized: "Your days"),
                                points: repo.days.compactMap { d in d.recovery.map { (d.day, $0) } },
                                maxValue: 100, tint: ForgeColor.charge, bars: false,
                                history: TabRoute.metric(HeroRingMetric.charge), loading: !repo.loaded)

                ForgeExplainer(title: "How Charge is made", means: MetricMeaningText.text("recovery")?.means,
                               text: "Charge compares last night's heart rate variability, resting heart rate, breathing, skin temperature and sleep with your own usual values. Everything is calculated on this iPhone.") { ExplainerScoreInputs.charge }
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .today))
        .forgeDetailBar(title: DomainTheme.charge.productName, showsTitle: scrolledPast)
    }
}
#endif
