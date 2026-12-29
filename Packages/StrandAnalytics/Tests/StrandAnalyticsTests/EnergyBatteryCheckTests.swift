import XCTest
@testable import StrandAnalytics

final class EnergyBatteryCheckTests: XCTestCase {
    typealias C = EnergyBatteryCheck

    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return state ^ (state >> 29) }
    }

    /// Four answers a day; `felt` says what the person feels from everything known.
    private func answers(days: Int = 40, seed: UInt64 = 7, noise: Double = 5, before: Bool = true, _ felt: (C.Answer) -> Double) -> [C.Answer] {
        var g = Seeded(state: seed), out: [C.Answer] = []
        for d in 0..<days {
            let sleep = Double.random(in: 280...540, using: &g), charge = Double.random(in: 20...95, using: &g), drain = Double.random(in: 1.5...4.5, using: &g)
            for hour in [9.0, 13, 17, 21] {
                let h = hour + Double.random(in: -0.8...0.8, using: &g), awake = h - 7
                var a = C.Answer(day: String(format: "2026-%02d-%02d", 1 + d / 28, 1 + d % 28), ts: 1_770_000_000 + d * 86_400 + Int(h * 3_600), minuteOfDay: Int(h * 60), felt: 0,
                                 askedBeforeValue: before, battery: max(0, 40 + charge / 2 - drain * awake), hoursAwake: awake, asleepMinutes: sleep, charge: charge)
                a.felt = min(100, max(0, felt(a) + Double.random(in: -noise...noise, using: &g)))
                out.append(a)
            }
        }
        return out
    }
    private func report(_ a: [C.Answer]) throws -> C.Report {
        guard case .report(let r) = C.run(a) else { throw XCTSkip("not enough") }
        XCTAssertEqual(r.comparisons.map(\.rival), C.Rival.allCases)
        return r
    }
    private func verdict(_ r: C.Report, _ rival: C.Rival) -> C.Verdict { r.comparisons.first { $0.rival == rival }!.verdict }

    func testItFindsWhatIsThere() throws {
        // The person feels what the battery says, on a scale of their own.
        for seed in [1, 2, 3] as [UInt64] {
            let r = try report(answers(seed: seed) { 20 + 0.6 * $0.battery })
            XCTAssertTrue(r.beatsAll, "\(r)")
            XCTAssertLessThan(r.comparisons[0].batteryError, 4)
        }
        // The person feels the time of day and nothing else.
        let clock = try report(answers {
            let turn: Double = 2.0 * Double.pi * Double($0.minuteOfDay - 780) / 1_440.0
            return 50.0 + 25.0 * cos(turn)
        })
        XCTAssertEqual(verdict(clock, .clock), .worse); XCTAssertFalse(clock.beatsAll)
        // Charge in a straight line.
        XCTAssertEqual(verdict(try report(answers { $0.charge - 2 * $0.hoursAwake }), .chargeLine), .worse)
        // Sleep and time awake.
        XCTAssertEqual(verdict(try report(answers { $0.asleepMinutes / 6 - 2 * $0.hoursAwake + 10 }), .clockAwakeSleep), .worse)
    }

    func testChanceIsNotCalledBetter() throws {
        var called = 0
        for seed in 1...30 as ClosedRange<UInt64> {
            let r = try report(answers(seed: seed, noise: 30) { _ in 50 })
            called += r.beatsAll ? 1 : 0
            XCTAssertNotEqual(verdict(r, .clock), .tooFew)
        }
        XCTAssertEqual(called, 0)
    }

    func testOnlyHonestAnswersCount() {
        XCTAssertEqual(C.run(answers(before: false) { $0.battery }), .notEnough(days: 0, answers: 0), "asked after the value was shown")
        XCTAssertEqual(C.run(answers(days: 13) { $0.battery }), .notEnough(days: 13, answers: 52))
        XCTAssertEqual(C.run([]), .notEnough(days: 0, answers: 0))
        // Always the same answer: nothing to win, nothing breaks.
        guard case .report(let r) = C.run(answers(noise: 0.0001) { _ in 50 }) else { return XCTFail() }
        XCTAssertFalse(r.beatsAll)
        // One answer a day, every other day: a day earlier there is none.
        let rare = answers(days: 80) { $0.battery }.filter { $0.minuteOfDay < 660 }.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        guard case .report(let few) = C.run(rare) else { return XCTFail() }
        XCTAssertEqual(verdict(few, .dayBefore), .tooFew)
    }

    func testTheFitIsExactWithoutNoise() throws {
        let x: [[Double]] = (0..<20).map { (i: Int) -> [Double] in [1.0, Double(i), Double(i * i % 7)] }
        let y: [Double] = x.map { (row: [Double]) -> Double in 3.0 - 2.0 * row[1] + 0.5 * row[2] }
        let w = try XCTUnwrap(C.fit(x, y))
        for (a, b) in zip(w, [3, -2, 0.5]) { XCTAssertEqual(a, b, accuracy: 1e-4) }
    }
}
