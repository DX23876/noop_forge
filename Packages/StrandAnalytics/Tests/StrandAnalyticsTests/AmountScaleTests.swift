import XCTest
@testable import StrandAnalytics

final class AmountScaleTests: XCTestCase {
    private let start = "2026-06-01"
    private func day(_ n: Int) -> String { WeeklyDigestEngine.addDays(start, n) }

    /// Weeks of cardio minutes, each spread over days 0, 2 and 4 of its week.
    private func cardio(_ weeks: [Int]) -> [String: LoadScaleDay] {
        var out: [String: LoadScaleDay] = [:]
        for (w, total) in weeks.enumerated() where total > 0 {
            for (i, d) in [0, 2, 4].enumerated() {
                out[day(w * 7 + d)] = LoadScaleDay(amount: i == 0 ? total - 2 * (total / 3) : total / 3)
            }
        }
        return out
    }

    private func word(_ days: [String: LoadScaleDay], _ n: Int, lane: TrainingLaneKind = .cardio,
                      unmeasured: Set<String> = [], pause: Set<String> = [], age: Int? = 40) -> LoadAmountWord? {
        AmountScale.reading(lane: lane, days: days, unmeasured: unmeasured, firstDay: start, reportedPause: pause,
                          age: age, through: day(n))?.word
    }

    func testCardioEdges() {
        for (minutes, expected): (Int, LoadAmountWord) in [(149, .tooLittle), (150, .good), (300, .good), (301, .aLot)] {
            XCTAssertEqual(word([day(30): LoadScaleDay(amount: minutes)], 30), expected, "\(minutes)")
        }
    }

    func testStrengthNeedsTwoDaysAndMoreThanSixtySetsForALot() {
        func sets(_ s: [Int]) -> [String: LoadScaleDay] {
            Dictionary(uniqueKeysWithValues: s.enumerated().map { (day(30 - $0.offset), LoadScaleDay(amount: $0.element, isStrengthDay: true)) })
        }
        XCTAssertEqual(word(sets([80]), 30, lane: .strength), .tooLittle)
        XCTAssertEqual(word(sets([30, 30]), 30, lane: .strength), .good)
        XCTAssertEqual(word(sets([31, 30]), 30, lane: .strength), .aLot)
        // Imported sessions without sets count as days and never as a lot.
        XCTAssertEqual(word(sets([0, 0, 0]), 30, lane: .strength), .good)
        XCTAssertFalse(AmountScale.isStrengthDay(sets: 3, minutesWithoutSets: 0))
        XCTAssertTrue(AmountScale.isStrengthDay(sets: 4, minutesWithoutSets: 0))
        XCTAssertTrue(AmountScale.isStrengthDay(sets: 0, minutesWithoutSets: 10))
    }

    func testLittleIsTooLittleHoweverNormalItIs() {
        let days = cardio(Array(repeating: 40, count: 12))
        for n in 7..<84 { XCTAssertEqual(word(days, n), .tooLittle, "day \(n)") }
    }

    func testTheFourPeopleOverFourWeeks() {
        // Eight ordinary weeks, then: ordinary, nothing, double, ordinary. Read on each week's last day.
        func weeks(_ m: Int) -> [LoadAmountWord?] {
            let d = cardio(Array(repeating: m, count: 9) + [0, 2 * m, m])
            return [8, 9, 10, 11].map { word(d, $0 * 7 + 6) }
        }
        XCTAssertEqual(weeks(40), [.tooLittle, .tooLittle, .tooLittle, .tooLittle])
        XCTAssertEqual(weeks(180), [.good, .easyWeek, .aLot, .good])
        XCTAssertEqual(weeks(450), [.aLot, .easyWeek, .aLot, .aLot])
        // Nobody who comes back after the empty week is told off on the first day.
        let d = cardio(Array(repeating: 180, count: 9) + [0, 360, 180])
        XCTAssertEqual(word(d, 70), .easyWeek)
    }

    func testAnUnreportedHolidayTurnsAndTheFirstWeekBackDoesNot() {
        let d = cardio(Array(repeating: 180, count: 9) + [0, 0, 0, 60, 60])
        XCTAssertEqual(word(d, 9 * 7 + 6), .easyWeek)
        XCTAssertEqual(word(d, 10 * 7 + 6), .tooLittle)
        XCTAssertEqual(word(d, 12 * 7), .easyWeek, "the first day back")
        XCTAssertEqual(word(d, 12 * 7 + 6), .easyWeek)
        XCTAssertEqual(word(d, 13 * 7), .tooLittle)
        let long = cardio(Array(repeating: 180, count: 9) + [0, 0, 0, 0, 0, 60])
        XCTAssertEqual(word(long, 14 * 7), .tooLittle, "more than four weeks away")
    }

    func testAReportedPauseRatesNothing() {
        XCTAssertEqual(word([:], 30, pause: [day(30)]), .resting)
    }

    func testTheFirstWeekIsCountedAndNotJudged() {
        XCTAssertEqual(word([day(0): LoadScaleDay(amount: 20)], 6), .soFar)
        XCTAssertEqual(word([day(0): LoadScaleDay(amount: 20)], 7), .tooLittle)
        XCTAssertEqual(word([day(0): LoadScaleDay(amount: 150)], 0), .good)
    }

    func testMissingDaysAreNotZeroMinutes() {
        let gone: Set<String> = [day(30), day(29), day(28)]
        XCTAssertEqual(word([day(27): LoadScaleDay(amount: 60)], 30, unmeasured: gone), .notMeasured)
        XCTAssertEqual(word([day(27): LoadScaleDay(amount: 60)], 30, unmeasured: [day(30), day(29)]), .tooLittle)
        XCTAssertEqual(word([day(27): LoadScaleDay(amount: 160)], 30, unmeasured: gone), .good)
    }

    func testUnderEighteenIsNotRatedAndFromSixtyFiveTheEasyWeekIsRarer() {
        XCTAssertNil(word([:], 30, age: 17))
        var d = cardio([180, 180, 180, 180, 0, 180, 180, 180, 180, 0])
        XCTAssertEqual(word(d, 9 * 7 + 6, age: 40), .easyWeek)
        XCTAssertEqual(word(d, 9 * 7 + 6, age: 65), .tooLittle)
        d = cardio(Array(repeating: 180, count: 9) + [0])
        XCTAssertEqual(word(d, 9 * 7 + 6, age: 65), .easyWeek)
    }

    func testAnOwnGoalRaisesTheMarkAndNeverLowersIt() {
        XCTAssertEqual(AmountScale.target(lane: .cardio, goal: 250, ownGoal: 60), LoadMark(kind: .goal, value: 250))
        XCTAssertEqual(AmountScale.target(lane: .cardio, goal: nil, ownGoal: 60), LoadMark(kind: .good, value: 150))
        XCTAssertEqual(AmountScale.target(lane: .cardio, goal: 250, ownGoal: 400), LoadMark(kind: .ownGoal, value: 400))
        let low = AmountScale.reading(lane: .cardio, days: [day(30): LoadScaleDay(amount: 60)], firstDay: start, through: day(30))!
        let target = AmountScale.target(lane: .cardio, goal: 250, ownGoal: 60)
        XCTAssertEqual(low.word, .tooLittle)
        XCTAssertEqual(AmountScale.mark(for: low, target: target, step: LoadStep(value: 90), ownGoal: 60), LoadMark(kind: .step, value: 60))
        XCTAssertEqual(AmountScale.mark(for: low, target: target, step: LoadStep(value: 90), ownGoal: nil), LoadMark(kind: .step, value: 90))
        let good = AmountScale.reading(lane: .cardio, days: [day(30): LoadScaleDay(amount: 180)], firstDay: start, through: day(30))!
        XCTAssertEqual(AmountScale.mark(for: good, target: target, step: nil, ownGoal: 60), target)
    }

    func testTheStepRisesAfterTwoWeeksAndShrinksAfterThreeMissed() {
        XCTAssertEqual(LoadStep.value(from: 40, lane: .cardio, mark: 150), 70)
        XCTAssertEqual(LoadStep.value(from: 140, lane: .cardio, mark: 150), 150)
        XCTAssertEqual(LoadStep.value(from: 0, lane: .strength, mark: 2), 1)
        var s = LoadStep(value: 70)
        s = s.after(week: 80, lane: .cardio, mark: 150)
        XCTAssertEqual(s.value, 70)
        s = s.after(week: 75, lane: .cardio, mark: 150)
        XCTAssertEqual(s, LoadStep(value: 100))
        for _ in 0..<2 { s = s.after(week: 20, lane: .cardio, mark: 150); XCTAssertEqual(s.value, 100) }
        XCTAssertEqual(s.after(week: 20, lane: .cardio, mark: 150), LoadStep(value: 50))
        // A missed week between two reached ones starts the count again.
        XCTAssertEqual(LoadStep(value: 70, reached: 1).after(week: 10, lane: .cardio, mark: 150), LoadStep(value: 70, missed: 1))
    }
}
