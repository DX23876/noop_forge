import XCTest
@testable import StrandAnalytics

final class LoadStrainTests: XCTestCase {
    private let start = "2026-01-05"
    private func day(_ n: Int) -> String { WeeklyDigestEngine.addDays(start, n) }

    /// Weekly loads on days 0, 2 and 4.
    private func load(_ weeks: [Double]) -> [String: Double] {
        var out: [String: Double] = [:]
        for (w, total) in weeks.enumerated() where total > 0 { for d in [0, 2, 4] { out[day(w * 7 + d)] = total / 3 } }
        return out
    }
    /// One session a week, on day 2.
    private func marks(_ weeks: [Double]) -> [PerformanceMark] {
        weeks.enumerated().map { PerformanceMark(day: day($0.offset * 7 + 2), value: $0.element) }
    }
    private func lane(_ weeks: [Double], performance: PerformanceLevel = .unknown, enough: Bool = true) -> StrainLane {
        StrainLane(load: load(weeks), firstDay: start, isEnough: { _ in enough }, performance: performance)
    }
    private func read(_ weeks: [Double], perf: [Double]? = nil, nights: RecoveryState = .holding, feeling: WeekFeeling? = nil,
                      deficit: Bool = false, unwell: Bool = false, enough: Bool = true, at n: Int? = nil) -> StrainReading {
        let d = day(n ?? (weeks.count * 7 - 1))
        let p = perf.map { PerformanceLevel.strength([marks($0), marks($0)], through: d) } ?? .unknown
        return LoadStrain.read(strength: lane(weeks, performance: p, enough: enough), cardio: lane([]), nights: nights,
                               feeling: feeling, inDeficit: deficit, unwell: unwell, through: d)
    }
    private func flat(_ n: Int, _ v: Double) -> [Double] { Array(repeating: v, count: n) }

    func testAnAmountAloneNeverHoldsAnybodyBack() {
        for factor in [1.5, 2, 3, 6] {
            for weeks in 1...10 {
                let r = read(flat(8, 100) + flat(weeks, 100 * factor))
                XCTAssertLessThanOrEqual(r.stage, 1, "\(factor) for \(weeks)")
            }
        }
    }

    func testDoublingIsABigStepAndThenTheNewUsual() {
        XCTAssertEqual(read(flat(9, 100)).message, .none)
        XCTAssertEqual(read(flat(8, 100) + [200]).message, .bigStep)
        XCTAssertEqual(read(flat(8, 100) + flat(3, 200)).message, .bigStep, "still measured against the usual before it")
        XCTAssertEqual(read(flat(8, 100) + flat(6, 200)).message, .none)
        XCTAssertEqual(read(flat(8, 100) + [200, 100]).message, .none)
    }

    /// The empty morning after a hard week says what the evening before said.
    func testAMorningWithoutTrainingYetKeepsTheHardPhase() {
        // Sunday evening is day 62; on the empty Monday the heavy Monday a week ago would drop out.
        var load = load(flat(8, 150))
        load[day(56)] = 150; load[day(58)] = 50; load[day(60)] = 50
        func message(through d: String, readThrough: String?) -> StrainReading.Message {
            let lane = StrainLane(load: load, firstDay: start, isEnough: { _ in true }, performance: .unknown, readThrough: readThrough)
            return LoadStrain.read(strength: lane, cardio: self.lane([]), nights: .strained, feeling: .wornOut, through: d).message
        }
        XCTAssertEqual(message(through: day(62), readThrough: nil), .littleRecovery)
        XCTAssertNotEqual(message(through: day(63), readThrough: nil), .littleRecovery, "what went wrong")
        XCTAssertEqual(message(through: day(63), readThrough: day(62)), .littleRecovery)
    }

    func testGoingBackToWhatWasCarriedBeforeIsNoStep() {
        XCTAssertEqual(read(flat(8, 200) + [100, 60, 200]).message, .none, "two light weeks")
        XCTAssertEqual(read(flat(8, 200) + [0, 0, 0, 200]).message, .none, "three weeks off")
        XCTAssertEqual(read(flat(8, 200) + flat(4, 60) + [200]).message, .bigStep, "after a month it is a step again")
        XCTAssertEqual(read(flat(8, 200) + [100, 60, 320]).message, .bigStep, "more than ever before stays one")
        XCTAssertEqual(read(flat(8, 100) + [200, 100, 100, 200]).message, .bigStep, "one high week is not yet a habit")
    }

    func testABigStepNeedsAGoodAmountAndAMonthOfHistory() {
        XCTAssertEqual(read(flat(8, 100) + [200], enough: false).message, .none)
        XCTAssertEqual(read(flat(3, 100) + [200]).message, .none)
    }

    func testPerformanceDownInAHardPhase() {
        let weeks = flat(8, 100) + flat(3, 200)
        let perf = flat(8, 100) + [92, 92, 92]
        // The second low session of three decides, so it is said before the third week is over.
        XCTAssertEqual(read(weeks, perf: perf, at: 10 * 7).message, .tooMuchNow)
        XCTAssertEqual(read(weeks, perf: perf).message, .tooMuchNow)
        XCTAssertEqual(read(weeks, perf: flat(8, 100) + [96, 97, 96]).message, .bigStep, "ordinary scatter")
    }

    func testStillTrainingHardThreeWeeksLaterSaysSoMoreClearly() {
        XCTAssertEqual(read(flat(8, 100) + flat(5, 200), perf: flat(8, 100) + flat(5, 92)).message, .tooMuchStill)
    }

    func testPoorNightsOrFeelingAloneNeverRaiseAnything() {
        let hard = flat(8, 100) + [200]
        XCTAssertEqual(read(hard, nights: .strained).message, .watch)
        XCTAssertEqual(read(hard, feeling: .wornOut).message, .watch)
        XCTAssertEqual(read(hard, nights: .strained, feeling: .wornOut).message, .littleRecovery)
        XCTAssertEqual(read(flat(9, 100), nights: .strained, feeling: .wornOut).message, .none, "no hard phase, no fall")
        XCTAssertEqual(read(hard, nights: .unknown, feeling: .normal).message, .bigStep, "missing nights are not poor ones")
    }

    func testAFallWithoutAHardPhaseDoesNotBlameTheTraining() {
        let perf = flat(8, 100) + flat(3, 92)
        XCTAssertEqual(read(flat(11, 100), perf: perf).message, .watch)
        XCTAssertEqual(read(flat(11, 100), perf: perf, nights: .strained).message, .notAtBest)
    }

    func testNotComingBackStaysWhenTheAmountIsDown() {
        // Two hard weeks, then half of what was usual, performance still down.
        let weeks = flat(8, 100) + [200, 200] + flat(4, 50)
        let r = read(weeks, perf: flat(8, 100) + flat(6, 90))
        XCTAssertEqual(r.message, .notComingBack)
        XCTAssertFalse(r.suggestDoctor)
        XCTAssertTrue(read(weeks, perf: flat(8, 100) + flat(6, 90), feeling: .wornOut).suggestDoctor)
    }

    func testDownForTwoMonthsAsksForADoctor() {
        let r = read(flat(8, 100) + [200, 200] + flat(8, 50), perf: flat(8, 100) + flat(10, 90))
        XCTAssertEqual(r.message, .getChecked)
        XCTAssertTrue(r.suggestDoctor)
        XCTAssertGreaterThan(r.downDays ?? 0, 56)
    }

    func testPerformanceBackEndsEveryStage() {
        let weeks = flat(8, 100) + [200, 200] + flat(4, 50)
        XCTAssertEqual(read(weeks, perf: flat(8, 100) + flat(4, 90) + [90, 99]).message, .notComingBack, "one good session")
        XCTAssertEqual(read(weeks, perf: flat(8, 100) + flat(4, 90) + [99, 99]).message, .none)
    }

    func testADeficitNeedsASecondSign() {
        let weeks = flat(8, 100) + flat(3, 200), perf = flat(8, 100) + flat(3, 92)
        XCTAssertEqual(read(weeks, perf: perf, deficit: true).message, .watch)
        XCTAssertEqual(read(weeks, perf: perf, nights: .strained, deficit: true).message, .tooMuchNow)
    }

    func testAnIllnessTheWearerReportedRestsEverything() {
        XCTAssertEqual(read(flat(8, 100) + flat(3, 200), perf: flat(8, 100) + flat(3, 80), unwell: true), .none)
    }

    func testALayoffStartsTheLevelAgain() {
        // Eight weeks at 100, six weeks away, back at 85: that is the layoff, not a fall.
        let before = marks(flat(8, 100))
        let after = (0..<6).map { PerformanceMark(day: day(14 * 7 + 2 + $0 * 7), value: 85) }
        XCTAssertEqual(PerformanceLevel.read(before + after, through: day(19 * 7 + 6)).state, .held)
        XCTAssertEqual(PerformanceLevel.read(before, through: day(14 * 7)).state, .unknown)
    }

    func testOneLiftIsNotStrength() {
        let down = marks(flat(8, 100) + flat(3, 90)), held = marks(flat(11, 100))
        let end = day(11 * 7 - 1)
        XCTAssertEqual(PerformanceLevel.strength([down, held, held], through: end).state, .held)
        XCTAssertEqual(PerformanceLevel.strength([down, down, held], through: end).state, .down)
        XCTAssertEqual(PerformanceLevel.strength([down], through: end).state, .unknown)
    }

    func testFewerBeatsPerKilometreAreBetter() {
        let end = day(11 * 7 - 1)
        XCTAssertEqual(PerformanceLevel.read(marks(flat(8, 900) + flat(3, 990)), higherIsBetter: false, through: end).state, .down)
        XCTAssertEqual(PerformanceLevel.read(marks(flat(8, 900) + flat(3, 800)), higherIsBetter: false, through: end).state, .held)
    }

    /// Ordinary scatter around a level that never moves: how often strength reads as down on a given day.
    func testScatterRarelyReadsAsAFall() {
        var seed: UInt64 = 42
        func uniform() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
        func normal() -> Double { (-2 * log(max(uniform(), 1e-12))).squareRoot() * cos(2 * .pi * uniform()) }
        for sd in [0.025, 0.04] {
            var down = 0, long = 0, total = 0
            for _ in 0..<60 {
                let lifts = (0..<5).map { _ in marks((0..<24).map { _ in 100 * (1 + sd * normal()) }) }
                for w in 12..<24 {
                    let r = PerformanceLevel.strength(lifts, through: day(w * 7 + 6))
                    total += 1
                    if r.state == .down { down += 1; if StrengthSession.daysBetween(r.since!, and: day(w * 7 + 6)) >= 21 { long += 1 } }
                }
            }
            XCTAssertLessThan(Double(down) / Double(total), 0.05, "sd \(sd)")
        }
    }

    /// The other side of the same rule: a real fall of a tenth in every lift has to show.
    func testARealFallShowsThroughTheScatter() {
        var seed: UInt64 = 7
        func uniform() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
        func normal() -> Double { (-2 * log(max(uniform(), 1e-12))).squareRoot() * cos(2 * .pi * uniform()) }
        for (sd, drop) in [(0.025, 0.08), (0.025, 0.10), (0.04, 0.10), (0.04, 0.15)] {
            var seen = [0, 0, 0]
            for _ in 0..<80 {
                let lifts = (0..<5).map { _ in marks((0..<20).map { 100 * ($0 < 12 ? 1 : 1 - drop) * (1 + sd * normal()) }) }
                for (i, w) in [13, 15, 17].enumerated()
                where PerformanceLevel.strength(lifts, through: day(w * 7 + 6)).state == .down { seen[i] += 1 }
            }
            XCTAssertGreaterThan(seen[2], 72, "sd \(sd), drop \(drop): seen in \(seen) of 80")
        }
    }
}
