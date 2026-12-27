import Foundation
import StrandAnalytics
import StrandCore

// HealthspanText.swift — fork feature "AgeLess": the words of the AgeLess pages, shared by the iPhone and Android
// (2026-12-27). Moved out of the iPhone's views (`HealthspanSection`, `ForgeDriverExplainer`, `HealthView`), which now
// ask here, so the Android pages show the same sentences through the core instead of a second copy.
//
// Analysis migration required: no.

/// Figures and lines of the AgeLess measures.
enum HealthspanText {

    static func years(_ v: Double) -> String { number(v, 1) }

    static func number(_ v: Double, _ digits: Int) -> String {
        v.formatted(.number.precision(.fractionLength(digits)).locale(AppLanguage.activeLocale))
    }

    /// "−0.9" / "+1.2" / "0.0": a signed figure for places where the unit is printed beside it.
    static func signedNumber(_ v: Double) -> String {
        let n = number(abs(v), 1)
        if abs(v) < 0.05 { return n }
        return v < 0 ? "−" + n : "+" + n
    }

    static func signedYears(_ v: Double) -> String {
        let n = number(abs(v), 1)
        if abs(v) < 0.05 { return String(localized: "\(n) yrs") }
        return v < 0 ? String(localized: "−\(n) yrs") : String(localized: "+\(n) yrs")
    }

    /// The day a stored week or reading stands on, "25 Oct".
    static func day(_ key: String) -> String {
        HealthspanSnapshot.date(key)?
            .formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale)) ?? key
    }

    /// A measure's value in everyday units.
    static func value(_ c: HealthspanEngine.Component, _ v: Double) -> String {
        let whole = number(v, 0), one = number(v, 1)
        switch c {
        case .sleepDuration: return String(localized: "\(one) h")
        case .sleepConsistency, .leanMass: return UnitFormatter.percent(v)
        case .dailySteps: return whole
        case .zone13, .zone45, .strength: return String(localized: "\(whole) min/wk")
        case .vo2max: return one
        case .restingHR: return String(localized: "\(whole) bpm")
        }
    }

    /// Under a measure's bar: what it stands on, or how to supply a missing VO₂max or lean mass. An entered
    /// VO₂max older than six months asks to be measured again.
    static func note(_ c: HealthspanEngine.Component, week: HealthspanWeek, today: String) -> String? {
        if c == .vo2max, week.inputs.vo2max == nil || week.vo2Source == nil {
            guard let floor = week.vo2Floor else { return missingVO2 }
            return missingVO2With(floor: value(.vo2max, floor))
        }
        if c == .leanMass, week.inputs.leanMassPct == nil {
            return String(localized: "Add your body fat on the Body page.")
        }
        // Every week since the AI-23 to AI-26 rebuilds carries its basis.
        guard let line = week.basis(c, today: today) else { return nil }
        let window = String(localized: "6 months")
        switch line.kind {
        case .days(let count, let of):
            switch c {
            case .dailySteps: return String(localized: "Days: \(count) of \(of) · \(window)")
            default: return String(localized: "Nights: \(count) of \(of) · \(window)")
            }
        case .zoneDays(let count):
            return String(localized: "Days measured: \(count) · \(window)")
        case .sessions(let count):
            return String(localized: "Sessions: \(count) · \(window)")
        case .vo2max(let source, let readings, let latestDay):
            // A measured value below what the long walks allow is worth saying, not correcting.
            let line = vo2Line(source: source, readings: readings, date: day(latestDay), latestDay: latestDay, today: today)
            if let floor = week.vo2Floor, let v = week.inputs.vo2max, floor > v + 0.5 {
                return String(localized: "\(line) · long walks suggest at least \(value(.vo2max, floor))")
            }
            return line
        case .bodyFat(let measured):
            return String(localized: "Body fat from \(day(measured))")
        }
    }

    /// Whether the measure's basis is too thin to lean on (`HealthspanBasis`).
    static func isThin(_ c: HealthspanEngine.Component, week: HealthspanWeek, today: String) -> Bool {
        week.inputs.value(c) != nil && week.basis(c, today: today)?.isThin == true
    }

    // A phone reads its health readings from Apple Health or from Health Connect, and names the one it has.
    #if NOOP_CORE
    private static var missingVO2: String {
        String(localized: "Enter a lab value in your profile, or let your watch write one to Health Connect.")
    }
    private static func missingVO2With(floor: String) -> String {
        String(localized: "Enter a lab value in your profile, or let your watch write one to Health Connect. Your long walks put it at \(floor) or more.")
    }
    private static func phoneVO2(readings: Int, date: String) -> String {
        readings > 1 ? String(localized: "Median over 6 months from Health Connect · newest \(date)")
            : String(localized: "From Health Connect, \(date)")
    }
    #else
    private static var missingVO2: String {
        String(localized: "Wear your Apple Watch on walks, or enter a lab value.")
    }
    private static func missingVO2With(floor: String) -> String {
        String(localized: "Wear your Apple Watch on walks, or enter a lab value. Your long walks put it at \(floor) or more.")
    }
    /// The value is the median of the six months' readings (`HealthspanVO2.resolve`), so with more than one
    /// reading the line says so: a bare "From Apple Health, 15 Dec" read as if the figure beside it were that
    /// day's reading.
    private static func phoneVO2(readings: Int, date: String) -> String {
        readings > 1 ? String(localized: "Median over 6 months from Apple Health · newest \(date)")
            : String(localized: "From Apple Health, \(date)")
    }
    #endif

    /// Where a week's VO₂max came from, with its day.
    private static func vo2Line(source: HealthspanVO2.Source, readings: Int, date: String, latestDay: String,
                                today: String) -> String {
        switch source {
        case .manual:
            let stale = latestDay < HealthspanWindow.dayKey(today, plus: -HealthspanWindow.ageWindowDays)
            return stale ? String(localized: "Entered \(date) · measure again?")
                : String(localized: "Entered \(date)")
        case .appleHealth:
            return phoneVO2(readings: readings, date: date)
        }
    }

    /// The verdict on one measure's page: whether it takes years off or adds them, and whether it leads.
    static func driverSentence(_ c: HealthspanEngine.Component, years: Double, leads: Bool) -> String {
        let name = HealthspanComponentText.name(c)
        switch (years <= 0, leads) {
        case (true, true): return String(localized: "\(name) takes more years off than anything else.")
        case (true, false): return String(localized: "\(name) is helping your AgeLess age.")
        case (false, true): return String(localized: "\(name) holds your AgeLess age up more than anything else.")
        case (false, false): return String(localized: "\(name) is holding your AgeLess age up a little.")
        }
    }

    // MARK: What each measure is, why it matters and what moves it

    // Every figure is the one the study behind that measure's curve reports (see `HealthspanEngine`).

    static func fact(_ c: HealthspanEngine.Component) -> String {
        switch c {
        case .sleepDuration:
            return String(localized: "Seven to nine hours go with the lowest risk.")
        case .sleepConsistency:
            return String(localized: "Regular sleep times go with lower risk.")
        case .dailySteps:
            return String(localized: "Even 7,800 steps a day count.")
        case .zone13:
            return String(localized: "150 minutes of movement a week are enough.")
        case .zone45:
            return String(localized: "A few hard minutes pay off.")
        case .strength:
            return String(localized: "Two short sessions a week are enough.")
        case .vo2max:
            return String(localized: "Fitness is a strong sign of a long life.")
        case .restingHR:
            return String(localized: "A calm pulse during sleep is a good sign.")
        case .leanMass:
            return String(localized: "Body fat counts, not the number on the scale.")
        }
    }

    static func why(_ c: HealthspanEngine.Component) -> String {
        switch c {
        case .sleepDuration:
            return String(localized: "In a large study, people sleeping 5 hours had about 29 % higher risk of dying early than people sleeping 7.")
        case .sleepConsistency:
            return String(localized: "People with the most regular sleep times had about 30 % lower risk of dying early than the least regular fifth.")
        case .dailySteps:
            return String(localized: "That went with about 45 % lower risk of dying early than the least active quarter. At 10,900 steps it was about 53 %.")
        case .zone13:
            return String(localized: "150 to 300 minutes of steady effort a week went with about 19 % lower risk of dying early.")
        case .zone45:
            return String(localized: "15 minutes a week went with about 18 % lower risk. The lowest risk, about 36 % lower, was around 54 minutes.")
        case .strength:
            return String(localized: "30 to 60 minutes of strength training a week went with 10 to 20 % lower risk of dying early.")
        case .vo2max:
            return String(localized: "VO₂max is how much oxygen your body can use. Every gain of about 3.5 went with roughly 13 % lower risk of dying early.")
        case .restingHR:
            return String(localized: "Every 10 beats per minute higher went with about 9 % higher risk of dying early.")
        case .leanMass:
            return String(localized: "Every 10 percentage points more body fat went with about 11 % higher risk of dying early. Less than recommended earns no extra years here.")
        }
    }

    static func how(_ c: HealthspanEngine.Component) -> String {
        switch c {
        case .sleepDuration:
            return String(localized: "Aim for about 7 hours on average. Going to bed half an hour earlier on most nights is enough to start. More than 9 hours adds nothing.")
        case .sleepConsistency:
            return String(localized: "Get up at about the same time every day, weekends too. Fix the wake-up time first, the bedtime follows by itself.")
        case .dailySteps:
            return String(localized: "A 10-minute walk after a meal is about 1,000 steps. Three of them a day change this number more than you would expect.")
        case .zone13:
            return String(localized: "Brisk walking, easy cycling or swimming all count. About 20 minutes a day reaches the recommendation. Only workouts you logged are counted here.")
        case .zone45:
            return String(localized: "A few short bursts are enough: stairs at speed, or one minute hard and one minute easy, a few rounds. Only workouts you logged are counted here.")
        case .strength:
            return String(localized: "Two short sessions a week with weights, bands or your own body weight. Log them as strength workouts so they count here.")
        case .vo2max:
            return String(localized: "It responds to training. Regular steady cardio plus an occasional hard session is what lifts it, and every point you gain is rewarded on this scale.")
        case .restingHR:
            return String(localized: "Regular cardio lowers it over a few weeks. So do good sleep and less alcohol in the evening.")
        case .leanMass:
            return String(localized: "Strength training and enough protein protect muscle. Slow changes beat crash diets.")
        }
    }

    static func motivation(helping: Bool) -> String {
        helping ? String(localized: "You are already ahead here. Holding this level keeps the years you have taken off.")
                : String(localized: "Small steps count here. Every step toward the green end of the scale takes years off.")
    }
}

/// The words of the weekly fitness age, which stands on the AgeLess page.
enum FitnessAgeText {
    /// The symbol a stored value needs when it sits on the end of the scale: the true age is at or beyond it.
    static func bound(_ value: Double) -> String {
        if value <= FitnessAgeEngine.minAge { return "≤" }
        if value >= FitnessAgeEngine.maxAge { return "≥" }
        return ""
    }

    /// The vessel's fill for a fitness age: younger reads fuller, across a 20 to 70 year span. A visual anchor only;
    /// the number and its band carry the reading.
    static func fill(_ age: Double) -> Double { max(0.05, min(1, (70 - age) / 50)) }

    /// The younger/older-than-your-age subtitle as whole-phrase variants per count and direction, so
    /// translators see complete sentences (never a stitched plural or direction fragment).
    static func delta(years: Int, younger: Bool, bound: String = "") -> String {
        // A bounded reading can only be stated as a direction, never as a distance: the true age is at
        // or beyond the bound, so a plain "N years younger" would present a floor as a measurement.
        // "At least N" is the same number said truthfully, and where there is no safe distance to give
        // (a chronological age at or inside the bound) the line states the bound on its own.
        if bound == "≤" {
            if younger && years == 1 { return String(localized: "At least 1 year younger than your age") }
            if younger && years > 1 { return String(localized: "At least \(years) years younger than your age") }
            return String(localized: "\(Int(FitnessAgeEngine.minAge)) or younger")
        }
        if bound == "≥" {
            if !younger && years == 1 { return String(localized: "At least 1 year older than your age") }
            if !younger && years > 1 { return String(localized: "At least \(years) years older than your age") }
            return String(localized: "\(Int(FitnessAgeEngine.maxAge)) or older")
        }
        if years == 0 { return String(localized: "About the same as your age") }
        switch (younger, years == 1) {
        case (true, true):   return String(localized: "1 year younger than your age")
        case (true, false):  return String(localized: "\(years) years younger than your age")
        case (false, true):  return String(localized: "1 year older than your age")
        case (false, false): return String(localized: "\(years) years older than your age")
        }
    }

    /// The not-ready lead: a concrete countdown of nights of wear still needed, noting the profile basics only
    /// when they are actually missing.
    static func lead(rhrDays: Int, hasAge: Bool, hasSex: Bool) -> String {
        let remaining = FitnessAgeEngine.nightsUntilReady(rhrDays: rhrDays)
        let needsBasics = !hasAge || !hasSex
        switch (remaining, needsBasics) {
        case (0, false): return String(localized: "A few more days and we can show your Fitness Age.")
        case (0, true):  return String(localized: "Add your age and sex below and we can show your Fitness Age.")
        case (1, false): return String(localized: "1 more night of wear and we can show your Fitness Age.")
        case (1, true):  return String(localized: "1 more night of wear, plus your age and sex below, and we can show your Fitness Age.")
        case (let n, false): return String(localized: "\(n) more nights of wear and we can show your Fitness Age.")
        case (let n, true):  return String(localized: "\(n) more nights of wear, plus your age and sex below, and we can show your Fitness Age.")
        }
    }

    static func confidence(_ c: FitnessAgeConfidence) -> String {
        switch c {
        case .ready: return String(localized: "Ready")
        case .estimate: return String(localized: "Estimate (partial data)")
        case .notReady: return String(localized: "Not enough data yet")
        }
    }

    static func status(_ s: FitnessReadinessStatus) -> String {
        switch s {
        case .satisfied: return String(localized: "ready")
        case .partial: return String(localized: "partial")
        case .missing: return String(localized: "missing")
        }
    }

    /// The engine names its inputs in English only; these are the same inputs in the app's language.
    static func label(_ item: FitnessReadinessItem) -> String {
        switch item.key {
        case "age": return String(localized: "Age")
        case "sex": return String(localized: "Sex")
        case "rhr": return String(localized: "Resting heart rate")
        case "activity": return String(localized: "Recent activity")
        case "bodyMetrics": return String(localized: "Height") + ", " + String(localized: "Weight")
        case "waist": return String(localized: "Waist (optional)")
        default: return item.label
        }
    }

    /// How many of the last seven nights or days carry the measure; for a profile entry, whether it is there.
    static func detail(_ item: FitnessReadinessItem, rhrDays: Int, activityDays: Int) -> String {
        switch item.key {
        case "rhr": return String(localized: "\(rhrDays) of \(7) nights")
        case "activity": return String(localized: "\(activityDays) of \(7) days")
        default: return status(item.status)
        }
    }
}
