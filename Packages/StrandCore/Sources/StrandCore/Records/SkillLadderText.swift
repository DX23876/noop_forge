// i18n: data (catalogue phrases; the translations travel with the package's text file until the catalogue has them)
import Foundation
import StrandTraining

/// The words of the skill ladders, for both phones. The steps carry the catalogue's names.
///
/// Analysis migration required: no. Words only.
public enum SkillLadderText {
    public static let title = CatalogPhrase("skills.title", "First pull-up and other skills")
    public static let intro = CatalogPhrase("skills.intro", "Step by step to something you cannot do yet. Your logged sets move you on.")
    public static let train = CatalogPhrase("skills.train", "Train this step")
    public static let add = CatalogPhrase("skills.add", "Add to a workout")
    public static let pickWorkout = CatalogPhrase("skills.pick", "Which workout?")
    public static let noWorkout = CatalogPhrase("skills.noWorkout", "You have no workout of your own yet. Train the step on its own for now.")
    public static let pace = CatalogPhrase("skills.pace", "Two or three times a week is plenty, with a day in between. Pain is a reason to stop.")
    public static let now = CatalogPhrase("skills.now", "Your step now")
    public static let reached = CatalogPhrase("skills.reached", "You can do it")

    public static func name(_ l: SkillLadder) -> CatalogPhrase {
        switch l {
        case .pullUp: return CatalogPhrase("skills.pullUp", "First pull-up")
        case .pushUp: return CatalogPhrase("skills.pushUp", "First push-up")
        case .dip: return CatalogPhrase("skills.dip", "First dip")
        case .pistol: return CatalogPhrase("skills.pistol", "First pistol squat")
        case .handstand: return CatalogPhrase("skills.handstand", "First handstand")
        }
    }

    /// A step's name: the catalogue's title. Two entries carry "(Male)" for their picture; everybody does the exercise.
    public static func step(_ exerciseId: String, english: String, languageTag: String = ExerciseTitles.languageTag) -> String {
        let full = ExerciseTitles.title(id: exerciseId, english: english, languageTag: languageTag)
        guard ["exdb:3211", "exdb:1759"].contains(exerciseId) else { return full }
        // "Single Leg Squat (Pistol) Male": here the bracket is the name.
        if full.hasSuffix(" Male") { return String(full.dropLast(5)) }
        guard let open = full.lastIndex(where: { $0 == "(" || $0 == "（" }) else { return full }
        let short = full[..<open].trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? full : short
    }

    /// The mark for moving on.
    public static func mark(_ s: SkillLadders.StepState) -> CatalogPhrase {
        if s.holdS != nil { return CatalogPhrase("skills.mark.hold", "Hold it once for about ten seconds.") }
        if s.reps == 1 { return CatalogPhrase("skills.mark.one", "One clean repetition is all it takes.") }
        return CatalogPhrase("skills.mark.sets", "Move on after %lld sets of %lld on two different days.", [.int(s.sets), .int(s.reps)])
    }

    /// Where the wearer stands on a step.
    public static func state(_ s: SkillLadders.StepState) -> CatalogPhrase {
        if s.needed > 1, s.days == 1 { return CatalogPhrase("skills.state.oneDay", "Done on one day. Once more and you move on.") }
        if s.lastDay == nil { return CatalogPhrase("skills.state.new", "Not trained yet.") }
        return CatalogPhrase("skills.state.best", "Your longest set so far: %lld.", [.int(s.bestReps)])
    }

    public static func since(_ day: String) -> CatalogPhrase { CatalogPhrase("skills.since", "Since %@", [.text(day)]) }
    public static func stepOf(_ n: Int, _ all: Int) -> CatalogPhrase { CatalogPhrase("skills.stepOf", "Step %lld of %lld", [.int(n), .int(all)]) }
    public static func isIn(_ workout: String) -> CatalogPhrase { CatalogPhrase("skills.isIn", "It is in your workout %@.", [.text(workout)]) }
}
