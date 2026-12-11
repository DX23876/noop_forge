#if os(iOS)
import SwiftUI
import StrandTraining

// The validator's and the audit's findings in plain words (ui-brief.md §6). Repairs say what the engine changed;
// notes say what a coach would notice. Never an alarm, never a promise about injuries (§9.2). The numbers come in the
// finding's `values`; a missing value falls back to the sentence without it.
//
// Analysis migration required: no.

enum StudioFindingText {
    static func sentence(_ f: StudioFinding, goals: [StudioGoal]) -> String {
        let v = f.values
        func goalName() -> String {
            v["goal"].flatMap { id in goals.first { $0.id == id } }.map(StudioGoalText.title) ?? ""
        }
        func region() -> String {
            v["region"].flatMap(TrainingBodyRegion.init(rawValue:)).map(StudioRegionText.name) ?? ""
        }
        switch f.code {
        case .unknownExercise:
            if let name = v["replacement"] { return String(localized: "An exercise not in the catalogue was replaced with \(name).") }
            return String(localized: "An exercise not in the catalogue was replaced with a close match.")
        case .exerciseMerged:
            return String(localized: "Two names for the same exercise were merged into one.")
        case .unsafeForLimits:
            return String(localized: "Your health settings ask to hold off training for now, so no plan is built.")
        case .sparedPartLoaded:
            return String(localized: "An exercise that loads a part you asked to spare was swapped for a gentler one.")
        case .missingEquipment:
            return String(localized: "An exercise needed equipment you do not have; it was swapped.")
        case .enduranceJumpCapped:
            return String(localized: "A week grew faster than your body is used to; it was kept to a steadier step.")
        case .sessionTooLongForDay:
            return String(localized: "A session was longer than the time you have that day; it was shortened.")
        case .hardDaysTooClose:
            return String(localized: "Two hard sessions were too close together; one moved.")
        case .legsBeforeKeySession:
            return String(localized: "A heavy leg day sat right before a key session; it moved so your legs are fresh.")
        case .tooManyHardSetsForRegion:
            return region().isEmpty ? String(localized: "One body region had more hard sets than usual for you; extra sets were trimmed.")
                : String(localized: "\(region()) had more hard sets than usual for you; extra sets were trimmed.")
        case .maxStrengthHeldBack:
            return String(localized: "Your health settings hold back maximal lifts, so the lowest repetitions were raised to 6.")
        case .doubleDayNotAllowed:
            return String(localized: "Two sessions fell on a day you wanted only one; one moved.")
        case .easyShareLow:
            return String(localized: "Less of the endurance time is easy than usually works well. More easy minutes help the hard ones count.")
        case .easyShareHigh:
            return String(localized: "Almost all endurance time is easy. That is fine for building a base; a goal with a date may want a bit more pace later.")
        case .regionUnderTarget:
            return region().isEmpty ? String(localized: "One body region gets few hard sets for your goal.")
                : String(localized: "\(region()) gets few hard sets for your goal.")
        case .regionOverTolerance:
            return region().isEmpty ? String(localized: "One body region gets more hard sets than you have handled before.")
                : String(localized: "\(region()) gets more hard sets than you have handled before.")
        case .goalUncovered:
            return goalName().isEmpty ? String(localized: "One goal gets little training in this plan.")
                : String(localized: "\(goalName()) gets little training in this plan.")
        case .noLighterWeek:
            return String(localized: "There is a long stretch without a lighter week. One every few weeks helps the training sink in.")
        case .loadRampSteep:
            return String(localized: "The load rises quickly from one week to the next here.")
        case .monotonousWeek:
            return String(localized: "Every session has the same effort for weeks. A little variety keeps training moving.")
        case .interferenceSameDay:
            return String(localized: "Strength and a hard endurance session share a day with little time between. Strength first, or a few hours apart, works better.")
        case .noRestDay:
            return String(localized: "This week has no day without training.")
        case .pushPullUneven:
            return String(localized: "More pushing than pulling this week. A row or a pull-down would even it out.")
        case .noSingleLegWork:
            return String(localized: "No single-leg work this week. A lunge or split squat now and then helps both legs keep up.")
        case .balanceDaysShort:
            return String(localized: "Fewer than three balance days this week. Three short sessions are recommended by the WHO for people over 65.")
        case .matchEveTooHard:
            return String(localized: "The day before a match holds more than a light day. Up to 30 easy minutes or mobility keeps your legs fresh.")
        case .matchRecoveryShort:
            return String(localized: "The day after a match holds more than a recovery day. Mobility or up to 30 easy minutes helps you recover.")
        }
    }
}
#endif
