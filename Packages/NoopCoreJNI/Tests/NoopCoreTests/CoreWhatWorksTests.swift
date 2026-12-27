import XCTest
import StrandAnalytics
import StrandCore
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

/// The journal's card says a sentence several behaviours share once, with all their names.
final class CoreJournalWhatWorksCardTests: XCTestCase {
    private func line(_ id: String, _ verdict: JournalWhatWorks.Verdict, note: String? = nil) -> JournalWhatWorksText.Line {
        .init(id: id, name: id.capitalized, verdict: verdict.rawValue, text: verdict.rawValue, note: note)
    }

    func testBehavioursWithoutADifferenceShareOneEntry() {
        let card = JournalWhatWorksText.card([line("alcohol", .clear, note: "days"), line("caffeine", .noDifference, note: "30 days"),
                                              line("reading", .noDifference, note: "12 days"), line("travel", .tooFew),
                                              line("sauna", .noDifference), line("magnesium", .unchanged, note: "same"),
                                              line("vitamin", .unchanged, note: "same")])
        XCTAssertEqual(card.map(\.name), ["Alcohol", "Caffeine, Reading, Sauna", "Travel", "Magnesium, Vitamin"])
        XCTAssertEqual(card.map(\.note), ["days", nil, nil, "same"], "days that differ per behaviour are not shown for all")
        XCTAssertEqual(Set(card.map(\.id)).count, card.count)
    }

    func testOneBehaviourKeepsItsDays() {
        let one = [line("caffeine", .noDifference, note: "30 days")]
        XCTAssertEqual(JournalWhatWorksText.card(one), one)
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

/// Strength goals (Q26): one template per main lift, read as a target value, held back by the safety layer.
final class CoreLiftGoalTests: XCTestCase {
    func testLiftTemplatesReadTheirLiftAndRespectSafety() {
        XCTAssertEqual(GoalTemplateID.liftSquat.metric, .liftSquat)
        XCTAssertEqual(LongTermMetric.liftSquat.liftExerciseId, "back-squat")
        XCTAssertEqual(LongTermMetric.liftBench.baseShape, .target)
        XCTAssertEqual(GoalTemplateID.liftDeadlift.kind, .strength)
        XCTAssertEqual(LongTermGoalReader.levelRule(.liftPress).resolution, 2.5)
        XCTAssertTrue(GoalCatalog.noMaxStrength(safetyJSON: nil, age: 16))
        XCTAssertFalse(GoalCatalog.noMaxStrength(safetyJSON: nil, age: 30))
        let held = GoalCatalog.availability(.liftRow, inputs: PeriodGoalInputs(), series: [.liftRow: []],
                                            hasWeight: true, noMaxStrength: true)
        XCTAssertNotEqual(held, .available)
        XCTAssertTrue(["102.5 kg", "102,5 kg"].contains(LongTermFormat.value(102.5, .liftSquat)))
    }
}

/// Mass goals follow the wearer's units (never kilograms alone): lifts the training unit, body weight the body unit.
final class CoreGoalUnitTests: XCTestCase {
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: TrainingPreferences.weightUnitKey)
        UserDefaults.standard.removeObject(forKey: UnitPrefs.systemKey)
        super.tearDown()
    }

    func testLiftsAndBodyWeightFollowTheirUnits() {
        UserDefaults.standard.set("pounds", forKey: TrainingPreferences.weightUnitKey)
        XCTAssertTrue(LongTermFormat.pounds(.liftSquat))
        XCTAssertEqual(LongTermFormat.value(100 * LongTermFormat.poundKg * 2.25, .liftSquat), "225 lb")
        XCTAssertEqual(LongTermFormat.massStep(.liftBench)!, 5 * LongTermFormat.poundKg, accuracy: 1e-9)
        XCTAssertFalse(LongTermFormat.pounds(.weight))
        UserDefaults.standard.set("imperial", forKey: UnitPrefs.systemKey)
        XCTAssertTrue(LongTermFormat.pounds(.weight))
        XCTAssertEqual(LongTermFormat.massStep(.weight)!, LongTermFormat.poundKg, accuracy: 1e-9)
    }
}

/// "What Forge learned": one day is one day, and an amount of one is said without its number in English.
final class CoreLearnedWordsTests: XCTestCase {
    func testOneDayIsNotOneDays() {
        XCTAssertEqual(ForgeUnlocksText.missing(.init(id: "a", capability: .whatWorks, subject: "a", need: .daysWith, count: 1), name: "Sauna"),
                       "What works for Sauna: needs one more day with it.")
        XCTAssertEqual(ForgeUnlocksText.missing(.init(id: "a", capability: .whatWorks, subject: "a", need: .daysWithout, count: 5), name: "Sauna"),
                       "What works for Sauna: needs 5 more days without it.")
        XCTAssertEqual(JournalWhatWorksText.needs(1, side: "without"), "Needs one more day without it.")
        XCTAssertEqual(JournalWhatWorksText.needs(2, side: "with"), "Needs 2 more days with it.")
    }

    func testManyWaitingEntriesAreOneLine() {
        XCTAssertGreaterThan(ForgeUnlocksText.foldsFrom, 1, "the line's words are for more than one")
        XCTAssertEqual(ForgeUnlocksText.waiting(20), "20 things in your journal need more days before Forge can say what works.")
    }
}
