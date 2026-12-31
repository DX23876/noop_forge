import StrandCore
import StrandTraining
import XCTest
@testable import NoopCore

/// The person in the pictures is the wearer's, and a profile that does not say keeps the picture as it was.
final class WearerPictureTests: XCTestCase {
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: WearerPicture.saidKey)
        super.tearDown()
    }

    func testThePageAfterAWorkoutShowsTheSportAndTheWearer() {
        func photo(_ sport: String, strength: Bool = false, minute: Int = 0, _ person: MedalSeries.Person?) -> String {
            WearerPicture.after(sport: sport, strength: strength, startTs: minute * 60, person: person)
        }
        XCTAssertEqual(photo("Pull", strength: true, .woman), "afterPhoto_strength_f1")
        XCTAssertEqual(photo("Running", minute: 1, .man), "afterPhoto_run_m2")
        XCTAssertEqual(photo("Hiking", .man), "afterPhoto_walk_m1")
        XCTAssertEqual(photo("Treadmill run", .man), "afterPhoto_hiit_m1", "no sunset behind a treadmill")
        XCTAssertEqual(photo("Yoga", .man), "afterPhoto_calm_m1")
        XCTAssertEqual(Set((0..<4).map { photo("Tennis", minute: $0, nil) }).count, 4)
        let names = Set(WearerPicture.pairs.flatMap { [$0.man, $0.woman] })
        for sport in ["Running", "Walking", "Cycling", "Swimming", "Yoga", "HIIT", "Rowing", "Tennis", "Pull"] {
            for minute in 0..<4 { XCTAssertTrue(names.contains(photo(sport, strength: sport == "Pull", minute: minute, nil)), sport) }
        }
    }

    private func says(_ person: String) { UserDefaults.standard.set(person, forKey: WearerPicture.saidKey) }

    func testTheProfileDecidesAndSilenceKeepsThePicture() {
        XCTAssertEqual(WearerPicture.name("goalPhoto_run", person: .woman), "goalPhoto_run_f")
        XCTAssertEqual(WearerPicture.name("goalPhoto_run", person: .man), "goalPhoto_run")
        XCTAssertEqual(WearerPicture.name("goalPhoto_run", person: nil), "goalPhoto_run")
        // Whichever of the two is asked for, the wearer's comes.
        XCTAssertEqual(WearerPicture.name("trainingPlanRunFemale", person: .man), "trainingPlanRun")
        XCTAssertEqual(WearerPicture.name("goalPhoto_ride", person: .woman), "goalPhoto_ride", "nobody to tell in it")
    }

    func testAndroidSaysNobodyWithAnEmptyWord() {
        says("")
        XCTAssertNil(WearerPicture.person())
        says("f")
        XCTAssertEqual(WearerPicture.person(), .woman)
    }

    func testTrainingPagesFollowTheProfile() {
        let running = StudioGoal.tiles.first { $0.family == .running }!
        let muscle = StudioGoal(kind: .muscle)
        says("m")
        XCTAssertEqual(StudioGoalText.photo(running), "trainingPlanRun")
        XCTAssertEqual(StudioKind.photo(.walking), "trainingPlanWalk")
        XCTAssertEqual(StudioGoalText.photo(muscle), "dietGoal_recomp_m")
        says("f")
        XCTAssertEqual(StudioGoalText.photo(running), "trainingPlanRunFemale")
        XCTAssertEqual(StudioKind.photo(.walking), "trainingPlanWalkFemale")
        XCTAssertEqual(StudioGoalText.photo(muscle), "dietGoal_recomp_f")
    }

    func testEverySportOfAGoalHasItsOwn() {
        says("f")
        let shown = [StudioGoal.Sport.tennis, .climbing, .martialArts, .golf, .hiking, .football].map { StudioGoalText.photo(StudioGoal(kind: .sport, sport: $0)) }
        XCTAssertEqual(shown, ["studioPhoto_racket", "studioPhoto_climbing_f", "studioPhoto_martialarts_f", "studioPhoto_golf", "studioPhoto_hiking", "studioPhoto_sport"])
    }

    func testARaceShowsWhatItIs() {
        says("m")
        XCTAssertEqual(RacePage.photo(StudioGoal(kind: .race, family: .running), trail: false), "studioPhoto_race")
        XCTAssertEqual(RacePage.photo(StudioGoal(kind: .race, family: .running), trail: true), "racePhoto_trail_m")
        XCTAssertEqual(RacePage.photo(StudioGoal(kind: .race, family: .cycling), trail: false), "racePhoto_ride")
        let several = StudioGoal(kind: .race, multisport: StudioMultisport(format: .triOlympic))
        XCTAssertEqual(RacePage.photo(several, trail: false), "studioPhoto_triathlon_m")
    }

    func testALongTermGoalNamesItsArea() {
        says("f")
        XCTAssertEqual(GoalPhoto.name(for: GoalCatalogArea.endurance), "goalPhoto_run_f")
        XCTAssertEqual(GoalPhoto.name(for: GoalCatalogArea.sleep), "goalPhoto_sleep")
    }
}
