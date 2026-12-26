// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of moving a day of the plan (`PlanMove`). The days and sessions stand beside them as data.
public enum PlanMoveText {
    public static let title = CatalogPhrase("planMove.title", "Move for this week")
    public static let onlyThisWeek = CatalogPhrase("planMove.onlyThisWeek", "Only this week changes. The coming weeks stay as they are.")
    public static let nothingFollows = CatalogPhrase("planMove.nothing", "Fits well into the week.")

    public static func way(_ w: PlanMove.Way) -> CatalogPhrase {
        switch w {
        case .move: return CatalogPhrase("planMove.way.move", "Move to the free day")
        case .swap: return CatalogPhrase("planMove.way.swap", "Swap the two days")
        case .push: return CatalogPhrase("planMove.way.push", "Move the following sessions one day later")
        case .join: return CatalogPhrase("planMove.way.join", "Do both on the same day")
        }
    }

    public static func warning(_ k: PlanMove.Warning.Kind) -> CatalogPhrase {
        switch k {
        case .hardBackToBack: return CatalogPhrase("planMove.warning.hardBackToBack", "Two hard days follow each other.")
        case .twoHardOnOneDay: return CatalogPhrase("planMove.warning.twoHard", "Two hard sessions fall on one day.")
        case .longBesideRace: return CatalogPhrase("planMove.warning.longBesideRace", "A long session lands close to your race.")
        case .legsBeforeKey: return CatalogPhrase("planMove.warning.legsBeforeKey", "Heavy leg training lands the day before your most important run or ride of the week.")
        case .onRaceDay: return CatalogPhrase("planMove.warning.onRaceDay", "Another session lands on your race day.")
        case .twoSessions: return CatalogPhrase("planMove.warning.twoSessions", "The day gets more sessions than you planned for it.")
        case .moreTimeThanUsual: return CatalogPhrase("planMove.warning.moreTime", "The day gets longer than the time you set for it.")
        case .noTrainingDay: return CatalogPhrase("planMove.warning.noTrainingDay", "You set this day as free of training.")
        }
    }

    public static func refusal(_ r: PlanMove.Refusal) -> CatalogPhrase {
        switch r {
        case .nothingToMove: return CatalogPhrase("planMove.refusal.nothing", "There is no session to move.")
        case .fixed: return CatalogPhrase("planMove.refusal.fixed", "This day is fixed: a race, an appointment or a session you have done.")
        case .past: return CatalogPhrase("planMove.refusal.past", "Choose today or a later day.")
        case .otherWeek: return CatalogPhrase("planMove.refusal.otherWeek", "A session can move within its week of the plan.")
        }
    }
}
