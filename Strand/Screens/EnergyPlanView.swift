import SwiftUI
import StrandCore
import StrandAnalytics
import StrandDesign
import WhoopStore

// MARK: - Energy — two pages, because they answer two different questions
//
// One page says what a published formula PREDICTS for a body like this. The other says what this
// wearer's own data MEASURED. They are not two opinions on one number; they are two different
// questions, and the spread between their answers is the honest output.
//
// Nobody can say how accurately a wearable measures. So this screen refuses to print a single
// maintenance figure and prints a corridor with named sources instead — and it refuses to call a
// mostly-modelled average "measured", because a thirty-day mean of which most days came from a step
// estimate is a formula calculation with extra steps.
//
// It computes no burn of its own. See `EnergyPlanModel`.
// Analysis migration required: no. The icon, tint, macro-chip and callout treatment below changes
// presentation only; all nutrition precedence and energy calculations remain unchanged.

struct EnergyPlanView: View {
    @FollowsSettings(
        EnergyPlanStore.formulaLogKey, EnergyPlanStore.measuredRateKey,
        NutritionSourcePreferences.preferredHealthSourceKey) private var followed
    /// The weekly rate follow Settings › Units; observed so a switch redraws it.
    @AppStorage(UnitPrefs.systemKey) private var bodyUnitsRaw = UnitSystem.metric.rawValue
    private var bodyUnits: UnitSystem { UnitSystem(rawValue: bodyUnitsRaw) ?? .metric }
    /// The diet plan, which sets the pace while it runs (`FoodGoalAuthority`): the rate below is locked then.
    @AppStorage(DietPlan.storageKey) private var dietPlanRaw = ""
    @EnvironmentObject var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    #if os(iOS)
    @EnvironmentObject private var health: HealthKitBridge
    #endif

    @StateObject private var model = EnergyPlanModel()

    @State private var page: Page = .measured
    @State private var infoTopic: InfoTopic?
    @State private var switching: BasalFormula?
    @State private var enteringIntake = false
    /// What is being typed into today's intake field, as text: an empty field is not zero calories,
    /// and a `Double` binding cannot tell the two apart.
    @State private var todayIntakeDraft = ""
    @State private var intakeSaveState: IntakeSaveState = .idle
    @State private var nutritionSources = NutritionSourcePreferences.availableHealthSources
    @FocusState private var intakeFieldFocused: Bool
    @State private var onboarding = false

    /// Which route's workings are shown below the corridor. Chosen by tapping that route's row —
    /// the labels and `CaseIterable` went with the segmented control that used to offer it.
    private enum Page {
        case calculated, measured
    }

    private enum IntakeSaveState: Equatable {
        case idle, saving, saved, failed
    }

    private struct InfoTopic: Identifiable {
        let topic: EnergyPlanWords.Topic
        var id: String { topic.rawValue }
    }

    @State private var pageTop = PageTop()

    private var analyticsProfile: UserProfile { Repository.analyticsProfile(profile) }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.gap) {
                HStack {
                    // The new design's page head, as on Strength and Cardio.
                    if NoopVisualStyle.skin == .forge {
                        Text("Energy plan").font(StrandFont.title1).foregroundStyle(StrandPalette.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        SectionHeader("Energy", overline: "Planning")
                    }
                    Spacer()
                    Button { onboarding = true } label: {
                        Label("How this works", systemImage: "questionmark.circle")
                            .font(StrandFont.subhead)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(StrandPalette.metricCyan)
                }
                corridorCard
                // Today's balance sits directly under the corridor because it is the only thing on
                // this page that is actionable TODAY. Everything below it is reference: how each of
                // the three routes arrives at its number, looked up on the day someone doubts one.
                todayBalanceCard
                // No segmented control any more. The corridor's own rows choose what is shown below
                // — the switch was a second, unlabelled copy of the same three-way choice, and it
                // hid whichever half of the answer you were not looking at.
                switch page {
                case .calculated: calculatedPage
                case .measured:   measuredPage
                }
                planCard
                #if os(iOS)
                NavigationLink(value: TabRoute.energy) {
                    NoopCard {
                        HStack {
                            Label("Energy today", systemImage: "flame").font(StrandFont.headline)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Spacer(minLength: NoopMetrics.space2)
                            Image(systemName: "chevron.right").font(StrandFont.caption.weight(.semibold))
                                .foregroundStyle(StrandPalette.textTertiary).accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(.plain)
                #endif
                DemoScrollBottomAnchor()
            }
            .padding(NoopVisualStyle.skin == .forge ? NoopMetrics.screenPadding : NoopMetrics.gap)
            .pageTopColumn(pageTop)
        }
        #if os(iOS)
        .modifier(StatusBarContentFade())
        #endif
        .pageTopBar(Text("Energy plan"), pageTop)
        .forgeScreenBackground()
        .task {
            await model.load(repo: repo, profile: analyticsProfile)
            nutritionSources = NutritionSourcePreferences.availableHealthSources
            // Shown once, unprompted. After that it stays reachable from the header — an explanation
            // people want again later is worse than useless if it can only be seen before they had
            // any reason to care.
            #if DEBUG
            let skipOnboarding = CommandLine.arguments.contains("--demo-skip-energy-onboarding")
            #else
            let skipOnboarding = false
            #endif
            if !EnergyOnboarding.hasSeen && !skipOnboarding { onboarding = true }
            await scrollToDemoBottom(proxy)
        }
        .sheet(isPresented: $onboarding) {
            EnergyOnboardingFlow(model: model, profile: analyticsProfile) {
                Task { await model.load(repo: repo, profile: analyticsProfile) }
            }
        }
        .sheet(item: $infoTopic) { infoSheet($0) }
        .sheet(item: $switching) { formula in
            FormulaSwitchSheet(model: model, target: formula, profile: analyticsProfile) {
                // The whole history is computed with the new formula: re-price the strap model's
                // stored basal over the window it keeps, and let every energy surface redraw.
                repo.scheduleEnergyRefresh(coveringStart: 0)
                await model.load(repo: repo, profile: analyticsProfile)
            }
        }
        .sheet(isPresented: $enteringIntake) {
            IntakeEntrySheet { entry in
                let saved = await repo.recordManualNutrition(entry)
                if saved { await model.load(repo: repo, profile: analyticsProfile) }
                return saved
            }
        }
        }
    }

    // MARK: - The corridor

    private var corridorCard: some View {
        let corridor = model.corridor(profile: analyticsProfile)
        return NoopCard(tint: StrandPalette.metricAmber) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                energyHeader("How much you burn a day", overline: "Three routes",
                             icon: "flame.fill", tint: StrandPalette.metricAmber,
                             info: .corridor)
                CorridorBar(entries: corridorEntries(corridor))
                corridorRow(String(localized: "Formula"), corridor.formulaKcal,
                            note: String(localized: "from your height, weight and age"),
                            icon: "function", tint: StrandPalette.metricAmber, page: .calculated)
                corridorRow(String(localized: "Your band"), corridor.measuredKcal,
                            note: qualityNote,
                            icon: "sensor.tag.radiowaves.forward.fill",
                            tint: StrandPalette.metricCyan, page: .measured)
                corridorRow(String(localized: "Food and scale"), corridor.balanceKcal,
                            note: balanceNote,
                            icon: "scalemass.fill", tint: StrandPalette.metricPurple, page: .measured)
                if let spread = corridor.spreadKcal {
                    Divider().background(StrandPalette.hairline)
                    Text("The three land \(Int(spread.rounded())) kcal apart. Work with that range, not with one number.")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Only one route has data so far. Give the others a couple of weeks.")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Built stepwise rather than as one literal: the nested optional-map-into-array form timed the
    /// Swift 5 type checker out, the same trap `EnergySeries`' calibration grouping documents.
    private func corridorEntries(_ corridor: EnergyCorridor) -> [CorridorBar.Entry] {
        var entries: [CorridorBar.Entry] = []
        if let value = corridor.formulaKcal {
            entries.append(.init(id: "formula", value: value, color: StrandPalette.metricAmber))
        }
        if let value = corridor.measuredKcal {
            entries.append(.init(id: "measured", value: value, color: StrandPalette.metricCyan))
        }
        if let value = corridor.balanceKcal {
            entries.append(.init(id: "balance", value: value, color: StrandPalette.metricPurple))
        }
        return entries
    }

    /// One route, and the way into what it rests on.
    ///
    /// Tapping it opens the section that explains that route rather than scrolling for it. This is
    /// what replaced the segmented control: the choice was already on screen three times over, in
    /// the bar, in these rows and in the switch, and only the switch decided anything.
    private func corridorRow(_ label: String, _ value: Double?, note: String?,
                             icon: String, tint: Color, page target: Page) -> some View {
        Button {
            page = target
        } label: {
            corridorRowLabel(label, value, note: note, icon: icon, tint: tint)
        }
        .buttonStyle(.plain)
    }

    private func corridorRowLabel(_ label: String, _ value: Double?, note: String?,
                                  icon: String, tint: Color) -> some View {
        HStack(alignment: .center, spacing: NoopMetrics.space2) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill((value == nil ? StrandPalette.textTertiary : tint).opacity(0.14))
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(value == nil ? StrandPalette.textTertiary : tint)
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textPrimary)
                if let note {
                    Text(note).font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
            Spacer()
            Text(value.map { "\(Int($0.rounded())) kcal" } ?? "—")
                .font(StrandFont.number(20))
                .foregroundStyle(value == nil ? StrandPalette.textTertiary : StrandPalette.textPrimary)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(StrandPalette.textTertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private var qualityNote: String { EnergyPlanWords.quality(model.burn) }

    private var balanceNote: String? {
        guard let balance = model.balance else {
            return String(localized: "needs ~2 weeks of food logs and weigh-ins")
        }
        return String(localized: "\(balance.intakeDays) days logged out of \(balance.windowDays)")
    }

    // MARK: - Page A

    private var calculatedPage: some View {
        NoopCard(tint: StrandPalette.metricAmber) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                energyHeader("From a published formula", overline: "Calculated",
                             icon: "function", tint: StrandPalette.metricAmber,
                             info: .pal)
                if let basal = model.basalRate(model.currentFormula, profile: analyticsProfile) {
                    HStack {
                        Text("Basal rate").font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Spacer()
                        Text("\(Int(basal.rounded())) kcal/day").font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    Text(formulaName(model.currentFormula))
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                } else {
                    Text("Add your height and weight to calculate a basal rate.")
                        .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                }

                Divider().background(StrandPalette.hairline)
                Text("How active is an ordinary day?")
                    .font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                // `.menu`, not `.segmented`: five labels do not fit a segmented control on a phone,
                // and they overflow outright at larger text sizes — the same failure `SettingsView`
                // documents for its own five-option row (#43). A menu is a compact button that fits
                // any label length in any language.
                Picker("Activity", selection: $model.activity) {
                    ForEach(ActivityLevel.allCases, id: \.self) { level in
                        Text("\(activityName(level))  ×\(level.factor.formatted())").tag(level)
                    }
                }
                .pickerStyle(.menu)
                Text("These steps are conventions, not measurements — nobody's day is exactly ×\(model.activity.factor.formatted()). Which is why the figure below is a prediction, not a reading.")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().background(StrandPalette.hairline)
                formulaPicker
            }
        }
    }

    private var formulaPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Basal formula").font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textPrimary)
                Spacer()
                Button { infoTopic = InfoTopic(topic: .formula) } label: {
                    Image(systemName: "info.circle").foregroundStyle(StrandPalette.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("What this means"))
            }
            ForEach(BasalFormula.allCases, id: \.self) { formula in
                Button {
                    // A measured rate can be entered again while it is the formula in use.
                    if (formula != model.currentFormula || formula.needsMeasurement), model.isAvailable(formula) {
                        switching = formula
                    }
                } label: {
                    HStack {
                        Image(systemName: formula == model.currentFormula
                              ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(formula == model.currentFormula
                                             ? StrandPalette.metricCyan : StrandPalette.textTertiary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(formulaName(formula)).font(StrandFont.subhead)
                                .foregroundStyle(model.isAvailable(formula)
                                                 ? StrandPalette.textPrimary
                                                 : StrandPalette.textTertiary)
                            if formula.needsMeasurement {
                                Text(measuredLine)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else if formula.needsBodyFat, model.bodyFatToday == nil {
                                Text("Needs a body-fat reading")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textTertiary)
                            } else if let offer = EnergyPlanWords.offer(formula, current: model.currentFormula,
                                                                        bodyFat: model.bodyFatToday) {
                                Text(verbatim: offer.text)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(offer.recommended ? StrandPalette.accent : StrandPalette.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer()
                        if let value = model.basalRate(formula, profile: analyticsProfile) {
                            Text("\(Int(value.rounded()))")
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!model.isAvailable(formula))
            }
            Text(verbatim: EnergyPlanWords.historyNote(everSwitched: EnergyPlanStore.formulaLog.lastSwitchDay != nil))
                .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            if model.currentFormula.needsBodyFat {
                Text("Katch–McArdle uses the body-fat reading in force on each day. Days before your first reading use Mifflin–St Jeor, so the curve steps where your first reading begins.")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Page B

    private var measuredPage: some View {
        NoopCard(tint: StrandPalette.metricCyan) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                energyHeader("What your band recorded", overline: "Your data",
                             icon: "sensor.tag.radiowaves.forward.fill",
                             tint: StrandPalette.metricCyan, info: .quality)
                metricLabel("Average burn", icon: "waveform.path.ecg",
                            tint: StrandPalette.metricCyan)
                Text(model.burn.measuredMeanKcal.map { kcalPerDay($0) }
                     ?? String(localized: "Not enough measured days"))
                    .font(StrandFont.number(26)).foregroundStyle(StrandPalette.textPrimary)
                Text(qualityNote).font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                if !model.burn.composition.isEmpty { compositionRows }

                Divider().background(StrandPalette.hairline)
                HStack {
                    metricLabel("Energy balance", icon: "scalemass.fill",
                                tint: StrandPalette.metricPurple)
                    Spacer()
                    Button { infoTopic = InfoTopic(topic: .balance) } label: {
                        Image(systemName: "info.circle").foregroundStyle(StrandPalette.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("What this means"))
                }
                if let balance = model.balance {
                    Text(kcalPerDay(balance.estimatedDailyKcal))
                        .font(StrandFont.number(26)).foregroundStyle(StrandPalette.textPrimary)
                    Text(verbatim: EnergyPlanWords.balanceRange(balance))
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Most people log 10–30 % less than they eat, which drags this figure down and makes the band look like it is overcounting. Worth checking your diary before you blame the band.")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Needs about two weeks of food logs and regular weigh-ins. You have \(model.intakeDays) so far.")
                        .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let thermic = model.thermicEffectKcal {
                    Divider().background(StrandPalette.hairline)
                    HStack {
                        Label("Digesting food", systemImage: "flame.fill")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.metricAmber)
                        Spacer()
                        Text("≈\(Int(thermic.rounded())) kcal/day").font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textPrimary).monospacedDigit()
                    }
                    Text("Digesting food burns energy too, roughly a tenth of the day, more on a high-protein day. It is already part of the burn figures above, so it is shown here and not added again.")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // NOOP ships no food diary on purpose — that is a separate app, and one that would need
                // a server this project does not have. The intended path is a nutrition app the wearer
                // already uses, synced through Apple Health, so nothing has to be retyped here. The
                // manual entry below stays as a fallback for a day Health did not receive, not as the
                // way this is meant to be used.
                HStack(alignment: .top, spacing: NoopMetrics.space2) {
                    ZStack {
                        Circle().fill(StrandPalette.metricRose.opacity(0.14))
                        Image(systemName: "heart.text.square.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(StrandPalette.metricRose)
                    }
                    .frame(width: 32, height: 32)
                    Text("Calories and macros come from Apple Health — whatever you log in another app counts here on its own.")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(NoopMetrics.space2)
                .background(StrandPalette.surfaceInset,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                nutritionSourcePicker
                Button {
                    enteringIntake = true
                } label: {
                    Label("Add a day by hand", systemImage: "square.and.pencil")
                        .font(StrandFont.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }

    @ViewBuilder private var nutritionSourcePicker: some View {
        if nutritionSources.count > 1 {
            VStack(alignment: .leading, spacing: 4) {
                Picker("Nutrition source", selection: Binding(
                    get: { NutritionSourcePreferences.preferredHealthSourceId ?? "" },
                    set: { newValue in
                        UserDefaults.standard.set(newValue,
                                                  forKey: NutritionSourcePreferences.preferredHealthSourceKey)
                        #if os(iOS)
                        Task {
                            _ = await health.sync()
                            nutritionSources = NutritionSourcePreferences.availableHealthSources
                            await model.load(repo: repo, profile: analyticsProfile)
                        }
                        #endif
                    })) {
                    Text("Choose…").tag("")
                    ForEach(nutritionSources) { source in
                        Text(source.name).tag(source.id)
                    }
                }
                Text("Several apps supplied nutrition data. Choose one so meals are not counted twice.")
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var compositionRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(EnergyPlanWords.composition(model.burn), id: \.name) { entry in
                HStack {
                    Text(verbatim: entry.name).font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                    Spacer()
                    Text(verbatim: "\(entry.days)").font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
            }
        }
    }

    // MARK: - The plan


    // MARK: - Today's balance

    /// Eaten today against what today is on course to cost.
    ///
    /// The page below this one answers the same question over a fortnight of intake and weigh-ins,
    /// which is the right horizon for whether a plan is working and the wrong one for someone who
    /// just logged lunch. This card is the day.
    private var todayBalanceCard: some View {
        NoopCard(tint: StrandPalette.metricPurple) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                energyHeader("Where today lands", overline: "Today",
                             icon: "sun.max.fill", tint: StrandPalette.metricPurple)
                intakeRow
                macroSummary
                if let balance = model.todayBalance {
                    Divider().background(StrandPalette.hairline)
                    verdictRow(balance)
                    row("Burn, projected", kcal(balance.projectedBurnKcal))
                    // The energy plan's own target only while no diet plan sets the pace; the plan's goal is on the
                    // Food page, so it is not shown here a second time.
                    if DietPlan.decode(dietPlanRaw) == nil, let target = model.targetDailyKcal {
                        row("Your target", EnergyPlanWords.signed(target))
                    }
                    Text(verbatim: EnergyPlanWords.footnote(balance))
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let burn = model.todayProjectedBurnKcal {
                    Divider().background(StrandPalette.hairline)
                    row("Projected burn", kcal(burn))
                    Text("Add what you have eaten to see where today lands.")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(alignment: .top, spacing: NoopMetrics.space2) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(StrandPalette.metricPurple)
                            .frame(width: 28, height: 28)
                            .background(StrandPalette.metricPurple.opacity(0.14), in: Circle())
                        Text("No burn forecast yet — the day is still too young to project from. Check back in a few hours.")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// The entry lives here rather than only in the log below: this is the number someone types
    /// daily, and making them scroll past the verdict to reach the field is the friction the whole
    /// card exists to remove. It writes to the same manual source the log does.
    private var intakeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Eaten today", systemImage: "fork.knife").font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                // Placeholder "0" rather than "kcal": the unit is printed beside the field, and a
                // field whose placeholder repeats it reads as two labels and no input.
                TextField("0", text: $todayIntakeDraft)
                    .multilineTextAlignment(.trailing)
                    .font(StrandFont.bodyNumber)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .textFieldStyle(.plain)
                    .frame(width: 72)
                    .focused($intakeFieldFocused)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .onSubmit { submitIntake() }
                Text(verbatim: "kcal").font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    // Without this the unit is compressed into "k / c / al" when the label and the
                    // save button claim the row's width first.
                    .fixedSize()
                }
                .layoutPriority(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(StrandPalette.surfaceInset,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Button(intakeSaveState == .saving ? "Saving…" : "Save") { submitIntake() }
                    .buttonStyle(.borderless)
                    .disabled((Double(todayIntakeDraft.trimmingCharacters(in: .whitespaces)) ?? 0) <= 0
                              || intakeSaveState == .saving)
            }
            if let source = model.todayNutrition.flatMap(EnergyPlanWords.nutritionSource) {
                HStack(alignment: .firstTextBaseline) {
                    Text(source).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                    Spacer()
                    if model.todayNutrition?.caloriesSource == .manual {
                        Button("Remove manual entry") { removeTodayManualNutrition() }
                            .buttonStyle(.plain)
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .disabled(intakeSaveState == .saving)
                    }
                }
            }
            if let mismatch = model.todayNutrition.flatMap(EnergyPlanWords.macroMismatch) {
                Text(mismatch).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
            switch intakeSaveState {
            case .saved:
                Text("Saved").font(StrandFont.caption).foregroundStyle(.green)
            case .failed:
                Text("Could not save. Your input is still here — try again.")
                    .font(StrandFont.caption).foregroundStyle(.red)
            default:
                EmptyView()
            }
        }
        .onChangeCompat(of: model.todayIntakeKcal) { _ in syncIntakeDraft() }
        .onAppear { syncIntakeDraft() }
    }

    private func syncIntakeDraft() {
        guard !intakeFieldFocused else { return }
        todayIntakeDraft = model.todayIntakeKcal.map { String(Int($0.rounded())) } ?? ""
    }

    private func submitIntake() {
        guard let value = Double(todayIntakeDraft.trimmingCharacters(in: .whitespaces)),
              value > 0 else { return }
        intakeFieldFocused = false
        intakeSaveState = .saving
        Task {
            intakeSaveState = await model.recordTodayIntake(
                value, repo: repo, profile: analyticsProfile) ? .saved : .failed
        }
    }

    private func removeTodayManualNutrition() {
        intakeSaveState = .saving
        Task {
            if await repo.deleteIntake(on: model.today) {
                await model.load(repo: repo, profile: analyticsProfile)
                syncIntakeDraft()
                intakeSaveState = .saved
            } else {
                intakeSaveState = .failed
            }
        }
    }

    @ViewBuilder private var macroSummary: some View {
        if let nutrition = model.todayNutrition,
           nutrition.proteinG != nil || nutrition.carbsG != nil || nutrition.fatG != nil {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: NoopMetrics.space2)],
                      spacing: NoopMetrics.space2) {
                macroChip("Protein", value: nutrition.proteinG, tint: StrandPalette.metricCyan)
                macroChip("Carbs", value: nutrition.carbsG, tint: StrandPalette.metricAmber)
                macroChip("Fat", value: nutrition.fatG, tint: StrandPalette.metricPurple)
            }
        }
    }

    private func macroChip(_ label: LocalizedStringKey, value: Double?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            Text(value.map { "\(Int($0.rounded())) g" } ?? "—")
                .font(StrandFont.bodyNumber).foregroundStyle(StrandPalette.textPrimary)
        }
        .padding(.horizontal, NoopMetrics.space2)
        .padding(.vertical, NoopMetrics.space1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder private func verdictRow(_ balance: EnergyPlanning.DailyBalance) -> some View {
        HStack(alignment: .center, spacing: NoopMetrics.space2) {
            ZStack {
                Circle().fill(verdictColor(balance.verdict).opacity(0.14))
                Image(systemName: verdictIcon(balance.verdict))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(verdictColor(balance.verdict))
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: EnergyPlanWords.verdictTitle(balance.verdict))
                    .font(StrandFont.headline)
                    .foregroundStyle(verdictColor(balance.verdict).legibleText)
                // The band belongs under the verdict it qualifies, not in the footnote three lines
                // down where it read as a second, unrelated sentence.
                if let band = EnergyPlanWords.maintenance(balance) {
                    Text(verbatim: band)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
            Spacer(minLength: 8)
            if balance.verdict != .tooEarly {
                Text(verbatim: EnergyPlanWords.signed(balance.balanceKcal))
                    .font(StrandFont.bodyNumber)
                    .foregroundStyle(StrandPalette.textPrimary)
            }
        }
    }

    private func verdictColor(_ verdict: EnergyPlanning.DailyBalance.Verdict) -> Color {
        switch verdict {
        case .deficit, .surplus: return StrandPalette.textPrimary
        case .maintenance:       return StrandPalette.statusPositive
        case .tooEarly:          return StrandPalette.textSecondary
        }
    }

    private func verdictIcon(_ verdict: EnergyPlanning.DailyBalance.Verdict) -> String {
        switch verdict {
        case .deficit:     return "arrow.down.right"
        case .maintenance: return "equal"
        case .surplus:     return "arrow.up.right"
        case .tooEarly:    return "clock"
        }
    }

    /// A label with its figure, the shape the rest of this page's rows already use.
    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label).font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textSecondary)
            Spacer(minLength: 8)
            Text(value).font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textPrimary)
                .monospacedDigit()
        }
    }

    private func kcal(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number.grouping(.automatic))) kcal"
    }

    private var planCard: some View {
        NoopCard(tint: StrandPalette.metricCyan) {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                energyHeader("A target", overline: "Plan",
                             icon: "scope", tint: StrandPalette.metricCyan)
                if let dietPlan = DietPlan.decode(dietPlanRaw) {
                    // A diet plan sets the pace while it runs; this rate acts again once the plan ends.
                    HStack {
                        Label("Aim for", systemImage: "flag.checkered").font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Spacer()
                        Text(rateText(FoodGoalAuthority.planKgPerWeek(dietPlan, person: dietPerson)))
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    Text("Your diet plan sets this pace. Change it on the plan page at the top of Nutrition.")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    planRateControls
                }
            }
        }
    }

    /// The energy plan's own rate, offered while no diet plan sets the pace.
    @ViewBuilder private var planRateControls: some View {
        HStack {
            Label("Aim for", systemImage: "flag.checkered").font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
            Spacer()
            Text(rateText).font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textPrimary)
        }
        Slider(value: $model.targetKgPerWeek, in: -1...0.5, step: 0.05)
            .themeControlTint()
        WeightGoalRateHint(currentRate: model.targetKgPerWeek) { model.targetKgPerWeek = $0 }
        HStack {
            Text("\(UnitFormatter.weeklyRate(-1, decimals: 1))/week").font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
            Spacer()
            Text("\(UnitFormatter.weeklyRate(0.5, decimals: 1, signed: true))/week").font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
        }
        if let delta = model.dailyDelta() {
            Text(delta == 0
                 ? String(localized: "Eat what you burn.")
                 : (delta < 0
                    ? String(localized: "About \(Int(abs(delta).rounded())) kcal a day under what you burn.")
                    : String(localized: "About \(Int(delta.rounded())) kcal a day over what you burn.")))
                .font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
        }
        Text(verbatim: EnergyPlanWords.perKilogram(model.energyDensityKcalPerKg))
            .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Energy uses one compact visual language across its four cards: a semantic symbol in a tinted
    /// tile, then the ordinary section heading. Keeping the tile local avoids inventing a second app-wide
    /// header component for a page-specific treatment.
    private func energyHeader(_ title: LocalizedStringKey, overline: LocalizedStringKey,
                              icon: String, tint: Color, info: EnergyPlanWords.Topic? = nil) -> some View {
        HStack(alignment: .center, spacing: NoopMetrics.space2) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.16))
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(overline).strandOverline()
                Text(title).font(StrandFont.title2).foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)
            Spacer(minLength: NoopMetrics.space1)
            if let info {
                Button { infoTopic = InfoTopic(topic: info) } label: {
                    Image(systemName: "info.circle")
                        .foregroundStyle(StrandPalette.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("What this means"))
            }
        }
    }

    private func metricLabel(_ label: LocalizedStringKey, icon: String, tint: Color) -> some View {
        Label {
            Text(label).font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textPrimary)
        } icon: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(tint.opacity(0.14), in: Circle())
        }
    }

    /// One formatter for every kcal figure on this screen. The corridor grouped its thousands while
    /// the tiers below printed a bare integer, so "2.188 kcal" and "2188 kcal/day" sat two cards apart
    /// naming the same number.
    private func kcalPerDay(_ value: Double) -> String {
        String(localized: "\(value.rounded().formatted(.number.precision(.fractionLength(0)))) kcal/day")
    }

    private var rateText: String { rateText(model.targetKgPerWeek) }

    /// The wearer as the diet plan resolves them, so the locked pace is the plan page's own figure.
    private var dietPerson: DietPerson {
        let p = analyticsProfile, sex = p.sex.lowercased()
        return DietPerson(weightKg: p.weightKg, heightCm: p.heightCm > 0 ? p.heightCm : nil,
                          age: p.age > 0 ? Int(p.age) : nil, male: sex == "male" ? true : sex == "female" ? false : nil)
    }

    private func rateText(_ rate: Double) -> String {
        if abs(rate) < 0.025 { return String(localized: "Hold weight") }
        let value = UnitFormatter.weeklyRate(abs(rate), decimals: 2)
        return rate < 0 ? String(localized: "Lose \(value)/week")
                        : String(localized: "Gain \(value)/week")
    }

    // MARK: - Names

    /// The published name of each formula.
    ///
    /// Two of these carry a translatable word beside the surname — "Revised", "(lean mass)" — so they
    /// belong in the catalog. Mifflin-St Jeor is nothing but two researchers' names, and there is no
    /// language in which it reads differently. Putting a bare proper noun through `String(localized:)`
    /// files it as a string awaiting translation that can never receive one, and the i18n gate counts
    /// it forever as an untranslated echo — its own baseline file says to ratchet that number DOWN,
    /// never up. `verbatim` keeps it out of the catalog, which is where a surname belongs.
    /// Under "Measured resting rate": when it was measured, and whether it is old enough to measure again.
    private var measuredLine: String {
        guard let rate = EnergyPlanStore.measuredRate else {
            return String(localized: "From a resting-rate measurement, for example at a sports doctor")
        }
        let day = WeightSeries.date(forDay: rate.day)?.formatted(date: .abbreviated, time: .omitted) ?? rate.day
        return rate.isOld(today: Date())
            ? String(localized: "Measured on \(day). More than a year ago, so a new measurement helps.")
            : String(localized: "Measured on \(day)")
    }

    private func formulaName(_ formula: BasalFormula) -> String {
        switch formula {
        case .revisedHarrisBenedict: return String(localized: "Revised Harris–Benedict")
        case .mifflinStJeor:         return "Mifflin-St Jeor"
        case .katchMcArdle:          return String(localized: "Katch-McArdle (lean mass)")
        case .measured:              return String(localized: "Measured resting rate")
        }
    }

    private func activityName(_ level: ActivityLevel) -> String {
        switch level {
        case .sedentary: return String(localized: "Desk")
        case .light:     return String(localized: "Light")
        case .moderate:  return String(localized: "Moderate")
        case .high:      return String(localized: "High")
        case .veryHigh:  return String(localized: "Very high")
        }
    }

    private func infoSheet(_ info: InfoTopic) -> some View {
        let content = EnergyPlanWords.topic(info.topic)
        return NavigationStack {
            ScrollView {
                Text(verbatim: content.text)
                    .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(NoopMetrics.gap)
            }
            .navigationTitle(Text(verbatim: content.title))
        }
    }
}

extension BasalFormula: @retroactive Identifiable {
    public var id: String { rawValue }
}
