// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-year-routes-strings.md until the catalogue has them)
import Foundation

/// The words of the year in sport, English as the key (`CatalogPhrase`). Numbers with a unit are not in them: a page writes
/// those in the wearer's units.
public enum YearText {
    public static func title(_ y: YearInSport) -> CatalogPhrase { title(year: y.year, isRunning: y.isRunning) }

    public static func title(year number: Int, isRunning: Bool) -> CatalogPhrase {
        let year = CatalogPhrase.Argument.text(String(number))
        return isRunning ? CatalogPhrase("year.title.running", "Your sport in %@ so far", [year]) : CatalogPhrase("year.title", "Your sport in %@", [year])
    }

    public static func title(_ kind: YearInSport.Kind) -> CatalogPhrase {
        let id = "year.chapter.\(kind.rawValue)"
        switch kind {
        case .time: return CatalogPhrase(id, "Training time")
        case .distance: return CatalogPhrase(id, "Distance")
        case .climb: return CatalogPhrase(id, "Climb")
        case .days: return CatalogPhrase(id, "Days with training")
        case .weeks: return CatalogPhrase(id, "Weeks of training")
        case .strongestMonth: return CatalogPhrase(id, "Your strongest month")
        case .sport: return CatalogPhrase(id, "Your favourite sport")
        case .exercise: return CatalogPhrase(id, "Your favourite exercise")
        case .partOfDay: return CatalogPhrase(id, "Your time of day")
        case .bestTimes: return CatalogPhrase(id, "Best times")
        case .records: return CatalogPhrase(id, "Records")
        case .restingHeartRate: return CatalogPhrase(id, "Resting heart rate")
        case .hrv: return CatalogPhrase(id, "HRV")
        case .medals: return CatalogPhrase(id, "Medals")
        }
    }

    /// One sentence under the number: what it counts and what it rests on.
    public static func line(_ c: YearInSport.Chapter) -> CatalogPhrase {
        let n = c.basis ?? 0, of = c.basisOf ?? 0
        switch c.kind {
        case .time: return CatalogPhrase("year.line.time", "In %lld sessions.", [.int(n)])
        case .distance:
            return n == of ? CatalogPhrase("year.line.distance.all", "Measured in all %lld sessions of endurance and other cardio.", [.int(n)])
                : CatalogPhrase("year.line.distance", "Measured in %lld of %lld sessions of endurance and other cardio.", [.int(n), .int(of)])
        case .climb:
            return n == of ? CatalogPhrase("year.line.climb.all", "Uphill, measured in all %lld sessions of endurance and other cardio.", [.int(n)])
                : CatalogPhrase("year.line.climb", "Uphill, measured in %lld of %lld sessions of endurance and other cardio.", [.int(n), .int(of)])
        case .days: return CatalogPhrase("year.line.days", "Days with at least ten minutes of training. The others were for recovery.")
        case .weeks: return CatalogPhrase("year.line.weeks", "Weeks with training on at least two days, in total. Breaks cost nothing.")
        case .strongestMonth: return CatalogPhrase("year.line.strongestMonth", "The month with the most training time.")
        case .sport: return CatalogPhrase("year.line.sport", "%lld of %lld sessions.", [.int(n), .int(of)])
        case .exercise: return CatalogPhrase("year.line.exercise", "In %lld sessions, more than any other.", [.int(n)])
        case .partOfDay: return CatalogPhrase("year.line.partOfDay", "%lld of %lld sessions began then.", [.int(n), .int(of)])
        case .bestTimes: return CatalogPhrase("year.line.bestTimes", "The fastest of the year, found inside your recorded routes.")
        case .records: return CatalogPhrase("year.line.records", "Heavier or farther than ever before.")
        case .restingHeartRate: return CatalogPhrase("year.line.restingHeartRate", "The average of %lld nights.", [.int(n)])
        case .hrv: return CatalogPhrase("year.line.hrv", "How much your heart rate varies between beats, the average of %lld nights.", [.int(n)])
        case .medals: return CatalogPhrase("year.line.medals", "Earned in this year.")
        }
    }

    /// Beside the number of the year before.
    public static func before(_ y: YearInSport) -> CatalogPhrase {
        y.isRunning ? CatalogPhrase("year.before.running", "The year before up to the same day (%@)", [.text(String(y.year - 1))])
            : CatalogPhrase("year.before", "The year before (%@)", [.text(String(y.year - 1))])
    }

    public static func partOfDay(_ raw: String) -> CatalogPhrase {
        switch raw {
        case "morning": return CatalogPhrase("year.part.morning", "Morning")
        case "afternoon": return CatalogPhrase("year.part.afternoon", "Afternoon")
        case "evening": return CatalogPhrase("year.part.evening", "Evening")
        default: return CatalogPhrase("year.part.night", "Night")
        }
    }

    /// In a shared picture, for a name the wearer wrote.
    public static func hidden(_ kind: YearInSport.Name.Kind) -> CatalogPhrase {
        switch kind {
        case .sport: return CatalogPhrase("year.hidden.sport", "Another sport")
        case .exercise: return CatalogPhrase("year.hidden.exercise", "Another exercise")
        case .goal, .partOfDay: return CatalogPhrase("year.hidden.goal", "A goal of your own")
        }
    }

    public static let bestEver = CatalogPhrase("year.bestEver", "Still your best")
    public static func empty(_ year: Int) -> CatalogPhrase {
        CatalogPhrase("year.empty", "Not enough training in %@ yet. This page begins with %lld sessions.", [.text(String(year)), .int(YearInSport.Rules.sessions)])
    }
    /// Above the chapters while a pair waits for an answer.
    public static func undecided(_ n: Int) -> CatalogPhrase? {
        switch n {
        case ..<1: return nil
        case 1: return CatalogPhrase("year.undecided.one", "One session may be stored twice. Answer the question in Training and it counts once.")
        default: return CatalogPhrase("year.undecided", "%lld sessions may be stored twice. Answer the questions in Training and they count once.", [.int(n)])
        }
    }
    public static let shareNote = CatalogPhrase("year.share.note", "A shared picture leaves out names you wrote yourself, the hours you train at, where your ways begin and end, and every way near your private places.")
    public static let shareHealth = CatalogPhrase("year.share.health", "Show heart values on shared pictures")
}
