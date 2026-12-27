import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// AgeLess on Android (parity plan 2.3): the shared `HealthspanSnapshot` over the core's store, every week
/// priced by the shared engine with its pace, status line, next steps and measures already resolved, so the
/// Kotlin screen only lays them out.
enum CoreAgeLess {
    struct Output: Encodable {
        var weeks: [Week]
        var today: String
        var gapNights: Int?
        var gapMissingMask: Double?
        /// Each measure's words and its curve, the same for every week shown.
        var measures: [Measure] = []
        /// The encouraging line of a measure that takes years off, and of one that adds them.
        var helping: String? = nil, against: String? = nil
        /// What stands between the wearer and a first age (iOS `ForgeAgeLessBuilding`); nil once there is a week.
        var building: Building? = nil
    }
    struct Building: Encodable {
        struct Part: Encodable { var component: String; var name: String; var missing: Bool }
        /// The nights are there and no pass has stored a count yet: "0 of 30" would deny them.
        var calculating: Bool
        var nights: Int
        var need: Int
        var parts: [Part]
    }
    struct Week: Encodable {
        var day: String
        /// The day as the charts name it, "25 Oct".
        var label: String
        var provisional: Bool
        var coveredDays: Int
        var age: Double
        var actualAge: Double
        var delta: Double
        var pace: Double?
        var paceClass: String?
        var projectedAge: Double?
        var narrative: String
        var helper: String?
        var lever: String?
        var levers: [Lever]
        /// Everything one measure's own page shows, in the engine's order; measures without a value included, so the
        /// page of how the age is figured can name them.
        var details: [Detail]
        /// The measured VO₂max the week was priced on, for the page's question beside the age.
        var vo2max: Double?
        /// What all levers together would change the age by, priced on the combined inputs (curves do not add up).
        var leversYears: Double?
    }
    struct Lever: Encodable {
        var component: String; var current: Double; var next: Double; var years: Double
        var currentText: String; var nextText: String
        /// The open goal on the same number, or the template the lever turns into.
        var goalId: String?; var goalWords: String?; var goalTemplate: String?
        var goalValue: Double?; var goalStep: Double?; var goalHigher: Bool?
    }
    struct Detail: Encodable {
        var component: String
        var valueText: String?, years: Double?
        /// Its place among the measures with a value, the largest effect first.
        var place: Int?, of: Int
        var sentence: String
        var note: String?, thin: Bool
        /// Where the six-month average and the last 30 days stand on the measure's curve.
        var position: Double?, recentPosition: Double?, recentText: String?
    }
    struct Measure: Encodable {
        var component: String, name: String
        /// The curve as ticks of years, better always to the right.
        var ticks: [Double], lowText: String, highText: String
        var fact: String, why: String, how: String
    }

    /// The core's computed AgeLess series, read as the Apple Repository reads them.
    struct Reader: HealthspanSeriesReading {
        let reader: StoreReader
        let now: Date
        func healthspanSeries(key: String, days: Int?) async -> [(day: String, value: Double)] {
            let to = StoreReader.localDayKey(now)
            let from = days.map { StoreReader.localDayKey(now.addingTimeInterval(-Double($0) * 86_400)) } ?? "0000-01-01"
            return await reader.exploreSeries(key: key, source: MetricResolver.whoopSource, from: from, to: to,
                                              dailyRows: [], suppressedSleepWakeDays: [])
        }
        /// The same series in one store read.
        func healthspanSeries(keys: [String], days: Int?) async -> [String: [(day: String, value: Double)]] {
            let to = StoreReader.localDayKey(now)
            let from = days.map { StoreReader.localDayKey(now.addingTimeInterval(-Double($0) * 86_400)) } ?? "0000-01-01"
            return await reader.exploreSeries(keys: keys, source: MetricResolver.whoopSource, from: from, to: to,
                                              dailyRows: [], suppressedSleepWakeDays: [])
        }
    }

    @MainActor
    static func snapshot(reader: StoreReader, age: Double, sex: String, now: Date = Date()) async -> Output {
        let source = Reader(reader: reader, now: now)
        // Without a sex there is no curve to price on: the page then says what it is waiting for, as the iPhone's does.
        guard age > 0, let sex = HealthspanEngine.Sex(profileValue: sex),
              let snapshot = await HealthspanSnapshot.load(repo: source, age: age, sex: sex) else {
            return await empty(reader: reader, source: source, now: now)
        }
        let open = await openGoals(reader)
        let today = StoreReader.localDayKey(now)
        return Output(weeks: snapshot.weeks.map { week($0, today: today, goals: open) }, today: today,
                      measures: measures(snapshot.latest), helping: HealthspanText.motivation(helping: true),
                      against: HealthspanText.motivation(helping: false))
    }

    /// The newest week only (`HealthspanSnapshot.latestWeek`), for a surface that shows one, such as the Today
    /// tile: the same week `snapshot` ends on, without reading or pricing every stored week.
    @MainActor
    static func latest(reader: StoreReader, age: Double, sex: String, now: Date = Date()) async -> Output {
        let source = Reader(reader: reader, now: now)
        guard age > 0, let sex = HealthspanEngine.Sex(profileValue: sex),
              let latest = await HealthspanSnapshot.latestWeek(repo: source, age: age, sex: sex) else {
            return await empty(reader: reader, source: source, now: now)
        }
        let today = StoreReader.localDayKey(now)
        return Output(weeks: [week(latest, today: today, goals: await openGoals(reader))], today: today)
    }

    @MainActor
    static func openGoals(_ reader: StoreReader) async -> [CoachGoal] {
        (try? await CoreGoalState.read(store: reader.store) { $0.goals.goals }) ?? []
    }

    /// No week to show: the last pass's count, and what the first age still waits for.
    @MainActor
    private static func empty(reader: StoreReader, source: Reader, now: Date) async -> Output {
        let gap = await HealthspanSnapshot.gap(repo: source)
        let from = StoreReader.localDayKey(now.addingTimeInterval(-Double(HealthspanWindow.ageWindowDays) * 86_400))
        let to = StoreReader.localDayKey(now.addingTimeInterval(86_400))
        let slept = await CoreRead.dailyRows(from: from, to: to, reader: reader).filter { ($0.totalSleepMin ?? 0) > 0 }.count
        return Output(weeks: [], today: StoreReader.localDayKey(now), gapNights: gap?.nights,
                      gapMissingMask: gap?.missingMask, building: building(gap: gap, slept: slept))
    }

    /// The rule of the iPhone's `ForgeAgeLessBuilding`: `slept` is how many nights the store holds.
    static func building(gap: HealthspanWindow.Gap?, slept: Int) -> Building {
        let need = HealthspanWindow.minimumNights
        return Building(calculating: gap == nil && slept >= need, nights: min(gap?.nights ?? 0, need), need: need,
                        parts: HealthspanWindow.coreComponents.map {
                            Building.Part(component: $0.rawValue, name: HealthspanComponentText.name($0),
                                          missing: gap?.missing.contains($0) ?? true)
                        })
    }

    /// The weekly fitness age that stands under the AgeLess age (iOS `FitnessAgeSection`), every line resolved.
    struct Fitness: Encodable {
        struct Row: Encodable {
            var key: String, label: String, detail: String, status: String, word: String
            var drivesAge: Bool, fixable: Bool
        }
        /// "34", or "≤20" at the end of the scale; nil before the first weekly value.
        var value: String?, delta: String?, younger: Bool?
        /// How full its vessel stands, a younger age fuller (iOS `fitnessAgeFraction`).
        var fill: Double?
        /// The end of the scale is reached and a measured VO₂max stands beside it, which keeps moving.
        var stops: Bool
        var band: Int
        var vo2max: Double?
        var needsWaist: Bool
        var lead: String, confidence: String, confidenceWord: String
        var rows: [Row]
    }

    @MainActor
    static func fitness(reader: StoreReader, age: Int, sex: String, heightCm: Double, weightKg: Double, waistCm: Double,
                        manualVO2: (day: String, value: Double)?, now: Date = Date()) async -> Fitness {
        let from = StoreReader.localDayKey(now.addingTimeInterval(-365 * 86_400))
        let to = StoreReader.localDayKey(now.addingTimeInterval(86_400))
        let rows = await CoreRead.dailyRows(from: from, to: to, reader: reader)
        let last7 = rows.suffix(7)
        let rhrDays = last7.compactMap { $0.restingHr }.count, activityDays = last7.compactMap { $0.strain }.count
        let readiness = FitnessAgeEngine.assessReadiness(
            hasAge: age > 0, hasSex: !sex.isEmpty, rhrDays: rhrDays, activityDays: activityDays,
            hasHeightWeight: heightCm > 0 && weightKg > 0, hasWaist: waistCm > 0)
        let value = await Reader(reader: reader, now: now).healthspanSeries(key: "fitness_age", days: nil).last?.value
        let vo2 = await reader.tileHistory(key: MeasuredVO2.measuredKey, from: from, to: to, dailyRows: rows,
                                           suppressedSleepWakeDays: [], skinTempPrefer: .absolute,
                                           manualVO2: manualVO2).values.last
        let bound = value.map(FitnessAgeText.bound) ?? ""
        let gap = value.map { Double(age) - $0 }
        return Fitness(
            value: value.map { bound + "\(Int($0.rounded()))" },
            delta: gap.map { FitnessAgeText.delta(years: Int(abs($0).rounded()), younger: $0 >= 0, bound: bound) },
            younger: gap.map { $0 >= 0 }, fill: value.map(FitnessAgeText.fill), stops: !bound.isEmpty && vo2 != nil, band: Int(FitnessAgeEngine.displayBandYears),
            vo2max: vo2, needsWaist: waistCm <= 0,
            lead: FitnessAgeText.lead(rhrDays: rhrDays, hasAge: age > 0, hasSex: !sex.isEmpty),
            confidence: readiness.confidence.rawValue, confidenceWord: FitnessAgeText.confidence(readiness.confidence),
            rows: readiness.items.map {
                Fitness.Row(key: $0.key, label: FitnessAgeText.label($0),
                            detail: FitnessAgeText.detail($0, rhrDays: rhrDays, activityDays: activityDays),
                            status: $0.status.rawValue, word: FitnessAgeText.status($0.status),
                            drivesAge: $0.role == .drivesAge,
                            // Resting pulse and activity come from wearing the strap, so only the profile can be filled in.
                            fixable: $0.status != .satisfied && ["age", "sex", "bodyMetrics", "waist"].contains($0.key))
            })
    }

    /// A step with the goal that sets it or the one already running; the sliders hand theirs through it too.
    static func lever(_ l: HealthspanEngine.Lever, goals: [CoachGoal]) -> Lever {
        let running = AgeLessGoalLink.runningGoal(for: l.component, in: goals)
        let prefill = running == nil ? AgeLessGoalLink.prefill(for: l) : nil
        return Lever(component: l.component.rawValue, current: l.currentValue, next: l.newValue, years: l.years,
                     currentText: HealthspanText.value(l.component, l.currentValue),
                     nextText: HealthspanText.value(l.component, l.newValue),
                     goalId: running?.id.uuidString, goalWords: running.map(AgeLessGoalLink.words), goalTemplate: prefill?.template.rawValue,
                     goalValue: prefill?.leverValue, goalStep: prefill?.stepSize, goalHigher: prefill?.higherIsBetter)
    }

    /// A measure's curve with better to the right: one where lower is better is drawn mirrored.
    private static func curve(_ c: HealthspanEngine.Component,
                              _ w: HealthspanWeek) -> (scale: HealthspanEngine.BarScale, mirrored: Bool) {
        let scale = HealthspanEngine.barScale(c, age: w.inputs.age, sex: w.inputs.sex)
        return (scale, (scale.ticks.first?.years ?? 0) < (scale.ticks.last?.years ?? 0))
    }

    static func measures(_ w: HealthspanWeek) -> [Measure] {
        HealthspanEngine.Component.allCases.map { c in
            let (scale, mirrored) = curve(c, w)
            let years = scale.ticks.map(\.years)
            let low = HealthspanText.value(c, scale.range.lowerBound), high = HealthspanText.value(c, scale.range.upperBound)
            return Measure(component: c.rawValue, name: HealthspanComponentText.name(c),
                           ticks: mirrored ? years.reversed() : years, lowText: mirrored ? high : low,
                           highText: mirrored ? low : high, fact: HealthspanText.fact(c), why: HealthspanText.why(c),
                           how: HealthspanText.how(c))
        }
    }

    static func details(_ w: HealthspanWeek, today: String) -> [Detail] {
        let ranked = w.result.contributions.filter { $0.value != nil }.sorted { abs($0.years) > abs($1.years) }.map(\.component)
        let recent = w.recentResult
        return HealthspanEngine.Component.allCases.map { c in
            let contribution = w.result.contributions.first { $0.component == c }
            let years = contribution?.value == nil ? nil : contribution?.years
            let (scale, mirrored) = curve(c, w)
            func position(_ v: Double) -> Double { mirrored ? 1 - scale.position(v) : scale.position(v) }
            let now = recent?.contributions.first { $0.component == c }?.value
            let place = ranked.firstIndex(of: c).map { $0 + 1 }
            return Detail(component: c.rawValue, valueText: contribution?.value.map { HealthspanText.value(c, $0) },
                          years: years, place: place, of: ranked.count,
                          sentence: HealthspanText.driverSentence(c, years: years ?? 0, leads: place == 1),
                          note: HealthspanText.note(c, week: w, today: today),
                          thin: HealthspanText.isThin(c, week: w, today: today),
                          position: contribution?.value.map(position), recentPosition: now.map(position),
                          recentText: now.map { HealthspanText.value(c, $0) })
        }
    }

    private static func week(_ w: HealthspanWeek, today: String, goals: [CoachGoal]) -> Week {
        let levers = w.levers
        var after = w.inputs
        for l in levers { after.set(l.component, l.newValue) }
        let leversYears = levers.isEmpty ? nil : HealthspanEngine.compute(after).map { $0.deltaYears - w.result.deltaYears }
        let narrative = HealthspanEngine.narrative(result: w.result, pace: w.pace, levers: levers)
        return Week(day: w.day, label: HealthspanText.day(w.day), provisional: w.isProvisional, coveredDays: w.coveredDays,
                    age: w.result.healthspanAge, actualAge: w.result.chronologicalAge, delta: w.result.deltaYears,
                    pace: w.pace, paceClass: w.pace.map { "\(HealthspanEngine.PaceClass(pace: $0))" },
                    projectedAge: w.pace.map { HealthspanEngine.projectedAge(currentAge: w.result.healthspanAge, pace: $0) },
                    narrative: "\(narrative.kind)", helper: narrative.helper?.rawValue, lever: narrative.lever?.rawValue,
                    levers: levers.map { lever($0, goals: goals) }, details: details(w, today: today),
                    vo2max: w.inputs.vo2max, leversYears: leversYears)
    }
}
