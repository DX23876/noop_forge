import XCTest
import StrandAnalytics
import StrandTraining
@testable import NoopCore

/// `fitness.whatWorks` carries one row per pair, in the pair order, with the shared words.
final class CoreWhatWorksTests: XCTestCase {
    func testRowsFollowThePairsWithTheSharedWords() throws {
        let findings = WhatWorksFeed.findings(days: [], journal: [], lifts: [], today: "2026-12-01")
        let wire = CoreFitness.whatWorksWire(findings)
        XCTAssertEqual(wire.rows.map(\.id), WhatWorksFeed.PairId.allCases.map(\.rawValue))   // all still counting: PairId order
        XCTAssertTrue(wire.rows.allSatisfy { $0.stage == "notEnough" })
        XCTAssertEqual(wire.rows[0].factor, "Alcohol the evening before")
        XCTAssertEqual(wire.rows[0].detail, "Counted so far: 0 with, 0 without. Each side needs at least 8.")
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(wire), encoding: .utf8))
        XCTAssertTrue(json.contains("\"stageText\":\"Too early\""))
    }
}

/// The block report's strength half reads the same words on both platforms.
final class CoreBlockStrengthTests: XCTestCase {
    func testAnEmptyLogSaysUnclearAndAsksToMeasure() {
        let empty = ResolvedStrengthHistory(sessions: [], workouts: [], templates: [:], historyAvailableFrom: nil)
        let r = BlockStrengthText.readout(history: empty, from: "2026-10-05", to: "2026-11-29", done: 20, planned: 24,
                                          proteinPerKg: 1.6)
        XCTAssertEqual(r.direction, "unclear")
        XCTAssertEqual(r.headline, "Unclear: too few sessions with weight and repetitions")
        XCTAssertTrue(r.suggestion.hasPrefix("Next block: log weight"))
        // The figure follows the device's number format (1.6 or 1,6).
        XCTAssertTrue(r.protein?.contains(" g per kg") == true, r.protein ?? "nil")
        XCTAssertTrue(r.protein?.contains("1.6") == true || r.protein?.contains("1,6") == true, r.protein ?? "nil")
    }
}

/// The plan's goal and if-then plan read the same on both platforms.
final class CorePlanIntentTests: XCTestCase {
    func testTheChoicesAndTheSentences() {
        let c = CorePlans.intentChoices()
        XCTAssertEqual(c.goals.first, ["stronger", "Get stronger", "strength"])
        XCTAssertEqual(c.cues.count, 5)
        let i = PlanIntent(goal: .stronger, dueDay: "2027-03-01", important: true, cue: .afterWork, place: .home)
        XCTAssertEqual(PlanIntentText.ifThen(i), "After work, I train at home.")
        XCTAssertTrue(PlanIntentText.goalLine(i).hasPrefix("Get stronger, by "))
        XCTAssertTrue(PlanIntentText.goalLine(i).hasSuffix(", important to you"))
        XCTAssertEqual(PlanIntentText.goalLine(PlanIntent(goal: .healthy)), "Stay fit and healthy, long-term")
    }
}

/// Last week's two sentences read the same on both platforms.
final class CoreWeekReviewTests: XCTestCase {
    func testTheSentences() {
        let r = WeekReview.make(done: 1, planned: 3, intent: PlanIntent(goal: .stronger, dueDay: "2026-12-29", important: true),
                                today: "2026-12-01")
        XCTAssertEqual(WeekReviewText.lines(r), ["Last week: 1 of 3 done.",
            "Weeks left until your date: 4. It matters to you, so fit the plan to the days you really have."])
        XCTAssertEqual(WeekReviewText.lastWeek(today: "2026-12-03").from, "2026-11-23")
        XCTAssertEqual(WeekReviewText.lastWeek(today: "2026-12-03").to, "2026-11-29")
    }
}

/// The goal ladder's next rung (Q46).
final class CoreGoalLadderTests: XCTestCase {
    func testRaceDistancesThenTenPercent() {
        XCTAssertEqual(LongTermFormat.nextRung(.longestDistance, 5), 10)
        XCTAssertEqual(LongTermFormat.nextRung(.longestDistance, 10), 21.1)
        XCTAssertEqual(LongTermFormat.nextRung(.longestDistance, 42.2), 42.2 * 1.1, accuracy: 0.001)
        XCTAssertEqual(LongTermFormat.nextRung(.distanceTotal, 500), 550, accuracy: 0.001)
    }
}
