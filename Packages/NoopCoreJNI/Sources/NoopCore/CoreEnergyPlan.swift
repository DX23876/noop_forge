import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The Energy Plan on Android (parity plan 2.3): what Apple's `EnergyPlanModel` loads and derives, over the core's
/// store. The day summaries, intake lanes and balance estimate are the shared reads; every figure the page shows
/// arrives computed, so the Kotlin screen only lays it out.
enum CoreEnergyPlan {
    static let windowDays = 30

    struct Output: Encodable {
        var today: String
        var available: Bool
        var measuredMeanKcal: Double?
        var allDaysMeanKcal: Double?
        /// The everyday share's mean over the same days, for the plan's burn-model note (`DietBurnModelChange`).
        var everydayMeanKcal: Double?
        /// The measured resting rate, when one is entered: its value, its day and whether it is over a year old.
        var measuredBasalKcal: Double?
        var measuredBasalDay: String?
        var measuredBasalOld: Bool = false
        var measuredDays: Int
        var totalDays: Int
        var burnQuality: String?
        var balanceIntakeDays: Int?
        var balanceKcal: Double?
        var balanceLowKcal: Double?
        var balanceHighKcal: Double?
        var balanceConfidence: String?
        var balanceWindowDays: Int?
        var intakeDays: Int
        var thermicEffectKcal: Double?
        var todayIntakeKcal: Double?
        var todayProteinG: Double?
        var todayCarbsG: Double?
        var todayFatG: Double?
        var todayProjectedBurnKcal: Double?
        var todayBalanceKcal: Double?
        var todayVerdict: String?
        var activity: String
        var targetKgPerWeek: Double
        var targetDailyKcal: Double?
        var dailyDeltaKcal: Double?
        var observedKcalPerKg: Double?
        var currentFormula: String
        var formulaTdeeKcal: Double?
        var formulas: [Formula]
        var corridorKcal: [Double]
        var corridorSpreadKcal: Double?
        /// Each day's measured burn in the window, today until now (the Food page's "Burned so far").
        var burnedByDay: [String: Double] = [:]
        /// Whether the plan knows a height: the introduction says where it goes when it does not.
        var hasBody = false
        /// The page's sentences (`EnergyPlanWords`), the ones the iPhone shows.
        var words: Words?
        /// The weekly rate an active weight goal needs (`WeightGoalRate`), offered while it differs from the plan's own.
        var goalKgPerWeek: Double?
        var goalSentence: String?
    }
    struct Formula: Encodable {
        var formula: String; var basalKcal: Double?; var available: Bool; var switchDeltaKcal: Double?
        /// What the formula is worth for this wearer, and whether that is a recommendation.
        var note: String?
        var recommended = false
        /// The size of the step a switch would make, in words.
        var switchStep: String?
    }
    struct Level: Encodable { var level: String, factor: String, detail: String }
    struct Topic: Encodable { var title: String, text: String }
    struct Words: Encodable {
        /// Which days the recorded average comes from, the most frequent source first.
        var composition: [EnergyPlanWords.SourceDays]
        var balanceRange: String?
        var verdict: String?, maintenance: String?, balance: String?, footnote: String?
        /// The plan's own target as a signed figure; nil while the wearer holds.
        var target: String?
        var nutritionSource: String?, macroMismatch: String?
        /// Whether today's calories were typed in on this page, so they can be taken back here.
        var typedToday: Bool
        var formulaHistory: String, restsOn: String
        var perKilogram: String, aim: String, corridorEnd: String
        var levels: [Level]
        /// What stands behind each info button, by `EnergyPlanWords.Topic`.
        var topics: [String: Topic]
    }

    @MainActor
    static func plan(reader: StoreReader, settings: CoreGoals.Settings, activity: ActivityLevel, targetKgPerWeek: Double,
                     formulaSwitched: Bool = false, now: Date = Date()) async -> Output {
        let today = StoreReader.localDayKey(now)
        guard let profile = settings.energyProfile else {
            return Output(today: today, available: false, measuredDays: 0, totalDays: 0, intakeDays: 0,
                          activity: activity.rawValue, targetKgPerWeek: targetKgPerWeek, currentFormula: BasalFormula.revisedHarrisBenedict.rawValue,
                          formulas: [], corridorKcal: [])
        }
        let metrics = await BodyMetricsReader.read(reader: reader, activeDeviceId: reader.activeDeviceId, days: 4_000)
        let balance = await NutritionReads.adaptiveEstimate(reader: reader, asOf: now)
        let summaries = await summaries(reader: reader, settings: settings, profile: profile, days: windowDays, now: now,
                                        adaptivePrior: balance?.estimatedDailyKcal)
        // Today is excluded: a day still in progress has a partial total.
        let burn = EnergyPlanning.measuredBurn(days: summaries.filter { $0.day < today }.compactMap { s in
            s.totalBurnedSoFar.map { BurnDay(day: s.day, totalKcal: $0, source: s.source, coverage: s.coverage.energy,
                                             everydayKcal: s.everydayBurnedSoFar, restingKcal: s.estimatedBMR24h) }
        })
        let nutrition = await NutritionReads.nutritionByDay(store: reader.store,
            from: StoreReader.localDayKey(now.addingTimeInterval(-Double(windowDays) * 86_400)), to: today)
        let intake = nutrition.compactMapValues(\.calories)
        let todayNutrition = nutrition[today]
        let todaySummary = summaries.last { $0.day == today }
        let todayBalance = EnergyPlanning.dailyBalance(
            intakeKcal: todayNutrition?.calories,
            projectedBurnKcal: todaySummary?.projectedTotalBurn, projectedBurnRange: todaySummary?.projectedRangeKcal)

        let measuredBasal = settings.measuredBasal
        // The formula page and the corridor, as `EnergyPlanModel` derives them from today's body data.
        let current = profile.basalFormula
        let weight = metrics.value("weight", on: today) ?? profile.weightKg
        let height = metrics.value("height", on: today) ?? profile.heightCm
        let reading = metrics.asOf("body_fat", day: today)
        let bodyFat = reading?.value
        func basal(_ f: BasalFormula) -> Double? {
            BasalRate.kcalPerDay(f, weightKg: weight, heightCm: height, age: profile.age, sex: profile.sex, bodyFatPercent: bodyFat,
                                 measuredFactor: profile.measuredBasalFactor)
        }
        let formulaTdee = basal(current).flatMap { EnergyPlanning.formulaTdee(basalKcal: $0, activity: activity) }
        let corridor = EnergyCorridor(formulaKcal: formulaTdee, measuredKcal: burn.measuredMeanKcal ?? burn.allDaysMeanKcal,
                                      balanceKcal: balance?.estimatedDailyKcal)
        // What a kilogram is worth for this body (`EnergyDensityResolver`, Q24, Q25), the one figure the plan, its
        // forecast and the scale read; it replaces the one once worked out from eaten, burned and weighed.
        let density = EnergyDensityResolver.kcalPerKg(profile: profile, metrics: metrics, today: today)
        let targetDaily = targetKgPerWeek == 0 ? nil : EnergyPlanning.dailyEnergyDelta(targetKgPerWeek: targetKgPerWeek)
        let words = Words(
            composition: EnergyPlanWords.composition(burn), balanceRange: balance.map(EnergyPlanWords.balanceRange),
            verdict: todayBalance.map { EnergyPlanWords.verdictTitle($0.verdict) },
            maintenance: todayBalance.flatMap(EnergyPlanWords.maintenance),
            balance: todayBalance.flatMap { $0.verdict == .tooEarly ? nil : EnergyPlanWords.signed($0.balanceKcal) },
            footnote: todayBalance.map(EnergyPlanWords.footnote), target: targetDaily.map(EnergyPlanWords.signed),
            nutritionSource: todayNutrition.flatMap(EnergyPlanWords.nutritionSource),
            macroMismatch: todayNutrition.flatMap(EnergyPlanWords.macroMismatch),
            typedToday: todayNutrition?.caloriesSource == .manual,
            formulaHistory: EnergyPlanWords.historyNote(everSwitched: formulaSwitched), restsOn: EnergyPlanWords.restsOn(reading),
            perKilogram: EnergyPlanWords.perKilogram(density), aim: EnergyPlanWords.aimText(),
            corridorEnd: EnergyPlanWords.corridorEnd(corridor),
            levels: ActivityLevel.allCases.map {
                Level(level: $0.rawValue, factor: "×\($0.factor.formatted())", detail: EnergyPlanWords.activityDetail($0))
            },
            topics: Dictionary(uniqueKeysWithValues: EnergyPlanWords.Topic.allCases.map { topic in
                let content = EnergyPlanWords.topic(topic)
                return (topic.rawValue, Topic(title: content.title, text: content.text))
            }))
        let implied = await impliedGoalRate(reader: reader, settings: settings, now: now)
            .flatMap { WeightGoalRate.differs($0, from: targetKgPerWeek) ? $0 : nil }
        return Output(
            today: today, available: true,
            measuredMeanKcal: burn.measuredMeanKcal, allDaysMeanKcal: burn.allDaysMeanKcal,
            everydayMeanKcal: burn.everydayMeanKcal,
            measuredBasalKcal: measuredBasal?.kcalPerDay, measuredBasalDay: measuredBasal?.day,
            measuredBasalOld: measuredBasal?.isOld(today: now) ?? false,
            measuredDays: burn.measuredDays, totalDays: burn.totalDays, burnQuality: burn.quality.rawValue,
            balanceIntakeDays: balance?.intakeDays,
            balanceKcal: balance?.estimatedDailyKcal, balanceLowKcal: balance?.lowerBoundKcal, balanceHighKcal: balance?.upperBoundKcal,
            balanceConfidence: balance.map { "\($0.confidence)" }, balanceWindowDays: balance?.windowDays,
            intakeDays: intake.count, thermicEffectKcal: Digestion.dailyMean(summaries, before: today),
            todayIntakeKcal: todayNutrition?.calories, todayProteinG: todayNutrition?.proteinG,
            todayCarbsG: todayNutrition?.carbsG, todayFatG: todayNutrition?.fatG,
            todayProjectedBurnKcal: todaySummary?.projectedTotalBurn,
            todayBalanceKcal: todayBalance?.balanceKcal, todayVerdict: todayBalance.map { "\($0.verdict)" },
            activity: activity.rawValue, targetKgPerWeek: targetKgPerWeek,
            targetDailyKcal: targetDaily,
            dailyDeltaKcal: EnergyPlanning.dailyEnergyDelta(targetKgPerWeek: targetKgPerWeek, kcalPerKg: density),
            observedKcalPerKg: density, currentFormula: current.rawValue, formulaTdeeKcal: formulaTdee,
            formulas: BasalFormula.allCases.map { f in
                let delta = BasalRate.switchDelta(from: current, to: f, weightKg: weight, heightCm: height,
                                                  age: profile.age, sex: profile.sex, bodyFatPercent: bodyFat,
                                                  measuredFactor: profile.measuredBasalFactor)
                let offer = EnergyPlanWords.offer(f, current: current, bodyFat: reading)
                return Formula(formula: f.rawValue, basalKcal: basal(f), available: !f.needsBodyFat || bodyFat != nil,
                               switchDeltaKcal: delta, note: offer?.text, recommended: offer?.recommended ?? false,
                               switchStep: delta.map(EnergyPlanWords.switchStep))
            },
            corridorKcal: corridor.present, corridorSpreadKcal: corridor.spreadKcal,
            burnedByDay: Dictionary(summaries.compactMap { s in s.totalBurnedSoFar.map { (s.day, $0) } },
                                    uniquingKeysWith: { _, last in last }),
            hasBody: height > 0, words: words, goalKgPerWeek: implied, goalSentence: implied.map(WeightGoalRate.sentence))
    }

    /// The rate the active weight goal needs, from the goal's own measurement (iOS `WeightGoalRateHint`). The goals'
    /// inputs are read only when there is such a goal.
    @MainActor
    private static func impliedGoalRate(reader: StoreReader, settings: CoreGoals.Settings, now: Date) async -> Double? {
        guard let goal = try? await CoreGoalState.read(store: reader.store, { $0.goals.activeGoal(for: .weight) }),
              let source = try? await CoreGoals.source(reader: reader, settings: settings, now: now) else { return nil }
        let current = try? await CoreGoalState.read(store: reader.store) { context -> Double? in
            CoreGoals.evaluate(source: source, context: context, now: now).snapshot(for: goal.id)?.measurement?.value
        }
        return WeightGoalRate.implied(goal: goal, current: current ?? nil, now: now)
    }

    /// iOS `EnergyPlanModel.readScale`: the scale read again (`ScaleCorrectionUpdate.run`) over its eight weeks, against
    /// the strap's burn before any correction, with the kilogram this body is worth today (`EnergyDensityResolver`).
    @MainActor
    static func scale(reader: StoreReader, settings: CoreGoals.Settings, plan: DietPlan?, now: Date = Date()) async
        -> (state: BurnCorrection, snapshot: ScaleCorrectionUpdate.Snapshot)? {
        guard let profile = settings.energyProfile else { return nil }
        let today = StoreReader.localDayKey(now)
        let days = await summaries(reader: reader, settings: settings, profile: profile,
                                   days: ScaleBurn.windowDays + 1, now: now)
        let metrics = await BodyMetricsReader.read(reader: reader, activeDeviceId: reader.activeDeviceId, days: 4000, now: now)
        let workouts = await reader.rawWorkoutRows(from: Int(now.timeIntervalSince1970) - 120 * 86_400,
            to: Int(now.timeIntervalSince1970) + 86_400, dismissedDetectedSpans: settings.dismissedWorkoutSpans)
        let measured = profile.basalFormula == .measured && profile.measuredBasalFactor != nil
        return await ScaleCorrectionUpdate.run(
            store: reader.store, reader: reader, state: settings.scaleCorrection, plan: plan,
            strapByDay: ScaleCorrectionUpdate.strapByDay(days, today: today),
            kcalPerKg: EnergyDensityResolver.kcalPerKg(profile: profile, metrics: metrics, today: today),
            basalShare: ScaleCorrectionUpdate.basalShare(days), measured: measured,
            strengthDays: ScaleCorrectionUpdate.strengthDays(workouts), today: today)
    }

    /// The day summaries of the last `days` days as Apple's `energySummaries` builds them: daily rows, logged
    /// sessions with their heart-rate fills, the activity shape and today's repair.
    @MainActor
    static func summaries(reader: StoreReader, settings: CoreGoals.Settings, profile: UserProfile, days: Int,
                          now: Date = Date(), adaptivePrior: Double? = nil) async -> [DailyEnergySummary] {
        let today = StoreReader.localDayKey(now)
        let windowDays = days
        let from = StoreReader.localDayKey(now.addingTimeInterval(-Double(windowDays + 1) * 86_400))
        let daily = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: today),
                                           computed: await reader.unionComputedDailyMetrics(from: from, to: today))
        // Logged sessions as the Apple summaries read them: one row per session, heart-rate fills overlaid.
        let raw = await reader.rawWorkoutRows(from: Int(now.timeIntervalSince1970) - (windowDays + 2) * 86_400,
            to: Int(now.timeIntervalSince1970) + 86_400, dismissedDetectedSpans: settings.dismissedWorkoutSpans)
        let workouts = await WorkoutHeartRateFills.overlay(WorkoutSource.dedupCrossSource(raw).sorted { $0.startTs > $1.startTs },
                                                           store: reader.store)
        let shape = await EnergySummaryStoreReads.activityShape(reader: reader, now: now)
        return await EnergySummaryStoreReads.summaries(reader: reader, days: windowDays, dailyRows: daily,
            workouts: workouts, profile: profile, hrMax: profile.maxHR, calibrationEnabled: settings.energyCalibrationEnabled,
            now: now, shape: shape, adaptivePrior: adaptivePrior, scaleCorrection: settings.scaleCorrection) {
            await CoreGoalEnergy.repairToday(reader: reader, settings: settings, dailyRows: daily, profile: profile, now: now)
        }
    }

    /// One day entered by hand on the plan page (iOS `IntakeEntrySheet`): the calories with the macros that are known, or
    /// a day of eating nothing.
    static func recordDay(store: WhoopStore, day: String, kcal: Double, proteinG: Double?, carbsG: Double?,
                          fatG: Double?) async -> Bool {
        guard WeightSeries.date(forDay: day) != nil, day <= StoreReader.localDayKey(Date()) else { return false }
        let nothing = kcal == 0
        return await NutritionReads.recordManualNutrition(store: store, .init(
            day: day, calories: kcal, proteinG: nothing ? nil : proteinG, carbsG: nothing ? nil : carbsG,
            fatG: nothing ? nil : fatG, isConfirmedNoIntake: nothing))
    }

    /// Records today's intake (a typed zero means "ate nothing"), keeping any macros already entered.
    static func recordIntake(store: WhoopStore, kcal: Double, now: Date = Date()) async -> Bool {
        let today = StoreReader.localDayKey(now)
        let existing = await NutritionReads.manualNutrition(store: store, on: today)
        return await NutritionReads.recordManualNutrition(store: store, .init(
            day: today, calories: kcal, proteinG: kcal == 0 ? nil : existing?.proteinG,
            carbsG: kcal == 0 ? nil : existing?.carbsG, fatG: kcal == 0 ? nil : existing?.fatG, isConfirmedNoIntake: kcal == 0))
    }
}
