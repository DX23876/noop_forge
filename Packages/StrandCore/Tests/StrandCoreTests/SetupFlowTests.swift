import XCTest
import StrandAnalytics
import StrandTraining
@testable import StrandCore

final class SetupFlowTests: XCTestCase {
    func testTheStrapWalksEveryPageOnce() {
        XCTAssertEqual(SetupFlow().pages, [.welcome, .figure, .device, .bluetooth, .scan, .bonded, .profile, .goal, .experience,
                                           .trainingDays, .equipment, .design, .values, .importData, .notifications, .done])
    }

    func testAWatchAndARingSkipTheConnection() {
        let watch = SetupFlow(device: .appleWatch).pages, ring = SetupFlow(device: .oura).pages
        XCTAssertTrue(watch.contains(.watch) && ring.contains(.ring))
        for step in [SetupStep.bluetooth, .scan, .bonded] {
            XCTAssertFalse(watch.contains(step) || ring.contains(step))
        }
    }

    func testWithoutTrainingNobodyIsAskedForDaysOrEquipment() {
        let flow = SetupFlow(trains: false)
        XCTAssertEqual(flow.next(after: .experience, bonded: false), .design)
        XCTAssertEqual(flow.previous(before: .design, bonded: false), .experience)
    }

    func testConnectedIsPassedOverInBothDirectionsWithoutAStrap() {
        let flow = SetupFlow()
        XCTAssertEqual(flow.next(after: .scan, bonded: false), .profile)
        XCTAssertEqual(flow.previous(before: .profile, bonded: false), .scan)
        XCTAssertEqual(flow.next(after: .scan, bonded: true), .bonded)
    }

    func testTheEndsLeadNowhere() {
        XCTAssertNil(SetupFlow().next(after: .done, bonded: true))
        XCTAssertNil(SetupFlow().previous(before: .welcome, bonded: true))
    }

    func testEveryPageOfEveryFlowCanBeResumed() {
        for device in SetupDevice.allCases {
            let flow = SetupFlow(device: device)
            for step in flow.pages { XCTAssertEqual(flow.resume(step.rawValue), step == .bonded ? .scan : step) }
        }
    }

    func testAnOldOrUnknownNameNeverLandsOnAPageNobodyMeant() {
        XCTAssertEqual(SetupFlow().resume("priorities"), .goal)
        XCTAssertEqual(SetupFlow().resume("what"), .values)
        XCTAssertEqual(SetupFlow(host: .mac).resume("what"), .what)
        XCTAssertEqual(SetupFlow().resume("nonsense"), .welcome)
        XCTAssertEqual(SetupFlow().resume("ring"), .welcome, "a page of another device")
        XCTAssertEqual(SetupFlow().resume(nil), .welcome)
    }

    func testSetupAgainAsksNothingAboutTheDevice() {
        XCTAssertEqual(SetupFlow(again: true).pages, [.figure, .profile, .goal, .experience, .trainingDays, .equipment, .design,
                                                      .values, .done])
    }

    func testTheFigureNeverDoesTheSameTwiceInARow() {
        for device in SetupDevice.allCases {
            for trains in [true, false] {
                for again in [true, false] {
                    // It does not stand on the welcome page yet.
                    let pages = SetupFlow(device: device, trains: trains, again: again).pages.filter { $0 != .welcome }
                    let gestures = pages.map(\.gesture)
                    for (one, next) in zip(gestures, gestures.dropFirst()) { XCTAssertNotEqual(one, next) }
                }
            }
        }
    }

    func testTheMacKeepsItsPages() {
        XCTAssertEqual(SetupFlow(host: .mac).pages, [.welcome, .what, .expectations, .bluetooth, .wear, .scan, .bonded, .profile,
                                                     .importData, .notifications, .appearance, .done])
    }

    func testEveryQuestionCanBeSkippedAndTheWholeSetupToo() {
        let flow = SetupFlow()
        for step in flow.pages where step != .welcome && step != .done { XCTAssertTrue(flow.offersSkipAll(step), step.rawValue) }
        XCTAssertFalse(flow.offersSkipAll(.done))
        for step in [SetupStep.goal, .experience, .trainingDays, .equipment, .design, .figure, .profile] {
            XCTAssertEqual(flow.skip(step), .page)
        }
        XCTAssertEqual(flow.skip(.scan), .later)
        XCTAssertTrue(flow.pages.contains(flow.afterConnecting))
    }

    func testProgressRunsFromNoughtToOne() {
        XCTAssertEqual(SetupFlow().progress(.welcome), 0)
        XCTAssertEqual(SetupFlow().progress(.done), 1)
        XCTAssertEqual(SetupFlow(again: true).progress(.figure), 0)
    }
}

final class SetupAnswersTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "SetupAnswersTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    func testAnswersSurviveAndNothingStoredIsEmpty() {
        XCTAssertEqual(SetupAnswers.load(defaults), SetupAnswers())
        var a = SetupAnswers()
        a.device = .oura; a.trains = true; a.experience = .intermediate; a.days = 4; a.place = .home; a.kit = ["band"]
        a.save(defaults)
        XCTAssertEqual(SetupAnswers.load(defaults), a)
        defaults.set("{broken", forKey: SetupAnswers.key)
        XCTAssertEqual(SetupAnswers.load(defaults), SetupAnswers())
    }

    func testThePlaceSaysWhichEquipmentThereIs() {
        var a = SetupAnswers()
        XCTAssertNil(a.equipmentToStore(current: []))
        a.place = .gym
        XCTAssertNil(a.equipmentToStore(current: []), "a gym has everything, which is what nothing chosen already means")
        a.place = .home
        XCTAssertEqual(a.equipmentToStore(current: []), ["bodyweight", "dumbbell"])
        a.kit = ["band", "bench"]
        XCTAssertEqual(a.equipmentToStore(current: []), ["band", "bench", "bodyweight"])
        a.place = .without
        XCTAssertEqual(a.equipmentToStore(current: []), ["bodyweight"])
        XCTAssertEqual(a.place?.intent, .home)
    }

    func testASelectionTheWearerMadeStays() {
        var a = SetupAnswers()
        a.place = .without
        XCTAssertNil(a.equipmentToStore(current: ["barbell"]))
        a.writtenEquipment = ["barbell"]
        XCTAssertEqual(a.equipmentToStore(current: ["barbell"]), ["bodyweight"], "one the setup wrote itself may change")
        a.place = .gym
        a.writtenEquipment = ["bodyweight"]
        XCTAssertEqual(a.equipmentToStore(current: ["bodyweight"]), [])
    }

    func testTheLogAndTheAnswerNeverLowerEachOther() {
        XCTAssertEqual(SetupAnswers.experience(log: nil, said: nil), .beginner)
        XCTAssertEqual(SetupAnswers.experience(log: nil, said: .advanced), .advanced)
        XCTAssertEqual(SetupAnswers.experience(log: .advanced, said: .beginner), .advanced)
        XCTAssertEqual(SetupAnswers.experience(log: .beginner, said: .intermediate), .intermediate)
    }

    func testTheWeeklyGoalFollowsTheFirstPick() {
        var a = SetupAnswers()
        XCTAssertNil(SetupWeeklyGoal.proposal(lead: nil, answers: a))
        XCTAssertNil(SetupWeeklyGoal.proposal(lead: "justMeasure", answers: a))
        XCTAssertNil(SetupWeeklyGoal.proposal(lead: "strength", answers: a), "no days, no number to invent")
        XCTAssertEqual(SetupWeeklyGoal.proposal(lead: "sleep", answers: a), .init(metric: "sleepNights", target: 5))
        XCTAssertEqual(SetupWeeklyGoal.proposal(lead: "weightLoss", answers: a), .init(metric: "stepDays", target: 5))
        a.trains = true; a.days = 3
        XCTAssertEqual(SetupWeeklyGoal.proposal(lead: "strength", answers: a), .init(metric: "workouts", target: 3))
        a.trains = false
        XCTAssertEqual(SetupWeeklyGoal.proposal(lead: "weightLoss", answers: a), .init(metric: "stepDays", target: 5))
    }
}

final class FirstTwoWeeksTests: XCTestCase {
    private let goals: [[String]] = [[], ["sleep"], ["weightLoss", "strength"], ["endurance", "sleep", "weightGain"], ["justMeasure"]]

    func testThereIsAHintForEveryDayAndNoneTwice() {
        for device in [nil] + SetupDevice.allCases.map(Optional.some) {
            for trains in [nil, true, false] {
                for picked in goals {
                    var a = SetupAnswers()
                    a.device = device; a.trains = trains
                    let plan = FirstTwoWeeks.plan(goals: picked, answers: a)
                    XCTAssertGreaterThanOrEqual(plan.count, FirstTwoWeeks.days, "\(picked) \(String(describing: device))")
                    XCTAssertEqual(Set(plan).count, plan.count)
                    XCTAssertEqual(plan.first, "firstDays")
                    XCTAssertTrue(FirstTwoWeeks.leftOut(device).isDisjoint(with: plan))
                    // Nothing is explained before it can be there.
                    XCTAssertGreaterThanOrEqual(plan.firstIndex(of: "coreBattery") ?? 99, Baselines.minNightsSeed)
                    XCTAssertGreaterThanOrEqual(plan.firstIndex(of: "hrvRestingHR") ?? 99, Baselines.minNightsSeed)
                    XCTAssertEqual(plan.firstIndex(of: "trainingLoad"), trains == false ? nil : FirstTwoWeeks.days - 1)
                }
            }
        }
    }

    func testTheGoalComesOnTheSecondDay() {
        XCTAssertEqual(FirstTwoWeeks.plan(goals: ["weightLoss"], answers: SetupAnswers())[1], "logFood")
        XCTAssertEqual(FirstTwoWeeks.plan(goals: ["sleep"], answers: SetupAnswers())[1], "setAlarm")
        XCTAssertEqual(FirstTwoWeeks.plan(goals: ["strength"], answers: SetupAnswers())[1], "logSet")
    }

    func testTheValuesAppearWhenTheirEnginesSaySo() {
        XCTAssertEqual(SetupValue.recovery.appears, .nights(Baselines.minNightsSeed))
        XCTAssertEqual(SetupValue.trainingLoadDays, 14)
    }
}
