import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words of the Energy plan page. Compiled into the shared core too (`CoreEnergyPlan`), so the iPhone and Android
/// name the same routes, the same verdict on the day and the same doubts about a formula.
/// Analysis migration required: no.
enum EnergyPlanWords {
    /// "−700 kcal" / "+220 kcal": a balance without its sign is not a balance.
    static func signed(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        let sign = rounded < 0 ? "\u{2212}" : "+"
        return "\(sign)\(abs(rounded).formatted(.number.grouping(.automatic))) kcal"
    }

    // MARK: - The three routes

    /// Names what the wearable figure actually rests on, rather than letting a modelled average pass
    /// as a measurement.
    static func quality(_ burn: MeasuredBurn) -> String {
        switch burn.quality {
        case .measured:
            return String(localized: "measured on \(burn.measuredDays) of \(burn.totalDays) days")
        case .mixed:
            return String(localized: "part measured, part modelled — \(burn.measuredDays) of \(burn.totalDays) days")
        case .mostlyModelled:
            return String(localized: "mostly modelled — only \(burn.measuredDays) of \(burn.totalDays) days measured")
        }
    }

    static func sourceName(_ source: EnergySource) -> String {
        switch source {
        case .appleSplit:     return String(localized: "Apple measured")
        case .strapWornTime:  return String(localized: "Strap worn")
        case .mixed:          return String(localized: "Part measured")
        case .stepsEstimate:  return String(localized: "Estimated from steps")
        case .loggedActivity: return String(localized: "From logged sessions")
        case .profileOnly:    return String(localized: "Profile only")
        }
    }

    struct SourceDays: Encodable, Equatable { let name: String, days: Int }

    /// Which days the average comes from: one line per source, the most frequent first.
    static func composition(_ burn: MeasuredBurn) -> [SourceDays] {
        burn.composition.map { SourceDays(name: sourceName($0.key), days: $0.value) }
            .sorted { $0.days != $1.days ? $0.days > $1.days : $0.name < $1.name }
    }

    static func balanceRange(_ balance: AdaptiveExpenditureEstimate) -> String {
        String(localized: "Between \(Int(balance.lowerBoundKcal.rounded())) and \(Int(balance.upperBoundKcal.rounded())), from \(balance.intakeDays) days of intake and \(balance.weightReadings) weigh-ins.")
    }

    // MARK: - Today

    static func verdictTitle(_ verdict: EnergyPlanning.DailyBalance.Verdict) -> String {
        switch verdict {
        case .deficit:     return String(localized: "Heading for a deficit")
        case .maintenance: return String(localized: "Holding steady")
        case .surplus:     return String(localized: "Heading for a surplus")
        case .tooEarly:    return String(localized: "Still open")
        }
    }

    /// The band belongs under the verdict it qualifies; an open day has no verdict to qualify.
    static func maintenance(_ balance: EnergyPlanning.DailyBalance) -> String? {
        balance.verdict == .tooEarly
            ? nil : String(localized: "Maintenance is ±\(Int(balance.maintenanceBandKcal.rounded())) kcal")
    }

    /// Says that the second number is a forecast, and how wide it still is. Without this the card
    /// would state a deficit to the kilocalorie off a figure that has hours left to move.
    static func footnote(_ balance: EnergyPlanning.DailyBalance) -> String {
        guard let range = balance.range else {
            return String(localized: "Measured against what today is on course to burn, not what it has burned so far.")
        }
        // Through `signed`, so the bounds carry the same true minus sign as the headline figure
        // rather than a hyphen: the two sit four lines apart and were visibly different characters.
        let low = signed(range.lowerBound), high = signed(range.upperBound)
        if balance.verdict == .tooEarly {
            return String(localized: "Today could still end between \(low) and \(high). Check back later.")
        }
        return String(localized: "Projected, not measured — you will land between \(low) and \(high).")
    }

    /// Where the day's calories and macros came from, both when they came from two places.
    static func nutritionSource(_ nutrition: NutritionDay) -> String? {
        func name(_ source: NutritionDay.Source?) -> String? {
            switch source {
            case .appleHealth:
                return nutrition.healthSourceName.map { "Apple Health · \($0)" } ?? "Apple Health"
            case .csv: return "CSV import"
            case .healthConnect: return "Health Connect"
            case .foodLog: return String(localized: "Food log")
            case .manual: return String(localized: "Manual")
            case nil: return nil
            }
        }
        let calories = name(nutrition.caloriesSource)
        let macros = name(nutrition.macrosSource)
        if let calories, let macros, calories != macros {
            return String(localized: "Calories: \(calories) · Macros: \(macros)")
        }
        return calories.map { String(localized: "Source: \($0)") }
    }

    static func macroMismatch(_ nutrition: NutritionDay) -> String? {
        guard let calories = nutrition.calories, let protein = nutrition.proteinG,
              let carbs = nutrition.carbsG, let fat = nutrition.fatG else { return nil }
        let macroCalories = protein * 4 + carbs * 4 + fat * 9
        guard abs(macroCalories - calories) > max(100, calories * 0.1) else { return nil }
        return String(localized: "Macros add up to about \(Int(macroCalories.rounded())) kcal; the logged calorie total remains authoritative.")
    }

    // MARK: - The formulas

    /// What Katch–McArdle is worth for this wearer, while it is not the formula in use. It is only as good as the
    /// body-fat figure: recommended on a scan, and flagged rather than recommended on a scale or tape estimate, whose
    /// few points of error can make it no better than Mifflin–St Jeor.
    static func offer(_ formula: BasalFormula, current: BasalFormula, bodyFat: BodyReading?) -> (text: String, recommended: Bool)? {
        guard formula.needsBodyFat, formula != current, let bodyFat else { return nil }
        return bodyFat.source == "dexa"
            ? (String(localized: "Recommended: your DEXA reading makes this the most accurate formula"), true)
            : (String(localized: "Your body-fat reading is an estimate, so this is not reliably better than Mifflin–St Jeor"), false)
    }

    /// Which formula the history stands on, under the list of them.
    static func historyNote(everSwitched: Bool) -> String {
        everSwitched
            ? String(localized: "The chosen formula applies to your whole history, so every day is compared on the same method.")
            : String(localized: "Mifflin–St Jeor is the default: the more accurate formula from height and weight. Earlier versions used revised Harris–Benedict; every day, past ones included, is now computed with Mifflin–St Jeor.")
    }

    /// Names the source of the body-fat figure, because Katch-McArdle is only as good as it is.
    static func restsOn(_ reading: BodyReading?) -> String {
        guard let reading else {
            return String(localized: "This formula needs a body-fat reading, and there is none yet.")
        }
        let value = reading.value.formatted(.number.precision(.fractionLength(1)))
        switch reading.source {
        case "dexa":
            return String(localized: "A DEXA reading of \(value) %. That is the strongest input this formula can have.")
        case "caliper", "bia", "inbody":
            return String(localized: "A measured reading of \(value) %. Good enough to work from, though less certain than a scan.")
        case "navy":
            return String(localized: "A tape estimate of \(value) %, which carries about ±4 percentage points. On a number that uncertain, this formula is not reliably better than the one it replaces — it is a different kind of wrong, not a smaller one.")
        default:
            return String(localized: "A reading of \(value) %. How much this formula improves on the last one depends entirely on how that figure was obtained.")
        }
    }

    /// The size of the step before it is taken: an unexplained one reads as a fault in the curve.
    static func switchStep(_ delta: Double) -> String {
        delta >= 0
            ? String(localized: "Your basal rate rises by \(Int(delta.rounded())) kcal a day")
            : String(localized: "Your basal rate falls by \(Int(abs(delta).rounded())) kcal a day")
    }

    // MARK: - The introduction

    static func aimText() -> String {
        // The catalogue's text ends with how the figure per kilogram once worked. It comes from the wearer's body fat
        // since 2026-11-27, which the sentence with the figure says.
        withoutLastParagraph(String(localized: "A target rate of change, not a calorie number. The calories follow from it.\n\nThe conversion uses 7 700 kcal per kilogram — the Wishnofsky convention from 1958. It is an approximation and it runs optimistic over months, because a body that has been in a deficit for a while burns a little less than it used to. Once you have logged enough intake and weigh-ins, Forge replaces it with your own observed figure."))
    }

    static func perKilogram(_ kcal: Double) -> String {
        String(localized: "Using about \(Int(kcal.rounded())) kcal per kilogram: what a kilogram holds for a body with your body fat. The usual 7,700 fits nobody exactly.")
    }

    static func corridorEnd(_ corridor: EnergyCorridor) -> String {
        guard let spread = corridor.spreadKcal else {
            return String(localized: "Only one route can answer so far. The others fill in as your strap records days and you log what you eat — and the comparison is what this screen is for.")
        }
        return String(localized: "They span \(Int(spread.rounded())) kcal a day. Plan against the middle, and let the routes that are still missing fill in — the balance figure in particular needs a couple of weeks before it says anything.")
    }

    /// What each step means in a day, so the ladder is a description rather than five adjectives.
    static func activityDetail(_ level: ActivityLevel) -> String {
        switch level {
        case .sedentary: return String(localized: "Seated most of the day, little walking")
        case .light:     return String(localized: "Some walking, one or two sessions a week")
        case .moderate:  return String(localized: "On your feet a fair amount, three to five sessions")
        case .high:      return String(localized: "Physical work or training most days")
        case .veryHigh:  return String(localized: "Hard training twice a day, or heavy manual work")
        }
    }

    // MARK: - Behind the info buttons

    enum Topic: String, CaseIterable { case corridor, pal, quality, balance, formula }

    static func topic(_ topic: Topic) -> (title: String, text: String) {
        switch topic {
        case .corridor:
            return (String(localized: "Why three numbers"),
                    String(localized: "Nobody can say how accurately a wearable measures a person's energy. Printing one maintenance figure would hide that behind a decimal point.\n\nSo you get three, from three independent routes: what a published formula predicts for a body like yours, what your wearable recorded, and what your intake and weight change imply. The last one is the only one that does not inherit the strap's conversion error, which makes it the check value rather than a third opinion.\n\nThe gap between them is the real output. A narrow corridor means the routes agree and you can plan against the middle. A wide one means you are guessing, and it is better to know that."))
        case .pal:
            return (String(localized: "Activity multipliers"),
                    String(localized: "The steps are conventions. They come from the literature and are what every calorie calculator uses, but nobody's actual life has a multiplier of exactly 1.55 — the ladder is a way of talking about activity, not a measurement of it.\n\nThat is the difference between this page and the other one. This page says what a formula predicts for a body like yours. The other says what your own days actually recorded."))
        case .quality:
            return (String(localized: "What counts as measured"),
                    String(localized: "A thirty-day average of which most days came from a step estimate is a formula calculation with extra steps. Calling it measured would be a claim Forge cannot support.\n\nSo a day counts as measured only when the burn came from a real energy source — Apple's own split or the strap's worn time — and enough of the day was covered. Days that do not meet that bar are still counted and shown, but they are not folded into the measured figure at a discount, because the weighting that would need would be invented.\n\nThe composition list says exactly which days came from where."))
        case .balance:
            // The catalogue's text ends by saying that this figure never corrects the daily one. The wearer can let it
            // (`BurnCorrection`), so that paragraph stays out.
            return (String(localized: "Intake and weight"),
                    withoutLastParagraph(String(localized: "Over a few weeks, what you ate minus what your weight did tells you what you actually burned — regardless of what any device thinks. That independence is the whole value: it is the one figure that does not inherit a wearable's conversion error.\n\nIt has its own weakness, and it runs one way. Self-reported intake is under-reported, commonly by 10 to 30 percent. Under-reported intake produces a low estimate here, and a low estimate makes your wearable look like it is overestimating. Before reading the gap as a device problem, it is worth asking whether the diary is complete.\n\nIt is never used to correct the daily figure. It sits beside it as a check.")))
        case .formula:
            // The catalogue's text ends by saying that a change never reaches back; since every choice applies to the
            // whole history, the sentence under the list says so instead.
            return (String(localized: "Which basal formula"),
                    withoutLastParagraph(String(localized: "Harris–Benedict and Mifflin-St Jeor both estimate basal metabolism from height, weight, age and sex. Katch-McArdle works from lean mass instead, which makes it the better formula when — and only when — the body-fat figure behind it is good.\n\nFed a tape estimate carrying ±4 percentage points, its error can be as large as what it replaced. So it is offered rather than applied, and the switch sheet names what your number rests on.\n\nA change applies from the day you make it and never backwards. Days already scored keep the formula that applied then, so the step in the curve sits at the date you chose, with a reason beside it."))
                        + "\n\n" + historyNote(everSwitched: true))
        }
    }

    /// `text` without its last paragraph: for a translated text whose end no longer holds, until the catalogue has a
    /// new one in every language.
    static func withoutLastParagraph(_ text: String) -> String {
        let parts = text.components(separatedBy: "\n\n")
        return parts.count > 1 ? parts.dropLast().joined(separator: "\n\n") : text
    }
}

/// The energy plan and the weight goal each carry a rate per week. The goal leads: the plan shows the rate the goal
/// implies and offers to take it, on both phones.
enum WeightGoalRate {
    /// The plan's own range and step, kilograms a week.
    static let range = -1.0...0.5
    static let step = 0.05

    /// The weekly change an active weight goal needs from `current` to its target by its date, clamped to the plan's
    /// range and rounded to its step. Nil without a target, a date at least a week away or a weight to start from.
    static func implied(goal: CoachGoal, current: Double?, now: Date = Date()) -> Double? {
        guard goal.status == .active, let target = goal.target, let weeks = goal.weeksRemaining(from: now), weeks >= 1,
              let current = current ?? goal.baseline else { return nil }
        let raw = (target - current) / weeks
        return (min(range.upperBound, max(range.lowerBound, raw)) / step).rounded() * step
    }

    /// Whether the plan's own rate is far enough from the goal's to say so.
    static func differs(_ implied: Double, from planned: Double) -> Bool { abs(implied - planned) >= step - 1e-9 }

    static func sentence(_ implied: Double) -> String {
        String(localized: "Your weight goal needs about \(UnitFormatter.weeklyRate(implied, decimals: 2)) a week to reach its date.")
    }
}
