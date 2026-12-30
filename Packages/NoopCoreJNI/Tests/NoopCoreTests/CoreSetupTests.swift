import Foundation
import StrandCore
import WhoopStore
import XCTest
@testable import NoopCore

/// The setup's operations for Android: the walk, the words, the answers with the stores they reach, and the end.
@MainActor
final class CoreSetupTests: XCTestCase {
    private var kept: [String: Any?] = [:]
    private let keys = [SetupAnswers.key, OnboardingPriorities.key]

    override func setUp() async throws {
        for key in keys {
            kept[key] = UserDefaults.standard.object(forKey: key)
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    override func tearDown() async throws {
        for key in keys { UserDefaults.standard.set(kept[key] ?? nil, forKey: key) }
    }

    private func ask(_ op: String, _ args: [String: Any] = [:], store: WhoopStore? = nil) async throws -> [String: Any] {
        let open: WhoopStore
        if let store { open = store } else { open = try await WhoopStore.inMemory() }
        let answer = await CoreSetup.handle(op, args, store: open)
        let text = try XCTUnwrap(answer)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func testTheWalkIsTheCoresOwn() async throws {
        let flow = try await ask("onboarding.flow", ["device": "strap", "resume": "priorities"])
        let pages = try XCTUnwrap(flow["pages"] as? [[String: Any]])
        XCTAssertEqual(pages.compactMap { $0["id"] as? String }, SetupFlow().pages.map(\.rawValue))
        XCTAssertEqual(flow["resume"] as? String, "goal")
        XCTAssertEqual(flow["later"] as? String, "profile")
        XCTAssertEqual(pages.first { $0["id"] as? String == "bluetooth" }?["skip"] as? String, "later")
    }

    func testWhoDoesNotTrainWalksPastDaysAndEquipment() async throws {
        _ = try await ask("onboarding.answers", ["set": ["experience": "none"]])
        let flow = try await ask("onboarding.flow", ["device": "strap"])
        let ids = (flow["pages"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
        XCTAssertFalse(ids.contains("trainingDays") || ids.contains("equipment"))
        XCTAssertTrue(ids.contains("experience"))
    }

    func testEveryAnswerReachesItsStore() async throws {
        _ = try await ask("onboarding.answers", ["set": ["picked": ["sleep", "strength"]]])
        _ = try await ask("onboarding.answers", ["set": ["experience": "intermediate"]])
        _ = try await ask("onboarding.answers", ["set": ["days": 3]])
        XCTAssertEqual(OnboardingPriorities.load().map(\.rawValue), ["sleep", "strength"])
        let answers = SetupAnswers.load()
        XCTAssertEqual(answers.trains, true)
        XCTAssertEqual(answers.experience, .intermediate)
        XCTAssertEqual(answers.days, 3)
        let read = try await ask("onboarding.answers")
        XCTAssertEqual(read["picked"] as? [String], ["sleep", "strength"])
    }

    func testAnOwnEquipmentSelectionStays() async throws {
        let empty = try await ask("onboarding.answers", ["set": ["place": "home"], "equipment": [String]()])
        XCTAssertEqual(empty["equipment"] as? [String], ["bodyweight", "dumbbell"])
        XCTAssertEqual(empty["homeItems"] as? [String], ["dumbbell"])
        // What the setup wrote itself may change with the next tap.
        let more = try await ask("onboarding.answers", ["set": ["kit": ["dumbbell", "bench"]], "equipment": ["bodyweight", "dumbbell"]])
        XCTAssertEqual(more["equipment"] as? [String], ["bench", "bodyweight", "dumbbell"])
        let own = try await ask("onboarding.answers", ["set": ["place": "without"], "equipment": ["cable"]])
        XCTAssertNil(own["equipment"] as? [String])
    }

    func testTheEndOffersAGoalOnlyWhileThereIsNone() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await ask("onboarding.answers", ["set": ["picked": ["strength"], "experience": "beginner", "days": 3]], store: store)
        let first = try await ask("onboarding.end", ["device": "strap", "bonded": true], store: store)
        let goal = try XCTUnwrap(first["goal"] as? [String: Any])
        XCTAssertEqual(goal["metric"] as? String, "workouts")
        XCTAssertEqual(goal["target"] as? Int, 3)
        let added = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3, threshold: nil)
        XCTAssertTrue(added.ok)
        let second = try await ask("onboarding.end", ["device": "strap", "bonded": true], store: store)
        XCTAssertNil((second["goal"] as? [String: Any])?["text"] as? String)
    }

    func testTheNextStepIsTheStrapWhileNoneIsConnected() async throws {
        let without = try await ask("onboarding.end", ["device": "strap", "bonded": false])
        let with = try await ask("onboarding.end", ["device": "strap", "bonded": true])
        let watch = try await ask("onboarding.end", ["device": "appleWatch", "bonded": false])
        XCTAssertNotEqual(without["title"] as? String, with["title"] as? String)
        XCTAssertEqual(watch["title"] as? String, with["title"] as? String)
    }

    func testThePeopleOnThePicturesFollowTheProfile() {
        let woman = CoreSetup.words(["sex": "female"]), man = CoreSetup.words(["sex": "male"])
        XCTAssertTrue(woman.experience.allSatisfy { $0.photo?.hasSuffix("_f") == true })
        XCTAssertTrue(man.experience.allSatisfy { $0.photo?.hasSuffix("_m") == true })
        XCTAssertEqual(woman.leadGoals.count, 4)
        XCTAssertTrue(woman.leadGoals.allSatisfy { $0.photo != nil })
        XCTAssertEqual(woman.leadGoals.count + woman.otherGoals.count, OnboardingPackage.allCases.count)
        XCTAssertFalse(woman.values.contains { $0.tells.isEmpty || $0.appears.isEmpty })
    }

    func testTheStudiosShortWayStartsFromTheAnswers() {
        var said = SetupAnswers()
        said.days = 6
        said.place = .home
        var quick = StudioBuilderState(quick: true)
        quick.open(experience: .beginner, motivationTags: [], today: "2026-12-30", said: said)
        XCTAssertEqual(quick.quickPlace, .home)
        XCTAssertEqual(quick.quickDays, StudioBuilderState.quickDayOptions.last)
        var untouched = StudioBuilderState(quick: true)
        let before = (untouched.quickDays, untouched.quickPlace)
        untouched.open(experience: .beginner, motivationTags: [], today: "2026-12-30")
        XCTAssertEqual(untouched.quickDays, before.0)
        XCTAssertEqual(untouched.quickPlace, before.1)
    }
}
