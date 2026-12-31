import Foundation
import StrandCore

// Whose picture stands on a page. A picture with a person comes with a man and a woman, and the wearer gets the one that fits their
// profile. Both phones ask here; Android names the assets in snake case (`goalPhoto_run_f`, `goal_photo_run_f`).
//
// Analysis migration required: no.

enum WearerPicture {
    /// Where Android's app puts the person of the profile for the shared core ("m", "f", or "" when nobody said). The iPhone never
    /// writes it: there the profile itself is read.
    static let saidKey = "pictures.person"

    /// The person the profile names, nil when it does not say.
    static func person(_ d: UserDefaults = .standard) -> MedalSeries.Person? {
        if let said = d.string(forKey: saidKey) { return MedalSeries.Person(rawValue: said) }
        return MedalSeries.Person(sex: d.string(forKey: "profile.sex") ?? "", bodyFormulaSex: d.string(forKey: "profile.bodyFormulaSex") ?? "")
    }

    /// The picture `asset` with the wearer in it. One without a person, or a profile that does not say, keeps `asset` itself.
    static func name(_ asset: String, person: MedalSeries.Person? = WearerPicture.person()) -> String {
        guard let person, let pair = pairs.first(where: { $0.man == asset || $0.woman == asset }) else { return asset }
        return person == .man ? pair.man : pair.woman
    }

    struct Pair: Equatable, Sendable { let man: String, woman: String }

    /// Every picture that exists with both. `Tools/test_wearer_pictures.py` holds this list against both phones' files.
    static let pairs: [Pair] = [
        Pair(man: "ageLessIntroPhoto_m", woman: "ageLessIntroPhoto"),
        Pair(man: "dietGoal_gain_m", woman: "dietGoal_gain_f"),
        Pair(man: "dietGoal_recomp_m", woman: "dietGoal_recomp_f"),
        Pair(man: "dietPhoto_start_m", woman: "dietPhoto_start"),
        Pair(man: "emptyJournal_m", woman: "emptyJournal"),
        Pair(man: "goalJourneyPhoto", woman: "goalJourneyPhoto_f"),
        Pair(man: "goalPhoto_run", woman: "goalPhoto_run_f"),
        Pair(man: "intervalsHero", woman: "intervalsHero_f"),
        Pair(man: "msg_heat_fountain", woman: "msg_heat_shade"),
        Pair(man: "racePhoto_trail_m", woman: "racePhoto_trail_f"),
        Pair(man: "studioPhoto_climbing_m", woman: "studioPhoto_climbing_f"),
        Pair(man: "studioPhoto_hiit_m", woman: "studioPhoto_hiit_f"),
        Pair(man: "studioPhoto_hybrid", woman: "studioPhoto_hybrid_f"),
        Pair(man: "studioPhoto_martialarts_m", woman: "studioPhoto_martialarts_f"),
        Pair(man: "studioPhoto_mobility", woman: "studioPhoto_mobility_f"),
        Pair(man: "studioPhoto_quick", woman: "studioPhoto_quick_f"),
        Pair(man: "studioPhoto_skiing_m", woman: "studioPhoto_skiing_f"),
        Pair(man: "studioPhoto_triathlon_m", woman: "studioPhoto_triathlon_f"),
        Pair(man: "trainingPlanRun", woman: "trainingPlanRunFemale"),
        Pair(man: "trainingPlanWalk", woman: "trainingPlanWalkFemale"),
    ]
}
