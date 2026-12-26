// i18n: data
import Foundation

/// The words of medals and suggestions, as catalogue phrases (`CatalogPhrase`). Weights and distances are not in them: a
/// screen writes those in the wearer's units from the numbers beside.
public enum MedalText {
    public static func title(_ medal: Medals.Medal) -> CatalogPhrase { title(medal.kind, count: Int(medal.value ?? 0)) }

    public static func title(_ kind: Medals.Kind, count: Int) -> CatalogPhrase {
        switch kind {
        case .weight: return CatalogPhrase("medal.weight.title", "New best weight")
        case .distance: return CatalogPhrase("medal.distance.title", "Longest distance")
        case .recordCount: return CatalogPhrase("medal.recordCount.title", "%lld records", [.int(count)])
        case .trainingWeeks:
            return count == 1 ? CatalogPhrase("medal.trainingWeeks.first", "First week of training")
                : CatalogPhrase("medal.trainingWeeks.title", "%lld weeks of training", [.int(count)])
        case .strengthWeeks:
            return count == 1 ? CatalogPhrase("medal.strengthWeeks.first", "First week of strength training")
                : CatalogPhrase("medal.strengthWeeks.title", "%lld weeks of strength training", [.int(count)])
        case .goal: return CatalogPhrase("medal.goal.title", "Goal reached")
        }
    }

    /// How it is earned, one sentence.
    public static func line(_ kind: Medals.Kind) -> CatalogPhrase {
        switch kind {
        case .weight: return CatalogPhrase("medal.weight.line", "You lifted more in this exercise than ever before.")
        case .distance: return CatalogPhrase("medal.distance.line", "You went farther in this sport than ever before.")
        case .recordCount: return CatalogPhrase("medal.recordCount.line", "Best weights and longest distances, counted together.")
        case .trainingWeeks:
            return CatalogPhrase("medal.trainingWeeks.line", "Weeks with training on at least two days, in total. Breaks cost nothing.")
        case .strengthWeeks:
            return CatalogPhrase("medal.strengthWeeks.line", "Weeks with strength training on at least two days, in total. Breaks cost nothing.")
        case .goal: return CatalogPhrase("medal.goal.line", "You set this goal and reached it.")
        }
    }

    public static func group(_ group: Medals.Group) -> CatalogPhrase {
        switch group {
        case .records: return CatalogPhrase("medal.group.records", "Records")
        case .goals: return CatalogPhrase("medal.group.goals", "Goals")
        case .weeks: return CatalogPhrase("medal.group.weeks", "Weeks")
        }
    }

    public static func title(_ kind: Quests.Kind) -> CatalogPhrase {
        switch kind {
        case .trainingMinutes: return CatalogPhrase("quest.minutes.title", "A little more training time")
        case .distance: return CatalogPhrase("quest.distance.title", "A little farther")
        case .strengthSets: return CatalogPhrase("quest.sets.title", "A few more sets")
        }
    }

    /// Under every suggestion.
    public static let scope = CatalogPhrase("quest.scope", "A little above your usual week. Take it or leave it.")

    public static func rest(_ rest: Quests.Rest) -> CatalogPhrase {
        let id = "quest.rest.\(rest.rawValue)"
        switch rest {
        case .advice: return CatalogPhrase(id, "Recovery comes first today. This can wait.")
        case .comeback: return CatalogPhrase(id, "Find your way back first. Suggestions come later.")
        case .noProgression: return CatalogPhrase(id, "This is no time for more. Suggestions rest for now.")
        case .learning: return CatalogPhrase(id, "After three weeks with training you will find suggestions here.")
        case .belowUsual: return CatalogPhrase(id, "Last week was lighter than usual. Your usual week is plenty.")
        case .lateInWeek: return CatalogPhrase(id, "New suggestions come at the start of next week.")
        }
    }
}
