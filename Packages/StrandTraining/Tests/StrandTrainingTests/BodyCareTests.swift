import XCTest
@testable import StrandTraining

/// "Go easy on my knee" (Q73).
final class BodyCareTests: XCTestCase {
    func testMarksEndOnTheirDayAndReplacePerPart() {
        var marks = BodyCare.setting([], .init(part: .knee, until: "2026-12-07"))
        marks = BodyCare.setting(marks, .init(part: .knee, until: nil))
        marks = BodyCare.setting(marks, .init(part: .shoulder, until: "2026-12-01"))
        XCTAssertEqual(marks.count, 2)
        XCTAssertEqual(BodyCare.active(marks, today: "2026-12-01").map(\.part), [.knee, .shoulder])
        XCTAssertEqual(BodyCare.active(marks, today: "2026-12-02").map(\.part), [.knee], "an end day is the last spared")
        XCTAssertEqual(BodyCare.decode(BodyCare.encode(marks)), marks)
        XCTAssertTrue(BodyCare.decode("nonsense").isEmpty)
    }

    func testAPartSparesTheExercisesThatWorkItAndHoldsTheStepPlans() {
        let knee = [BodyCare.Mark(part: .knee, until: nil)]
        XCTAssertTrue(BodyCare.spares(primaryMuscle: "quadriceps", secondary: ["glutes"], active: knee))
        XCTAssertFalse(BodyCare.spares(primaryMuscle: "chest", secondary: ["triceps"], active: knee))
        XCTAssertTrue(BodyCare.holdsSteps(knee))
        XCTAssertFalse(BodyCare.holdsSteps([.init(part: .shoulder, until: nil)]))
    }

    func testTwoPainfulSessionsInTwoWeeksSuggestACheck() {
        XCTAssertTrue(BodyCare.suggestCheck(painfulDays: ["2026-11-20", "2026-12-01"], today: "2026-12-02"))
        XCTAssertFalse(BodyCare.suggestCheck(painfulDays: ["2026-11-10", "2026-12-01"], today: "2026-12-02"))
        XCTAssertFalse(BodyCare.suggestCheck(painfulDays: ["2026-12-01"], today: "2026-12-02"))
    }
}
