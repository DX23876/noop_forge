import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words the energy pages use for where a figure came from, how certain it is and how it was made. Compiled into
/// the shared core too, so the iPhone and Android say the same sentence about the same day.
/// Analysis migration required: no.
enum EnergyProvenance {

    /// The model generation, read back out of the version string rather than restated. The literal
    /// "v5" that used to sit in the row below outlived the v6 bump and would have gone on claiming a
    /// generation the app no longer runs, on the one screen whose whole job is saying what produced
    /// the number.
    static var modelGeneration: String {
        WhoopDailyEnergyEstimate.modelVersion.split(separator: "-").last.map(String.init) ?? ""
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded())) %"
    }

    static func sourceLabel(_ source: EnergySource) -> String {
        switch source {
        case .appleSplit:     return String(localized: "Apple Health (active + basal)")
        case .strapWornTime:  return String(localized: "Strap, worn-time estimate")
        case .mixed:          return String(localized: "Several sources")
        case .stepsEstimate:  return String(localized: "Steps estimate")
        case .loggedActivity: return String(localized: "Logged sessions + steps")
        case .profileOnly:    return String(localized: "Profile only")
        }
    }

    static func confidenceLabel(_ confidence: ScoreConfidence) -> String {
        switch confidence {
        case .solid:       return String(localized: "High")
        case .building:    return String(localized: "Partial")
        case .calibrating: return String(localized: "Low")
        }
    }

    /// "WHOOP · 87 % captured · ±8 %", nil when there's no coverage percentage to summarize
    /// (`coverage.energy` is only ever set for a WHOOP or Apple source; steps/profile days don't have
    /// a wear-duration signal, so this line would either fabricate a "0%" or need its own qualifier;
    /// the rows of the calculation page already cover those honestly, unaided).
    ///
    /// "WHOOP" and "Apple Health" are brand names, never translated, the same treatment the
    /// "Model" row gives "WHOOP · N kcal". `uncertaintyFraction` is populated only for a WHOOP day
    /// (`EnergyEngine.summarize`: `clean.strapTotalKcal == nil ? nil : ...`), so the ± term appears
    /// there and there only; nothing here needs to special-case that.
    static func compactLine(_ s: DailyEnergySummary) -> String? {
        guard let energy = s.coverage.energy else { return nil }
        let source: String
        switch s.source {
        case .strapWornTime: source = "WHOOP"
        case .appleSplit:    source = "Apple Health"
        case .mixed, .stepsEstimate, .loggedActivity, .profileOnly: return nil
        }
        var line = "\(source) · \(percent(energy)) \(String(localized: "captured"))"
        if let uncertainty = s.uncertaintyFraction {
            line += " · ±\(Int((uncertainty * 100).rounded())) %"
        }
        return line
    }
}

/// What a day's figure rests on, in one sentence under it: nothing on a solidly measured day, since a caption that
/// appears on every day teaches people to stop reading it.
enum EnergyQualityNote {
    /// The one place that decides whether Forge may blame the absence on there being no device. "No device recorded
    /// energy today" is true for someone with no strap; it is false for someone wearing one that simply has not
    /// offloaded yet, and telling them their strap recorded nothing sends them looking for a fault that does not
    /// exist. Only today can be waiting on a sync; a past day with no energy is finished being measured.
    static func awaitsSync(strapPaired: Bool, lastStrapSync: Date?, day: String, now: Date = Date(),
                           calendar: Calendar = .current) -> Bool {
        guard strapPaired, day == StoreReader.localDayKey(now) else { return false }
        guard let lastStrapSync else { return true }
        return lastStrapSync < calendar.startOfDay(for: now)
    }

    static func text(_ s: DailyEnergySummary, strapPaired: Bool, lastStrapSync: Date?, now: Date = Date()) -> String? {
        // A past day is "this day", not "today": the page also shows any day picked from the history.
        let past = s.day != StoreReader.localDayKey(now)
        switch s.source {
        case .profileOnly, .stepsEstimate, .loggedActivity:
            if awaitsSync(strapPaired: strapPaired, lastStrapSync: lastStrapSync, day: s.day, now: now) {
                // With no figure on the page there is no estimate to explain, only the strap that has not synced.
                return s.totalBurnedSoFar == nil
                    ? String(localized: "Your strap hasn't synced today yet.")
                    : String(localized: "Your strap hasn't synced today yet — this is an estimate until it does.")
            }
            return modelled(s.source, past: past)
        case .appleSplit, .strapWornTime, .mixed:
            switch s.confidence {
            case .solid:       return nil
            case .building:    return String(localized: "Partly estimated — your device didn't cover the whole day.")
            case .calibrating: return past ? String(localized: "Mostly estimated — very little of this day was recorded.")
                                           : String(localized: "Mostly estimated — very little of today was recorded.")
            }
        }
    }

    private static func modelled(_ source: EnergySource, past: Bool) -> String {
        switch source {
        case .stepsEstimate:
            return past ? String(localized: "Estimated from steps: no device recorded energy on this day.")
                        : String(localized: "Estimated from steps: no device recorded energy today.")
        case .loggedActivity:
            return past
                ? String(localized: "Estimated from your logged sessions and steps: no device recorded energy on this day.")
                : String(localized: "Estimated from your logged sessions and steps: no device recorded energy today.")
        default:
            return past
                ? String(localized: "No wearable data for this day — this is your estimated basal rate, not a measurement.")
                : String(localized: "No wearable data for today yet — this is your estimated basal rate, not a measurement.")
        }
    }
}

/// "How this was calculated": the day's figure taken apart, row by row, for the page behind "Data quality &
/// calculation". The iPhone draws these rows with `EnergyCalculationView`, Android with its own page.
enum EnergyCalculationRows {
    /// One row (a label with its value) or, without a label, a sentence under the row before it.
    struct Item: Encodable, Equatable {
        var label: String?
        var value: String?
        var note: String?

        static func row(_ label: String, _ value: String) -> Item { Item(label: label, value: value) }
        static func note(_ text: String) -> Item { Item(note: text) }
    }

    /// `model` is the day's stored model row, for the aerobic ceiling its workouts were priced with.
    static func provenance(_ s: DailyEnergySummary, model: WhoopDailyEnergyRow?, heightCm: Double,
                           bodyUnits: UnitSystem) -> [Item] {
        var out: [Item] = [.row(String(localized: "Source"), EnergyProvenance.sourceLabel(s.source))]
        if let sessions = s.loggedActivityKcal, sessions > 0 {
            // The row that answers the question this whole path exists for. Without it, a day whose
            // sessions WERE counted looks exactly like a day whose sessions were ignored, and the only
            // way to tell is to do the arithmetic by hand.
            let kcal = "\(Int(sessions.rounded()).formatted(.number.grouping(.automatic))) kcal"
            out.append(.row(String(localized: "From logged sessions"),
                            s.loggedActivityIsEstimated ? "\(kcal) · \(String(localized: "estimated"))" : kcal))
            if s.loggedActivityIsEstimated {
                out.append(.note(String(localized: "At least one session had no energy recorded, so Forge estimated it from its average heart rate, or from the activity's published energy cost when there was none.")))
            }
        }
        if let energy = s.coverage.energy {
            out.append(.row(String(localized: "Energy coverage"), EnergyProvenance.percent(energy)))
        }
        if let movement = s.coverage.movement {
            out.append(.row(String(localized: "Hours with movement"), EnergyProvenance.percent(movement)))
        }
        if let bmr = s.estimatedBMR24h {
            out.append(.row(String(localized: "Estimated basal rate per 24 h"), String(localized: "\(whole(bmr)) kcal/day")))
        }
        if let weight = s.modelWeightKg {
            let source = s.modelWeightSource == "history" ? String(localized: "weight history") : String(localized: "profile")
            out.append(.row(String(localized: "Body weight used"), "\(UnitFormatter.massText(weight, system: bodyUnits)) · \(source)"))
        }
        if let raw = s.rawWhoopTotalKcal {
            out.append(.row(String(localized: "Model"), "WHOOP \(EnergyProvenance.modelGeneration) · \(Int(raw.rounded())) kcal"))
        }
        if let uncertainty = s.uncertaintyFraction {
            out.append(.row(String(localized: "Confidence"), "±\(Int((uncertainty * 100).rounded())) %"))
        }
        if let model { out += ceiling(model, heightCm: heightCm, bodyUnits: bodyUnits) }
        if s.unresolvedElevatedHRSeconds > 0 {
            let minutes = Int((Double(s.unresolvedElevatedHRSeconds) / 60).rounded())
            out.append(.row(String(localized: "Unexplained elevated heart rate"), String(localized: "\(minutes) min")))
            out.append(.note(String(localized: "This time had elevated heart rate without confirmed movement or a workout. Forge does not count it as activity and widens the uncertainty range.")))
        }
        return out
    }

    /// Which VO₂max the day's workouts were scaled to, and where it came from: the question a wrong workout figure
    /// raises first.
    private static func ceiling(_ model: WhoopDailyEnergyRow, heightCm: Double, bodyUnits: UnitSystem) -> [Item] {
        guard let peak = model.peakMET else {
            return [.row(String(localized: "VO₂max for workouts"), String(localized: "not known yet")),
                    .note(String(localized: "No resting heart rate yet, so workouts are priced from the activity's published energy cost."))]
        }
        let vo2 = (peak * PeakMETResolver.mlPerMET).formatted(.number.precision(.fractionLength(1)))
        var out: [Item] = [.row(String(localized: "VO₂max for workouts"), "\(vo2) ml/kg/min · \(ceilingSource(model))")]
        if PeakMETResolver.measurementAdvised(source: model.peakMETSource.flatMap(PeakMETResolution.Source.init(rawValue:)),
                                              weightKg: model.weightKg, heightCm: heightCm) {
            out.append(.note(String(localized: "Estimated from a formula that is not validated above a BMI of 40, so it can read well above your real value. A measurement is more accurate: an outdoor walk with an Apple Watch, or a lab value entered here.")))
        }
        if let measured = model.measuredVO2max, let at = model.measuredWeightKg, abs(at - model.weightKg) >= 0.5 {
            let measuredText = measured.formatted(.number.precision(.fractionLength(1)))
            let atText = UnitFormatter.massText(at, system: bodyUnits)
            let nowText = UnitFormatter.massText(model.weightKg, system: bodyUnits)
            out.append(.note(String(localized: "Measured \(measuredText) ml/kg/min at \(atText), converted to \(nowText).")))
        }
        return out
    }

    private static func ceilingSource(_ model: WhoopDailyEnergyRow) -> String {
        let date = model.peakMETSourceDay.flatMap(WeightSeries.date(forDay:))
            .map { $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
        switch model.peakMETSource {
        case PeakMETResolution.Source.manual.rawValue:
            return String(localized: "entered \(date)")
        case PeakMETResolution.Source.appleWatch.rawValue:
            return String(localized: "Apple Watch, \(date)")
        default:
            return String(localized: "estimated, activity level \(model.activityLevel ?? 1)")
        }
    }

    /// Kilocalories with their thousands grouped, as the corridor beside them shows them.
    private static func whole(_ kcal: Double) -> String { kcal.rounded().formatted(.number.precision(.fractionLength(0))) }

    /// The long-horizon estimate from food and weigh-ins, a comparison and never a replacement for the day's figure.
    /// It exists only after enough complete history; absence is quieter and more honest than a permanently
    /// "learning" card for someone who does not track food. `scaleApplies` leaves out the sentence saying that the
    /// scale never touches the strap's burn, once the wearer let it.
    static func adaptive(_ e: AdaptiveExpenditureEstimate, scaleApplies: Bool) -> [Item] {
        let centre = whole(e.estimatedDailyKcal), lower = whole(e.lowerBoundKcal), upper = whole(e.upperBoundKcal)
        var out: [Item] = [
            .row(String(localized: "Estimated daily average"), "~" + String(localized: "\(centre) kcal/day") + " · \(lower)–\(upper)"),
            .row(String(localized: "Observation window"), String(localized: "\(e.windowDays) days")),
            .row(String(localized: "Logged intake coverage"), EnergyProvenance.percent(e.intakeCoverage)),
        ]
        if !scaleApplies {
            out.append(.note(String(localized: "Calculated retrospectively from imported calories-in and your weight trend. It is a separate estimate and does not replace or calibrate today's WHOOP burn.")))
        }
        return out
    }

    static func adaptiveConfidence(_ confidence: AdaptiveExpenditureConfidence) -> String {
        switch confidence {
        case .building: return String(localized: "Building")
        case .moderate: return String(localized: "Moderate")
        case .high:     return String(localized: "High")
        }
    }
}
