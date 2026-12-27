import XCTest
@testable import StrandAnalytics

final class HealthspanSlidersTests: XCTestCase {
    typealias E = HealthspanEngine
    typealias S = HealthspanSliders

    private let full = E.Inputs(age: 44.37, sex: .male, sleepHours: 6.13, sleepConsistencyPct: 58.4, dailySteps: 5_421, zone13MinPerWeek: 47.3, zone45MinPerWeek: 3.1,
                                strengthMinPerWeek: 12.2, vo2max: 36.7, restingHR: 63.9, leanMassPct: 74.2)
    private var people: [E.Inputs] {
        [full,
         E.Inputs(age: 29.1, sex: .female, sleepHours: 8.6, sleepConsistencyPct: 91, dailySteps: 12_300, zone13MinPerWeek: 640, zone45MinPerWeek: 70, strengthMinPerWeek: 200, vo2max: 52, restingHR: 44, leanMassPct: 78),
         E.Inputs(age: 67.8, sex: .female, sleepHours: 5.4, sleepConsistencyPct: 41, dailySteps: 2_100, vo2max: 18, restingHR: 78),
         E.Inputs(age: 51, sex: .male, sleepHours: 9.4, sleepConsistencyPct: 70, dailySteps: 8_000, restingHR: 104)]
    }

    func testUnmovedSlidersGiveExactlyThePagesAge() throws {
        for x in people {
            let page = try XCTUnwrap(E.compute(x)).healthspanAge
            XCTAssertEqual(S.outcome(x, moved: [:])?.age, page)
            let sliders = S.sliders(x)
            XCTAssertEqual(sliders.count, E.Component.allCases.filter { x.value($0) != nil }.count)
            let still = try XCTUnwrap(S.outcome(x, moved: Dictionary(uniqueKeysWithValues: sliders.map { ($0.component, $0.value) })))
            XCTAssertEqual(still.age, page); XCTAssertEqual(still.change, 0); XCTAssertEqual(still.values, [:])
            for s in sliders { XCTAssertTrue((s.low...s.high).contains(s.value), "\(s)") }
        }
    }

    func testAStopIsTodaysValueAStepOrAnEnd() throws {
        for s in people.flatMap(S.sliders) {
            XCTAssertEqual(s.stops.filter { $0 == s.value }.count, 1, "the slider can return to today: \(s)")
            XCTAssertEqual(s.stops.first ?? 0, s.low, accuracy: 1e-6); XCTAssertEqual(s.stops.last ?? 0, s.high, accuracy: 1e-6)
            for (a, b) in zip(s.stops, s.stops.dropFirst()) { XCTAssertGreaterThan(b, a); XCTAssertLessThanOrEqual(b - a, s.step + 1e-9) }
        }
        for today in [38.04, 38.5, 38.55, 40.0] {
            let wishes = S.wishes(below: today)
            XCTAssertLessThan(try XCTUnwrap(wishes.first), today - 0.09); XCTAssertGreaterThan(try XCTUnwrap(wishes.first), today - 0.7)
            for (a, b) in zip(wishes, wishes.dropFirst()) { XCTAssertEqual(a - b, 0.5) }
        }
    }

    func testMovedSlidersAreTheEnginesNumber() throws {
        for x in people {
            for s in S.sliders(x) {
                for v in [s.low, s.high, s.value + s.step, s.value - s.step] where (s.low...s.high).contains(v) && v != s.value {
                    var y = x; y.set(s.component, v)
                    let out = try XCTUnwrap(S.outcome(x, moved: [s.component: v]))
                    XCTAssertEqual(out.age, try XCTUnwrap(E.compute(y)).healthspanAge)
                    XCTAssertEqual(try XCTUnwrap(out.changes[s.component]), out.change, accuracy: 1e-9)
                }
                // Past the ends it stays at the end.
                XCTAssertEqual(S.outcome(x, moved: [s.component: 1e9])?.age, S.outcome(x, moved: [s.component: s.high])?.age)
                XCTAssertEqual(S.outcome(x, moved: [s.component: -1e9])?.age, S.outcome(x, moved: [s.component: s.low])?.age)
            }
        }
        // Several at once, better and worse, add up to the change.
        let out = try XCTUnwrap(S.outcome(full, moved: [.sleepDuration: 7.5, .dailySteps: 3_600, .vo2max: 41]))
        XCTAssertEqual(out.changes.values.reduce(0, +), out.change, accuracy: 1e-9)
        XCTAssertLessThan(try XCTUnwrap(out.changes[.sleepDuration]), 0); XCTAssertGreaterThan(try XCTUnwrap(out.changes[.dailySteps]), 0)
        XCTAssertNil(S.outcome(people[2], moved: [.leanMass: 80])?.values[.leanMass], "nothing to start from")
        XCTAssertNil(S.outcome(E.Inputs(age: 40, sex: .male), moved: [.vo2max: 40]))
    }

    func testTheWayLandsOnTheWish() throws {
        for x in people.prefix(3) {
            let today = try XCTUnwrap(E.compute(x)).healthspanAge
            var last = 0
            for younger in [0.2, 0.5, 1, 2, 3, 5, 8] {
                switch S.way(to: today - younger, from: x, body: S.Body(weightKg: 90, heightCm: 175)) {
                case .way(let w):
                    XCTAssertEqual(w.age, today - younger, accuracy: 0.001)
                    XCTAssertGreaterThanOrEqual(w.weeks, last, "a further wish never takes less time"); last = w.weeks
                    check(w, x)
                    XCTAssertEqual(try XCTUnwrap(S.outcome(x, moved: Dictionary(uniqueKeysWithValues: w.steps.map { ($0.component, $0.to) }))).age, w.age, accuracy: 1e-9, "the sliders say the same")
                    // One week less would not do.
                    if w.weeks > 1 {
                        let hurried = w.steps.map { s in (s.component, s.from + (s.to > s.from ? 1 : -1) * min(abs(S.best(s.component, from: x)! - s.from), s.pace.most, s.pace.perWeek * Double(w.weeks - 1))) }
                        XCTAssertGreaterThan(try XCTUnwrap(S.outcome(x, moved: Dictionary(uniqueKeysWithValues: hurried))).age, today - younger - 1e-6)
                    }
                case .tooFar(let w):
                    XCTAssertGreaterThan(w.age, today - younger); check(w, x)
                default: XCTFail("\(younger)")
                }
            }
        }
    }

    private func check(_ w: S.Way, _ x: E.Inputs, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue((1...S.longestWeeks).contains(w.weeks), file: file, line: line)
        XCTAssertFalse(w.steps.isEmpty, file: file, line: line)
        for s in w.steps {
            XCTAssertLessThanOrEqual(abs(s.perWeek), s.pace.perWeek + 1e-9, "\(s)", file: file, line: line)
            XCTAssertLessThanOrEqual(abs(s.to - s.from), s.pace.most + 1e-9, file: file, line: line)
            XCTAssertLessThan(s.years, 0, file: file, line: line)
            if s.component == .sleepDuration { XCTAssertGreaterThan(s.to, s.from, "never less sleep", file: file, line: line); XCTAssertLessThanOrEqual(s.to, 8, file: file, line: line) }
            if s.component == .leanMass { XCTAssertLessThanOrEqual(s.to, E.target(.leanMass, age: x.age, sex: x.sex) + 0.1, "no less fat than the target", file: file, line: line) }
            if s.pace.isStudied { XCTAssertNotNil(s.pace.source, file: file, line: line) }
        }
    }

    func testTheWayKeepsToWhatTheWearerChose() throws {
        let today = try XCTUnwrap(E.compute(full)).healthspanAge
        guard case .way(let w) = S.way(to: today - 0.4, from: full, using: [.dailySteps, .sleepDuration]) else { return XCTFail() }
        XCTAssertTrue(Set(w.steps.map(\.component)).isSubset(of: [.dailySteps, .sleepDuration]))
        XCTAssertEqual(S.way(to: today, from: full), .alreadyThere(today: today))
        XCTAssertEqual(S.way(to: today + 3, from: full), .alreadyThere(today: today))
        XCTAssertEqual(S.way(to: today - 1, from: full, using: []), .nothingToGain)
        // Everything at its best already.
        let done = E.Inputs(age: 30, sex: .female, sleepHours: 8.4, sleepConsistencyPct: 95, dailySteps: 14_000, zone13MinPerWeek: 700, zone45MinPerWeek: 80, strengthMinPerWeek: 90, restingHR: 44, leanMassPct: 80)
        XCTAssertEqual(S.way(to: 10, from: done), .nothingToGain)
        guard case .way(let asleep) = S.way(to: today - 0.05, from: full, using: [.sleepDuration]) else { return XCTFail() }
        XCTAssertTrue(asleep.isStudied)
        guard case .tooFar(let steps) = S.way(to: today - 20, from: full, using: [.dailySteps]) else { return XCTFail() }
        XCTAssertFalse(steps.isStudied)
        XCTAssertEqual(steps.weeks, 10, "5,000 steps at 500 a week")
    }

    func testNobodyIsToldToLoseWeightWhoIsOrWouldBeUnderweight() throws {
        func fat(_ sex: E.Sex, _ kg: Double?, _ cm: Double?, lean: Double) -> S.Step? {
            let x = E.Inputs(age: 40, sex: sex, sleepHours: 6, dailySteps: 4_000, restingHR: 70, leanMassPct: lean)
            let body = S.Body(weightKg: kg, heightCm: cm)
            switch S.way(to: 1, from: x, using: [.leanMass], body: body) {
            case .way(let w), .tooFar(let w):
                let step = w.steps.first { $0.component == .leanMass }
                if let step, let kg, let cm {
                    let end = kg * step.from / step.to / (cm / 100) / (cm / 100)
                    XCTAssertGreaterThanOrEqual(end, 18.5 - 1e-9, "\(sex) \(kg) \(cm)")
                    XCTAssertNotNil(S.lever(.leanMass, to: step.to, from: x, body: body))
                    XCTAssertNil(S.lever(.leanMass, to: step.to, from: x), "no goal without a body")
                }
                return step
            default:
                XCTAssertNil(S.lever(.leanMass, to: lean + 2, from: x, body: body))
                return nil
            }
        }
        XCTAssertNil(fat(.male, 52, 180, lean: 78), "BMI 16")
        XCTAssertNil(fat(.female, 45, 170, lean: 62), "BMI 15.6")
        XCTAssertNil(fat(.male, nil, 180, lean: 70)); XCTAssertNil(fat(.male, 90, nil, lean: 70)); XCTAssertNil(fat(.male, 90, 0, lean: 70))
        for kg in stride(from: 50.0, through: 120, by: 5) { _ = fat(.male, kg, 178, lean: 72); _ = fat(.female, kg, 165, lean: 60) }
        let heavy = try XCTUnwrap(fat(.male, 100, 180, lean: 68)), light = try XCTUnwrap(fat(.male, 62, 180, lean: 68))
        XCTAssertEqual(light.to, 68 * 62 / (18.5 * 1.8 * 1.8), accuracy: 0.05, "it ends where underweight begins")
        XCTAssertGreaterThan(heavy.to, light.to)
    }

    func testAGoalAndTheSliderNameTheSameYears() throws {
        let lever = try XCTUnwrap(S.lever(.dailySteps, to: 9_000, from: full))
        XCTAssertEqual(lever.years, try XCTUnwrap(E.years(reaching: 9_000, on: .dailySteps, from: full)), accuracy: 1e-9)
        XCTAssertNil(S.lever(.dailySteps, to: 4_000, from: full)); XCTAssertNil(S.lever(.sleepDuration, to: full.sleepHours!, from: full))
        // 80 kg at 75 % lean are 60 kg lean; at 80 % that is 75 kg.
        XCTAssertEqual(try XCTUnwrap(S.weightKg(atLeanMass: 80, from: 75, weightKg: 80)), 75, accuracy: 1e-9)
        XCTAssertNil(S.weightKg(atLeanMass: 80, from: 75, weightKg: 0))
        // The weekly step of lean mass is half a percent of the weight.
        XCTAssertEqual(try XCTUnwrap(S.weightKg(atLeanMass: 75 + S.pace(.leanMass, value: 75).perWeek, from: 75, weightKg: 80)), 79.6, accuracy: 1e-9)
    }
}
