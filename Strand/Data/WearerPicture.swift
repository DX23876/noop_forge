import Foundation
import StrandCore
import StrandTraining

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

    /// The photo for the page after a workout: somebody of the wearer's sex who has just done it. Every sport has two scenes, and the
    /// start decides which, so one workout keeps its picture and the next may show another. Without a known sex the people take turns.
    static func after(sport: String, strength: Bool, startTs: Int, person: MedalSeries.Person? = WearerPicture.person()) -> String {
        // A treadmill or an indoor bike has no sunset behind it: the training hall stands for them.
        let indoors = WorkoutCatalog.sport(named: sport)?.environment == .indoor
        let kind: String
        switch strength ? .strength : SessionMeasures.family(sport: sport) {
        case .strength: kind = "strength"
        case .running: kind = indoors ? "hiit" : "run"
        case .walking, .hiking: kind = indoors ? "hiit" : "walk"
        case .cycling: kind = indoors ? "hiit" : "ride"
        case .swimming: kind = "swim"
        case .mobility: kind = "calm"
        case .hiit, .rowing: kind = "hiit"
        default: kind = "sport"
        }
        // By the minute: starts lie on whole seconds of any kind, and imported ones on whole minutes.
        let turn = abs(startTs / 60)
        let who = person ?? ((turn / 2) % 2 == 0 ? .man : .woman)
        return "afterPhoto_\(kind)_\(who == .man ? "m" : "f")\(turn % 2 + 1)"
    }

    /// The photo a session of `family` is asked for with on the Training tab: somebody in the middle of it.
    static func training(_ family: PlannedDay.Family, person: MedalSeries.Person? = WearerPicture.person()) -> String {
        let kind: String
        switch family {
        case .strength: kind = "strength"
        case .running: kind = "run"
        case .walking, .hiking: kind = "walk"
        case .cycling: kind = "ride"
        case .swimming: kind = "swim"
        case .mobility: kind = "calm"
        case .hiit, .rowing: kind = "hiit"
        case .other: kind = "sport"
        }
        return name("trainHero_\(kind)_m", person: person)
    }

    struct Pair: Equatable, Sendable { let man: String, woman: String }

    /// Every picture that exists with both. `Tools/test_wearer_pictures.py` holds this list against both phones' files.
    static let pairs: [Pair] = [
        Pair(man: "afterPhoto_calm_m1", woman: "afterPhoto_calm_f1"),
        Pair(man: "afterPhoto_calm_m2", woman: "afterPhoto_calm_f2"),
        Pair(man: "afterPhoto_hiit_m1", woman: "afterPhoto_hiit_f1"),
        Pair(man: "afterPhoto_hiit_m2", woman: "afterPhoto_hiit_f2"),
        Pair(man: "afterPhoto_ride_m1", woman: "afterPhoto_ride_f1"),
        Pair(man: "afterPhoto_ride_m2", woman: "afterPhoto_ride_f2"),
        Pair(man: "afterPhoto_run_m1", woman: "afterPhoto_run_f1"),
        Pair(man: "afterPhoto_run_m2", woman: "afterPhoto_run_f2"),
        Pair(man: "afterPhoto_sport_m1", woman: "afterPhoto_sport_f1"),
        Pair(man: "afterPhoto_sport_m2", woman: "afterPhoto_sport_f2"),
        Pair(man: "afterPhoto_strength_m1", woman: "afterPhoto_strength_f1"),
        Pair(man: "afterPhoto_strength_m2", woman: "afterPhoto_strength_f2"),
        Pair(man: "afterPhoto_swim_m1", woman: "afterPhoto_swim_f1"),
        Pair(man: "afterPhoto_swim_m2", woman: "afterPhoto_swim_f2"),
        Pair(man: "afterPhoto_walk_m1", woman: "afterPhoto_walk_f1"),
        Pair(man: "afterPhoto_walk_m2", woman: "afterPhoto_walk_f2"),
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
        Pair(man: "trainHero_calm_m", woman: "trainHero_calm_f"),
        Pair(man: "trainHero_hiit_m", woman: "trainHero_hiit_f"),
        Pair(man: "trainHero_ride_m", woman: "trainHero_ride_f"),
        Pair(man: "trainHero_run_m", woman: "trainHero_run_f"),
        Pair(man: "trainHero_sport_m", woman: "trainHero_sport_f"),
        Pair(man: "trainHero_strength_m", woman: "trainHero_strength_f"),
        Pair(man: "trainHero_swim_m", woman: "trainHero_swim_f"),
        Pair(man: "trainHero_walk_m", woman: "trainHero_walk_f"),
        Pair(man: "trainingPlanRun", woman: "trainingPlanRunFemale"),
        Pair(man: "trainingPlanWalk", woman: "trainingPlanWalkFemale"),
    ]
}
