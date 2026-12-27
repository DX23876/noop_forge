import XCTest
@testable import NoopCore

final class CoreTodayStartTests: XCTestCase {
    private var defaults: UserDefaults!
    override func setUp() { let name = "today-start-\(UUID().uuidString)"; defaults = UserDefaults(suiteName: name)!; defaults.removePersistentDomain(forName: name) }

    private let first = ["measure:hrv", "measure:rhr", "measure:steps", "measure:resp_rate", "measure:stress", "measure:weight"]
    /// What the app placed until 2026-12, still stored on installs from before.
    private let earlier = ["measure:hrv", "measure:rhr", "measure:steps", "measure:sleep_total_min", "measure:stress", "measure:weight"]

    func testANewSetupIsLaidOutAndAnArrangedOneIsLeftAlone() {
        XCTAssertEqual(TodayStart.tiles(picked: [.strength], layout: nil, defaults: defaults)?.prefix(3), [.momentum, .trainingLoad, .lastWorkout])
        XCTAssertNotNil(TodayStart.tiles(picked: [.sleep], layout: first, defaults: defaults), "the set the app placed by itself")
        XCTAssertNotNil(TodayStart.tiles(picked: [.sleep], layout: earlier, defaults: defaults), "the set it placed before")
        XCTAssertNotNil(TodayStart.tiles(picked: [.sleep], layout: first + ["cycle"], defaults: defaults), "the app adds the cycle card too")
        XCTAssertNil(TodayStart.tiles(picked: [.sleep], layout: Array(first.reversed()), defaults: defaults), "moved by hand")
        XCTAssertNil(TodayStart.tiles(picked: [.sleep], layout: ["measure:hrv#"] + first.dropFirst(), defaults: defaults), "resized by hand")
        XCTAssertNil(TodayStart.tiles(picked: [.sleep], layout: [], defaults: defaults), "cleared by hand")
    }

    func testSetupMayChangeItsOwnLayoutAgain() throws {
        let laid = try XCTUnwrap(TodayStart.tiles(picked: [.endurance], dropped: [.momentum], layout: nil, defaults: defaults))
        XCTAssertFalse(laid.contains(.momentum))
        let layout = laid.map { TodayStart.token($0) }
        XCTAssertNotNil(TodayStart.tiles(picked: [.weightGain], layout: layout, defaults: defaults))
        XCTAssertNil(TodayStart.tiles(picked: [.weightGain], layout: layout, defaults: defaults), "by now something else was laid")
        XCTAssertNil(TodayStart.tiles(picked: [.sleep], dropped: Set(OnboardingTile.allCases), layout: nil, defaults: defaults), "an empty page is never laid")
    }

    func testEveryGoalOrdersToday() {
        for p in OnboardingPackage.allCases {
            let t = OnboardingPackage.tiles(for: [p])
            XCTAssertEqual(t.first, .momentum); XCTAssertGreaterThanOrEqual(t.count, 5); XCTAssertEqual(Set(t).count, t.count)
            XCTAssertTrue(t.allSatisfy { $0.widgetKind != "measure" || $0.measureSource != nil }, p.rawValue)
        }
        XCTAssertEqual(OnboardingPackage.tiles(for: [.weightGain]).prefix(3), [.momentum, .weight, .nutrition])
        XCTAssertEqual(StudioBuilderState.goals(from: [.weightGain]).goals.map(\.kind), [.muscle])
    }

    func testTheOperation() throws {
        let saved = [OnboardingPriorities.key, TodayStart.key].map { ($0, UserDefaults.standard.object(forKey: $0)) }
        defer { saved.forEach { UserDefaults.standard.set($0.1, forKey: $0.0) } }
        let new = CoreOnboarding.today(picked: ["weightGain"], dropped: ["momentum"], layout: nil)
        XCTAssertTrue(new.arrange); XCTAssertEqual(new.tiles.first?.key, "weight"); XCTAssertEqual(OnboardingPriorities.load(), [.weightGain])
        let own = CoreOnboarding.today(picked: ["sleep"], dropped: [], layout: ["energy"])
        XCTAssertFalse(own.arrange); XCTAssertTrue(own.tiles.isEmpty)
        let laid = UserDefaults.standard.string(forKey: TodayStart.key), picks = OnboardingPriorities.load()
        let shown = CoreOnboarding.today(picked: ["strength"], dropped: [], layout: nil, save: false)
        XCTAssertTrue(shown.arrange); XCTAssertEqual(shown.tiles.map(\.id), OnboardingPackage.tiles(for: [.strength]).map(\.rawValue))
        XCTAssertEqual(UserDefaults.standard.string(forKey: TodayStart.key), laid, "a look writes nothing"); XCTAssertEqual(OnboardingPriorities.load(), picks)
    }
}
