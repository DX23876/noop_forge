import XCTest
@testable import StrandTraining

final class EffortReserveTests: XCTestCase {
    private let t0 = 1_780_000_000
    private func reserve(_ cp: Double = 250, _ w: Double = 20_000) -> EffortReserve { EffortReserve(lastingW: cp, capacityJ: w)! }
    /// (seconds, watts); nil watts are silence.
    private func grid(_ parts: [(Int, Double?)]) -> SecondGrid { SecondGrid(firstTs: t0, values: parts.flatMap { Array(repeating: $0.1, count: $0.0) }) }

    func testAConstantEffortEmptiesItWhenTheModelSays() throws {
        for (cp, w) in [(180.0, 12_000.0), (250, 20_000), (340, 27_000)] {
            for over in [20.0, 60, 150, 400] {
                let r = reserve(cp, w), seconds = Int(w / over)
                let c = try XCTUnwrap(r.course(grid([(seconds + 60, cp + over)])))
                let empty = try XCTUnwrap(c.left.firstIndex { $0 <= 0 })
                XCTAssertEqual(Double(empty), w / over, accuracy: 0.01 * w / over + 2, "\(cp) W and \(over) more")
                XCTAssertEqual(r.secondsLeft(r.full, at: cp + over)!, w / over, accuracy: 0.001)
            }
            XCTAssertNil(reserve(cp, w).secondsLeft(reserve(cp, w).full, at: cp))
        }
    }

    func testRecoveryFollowsTheDifferentialEquation() {
        // Solved here in small Euler steps, independent of the exact form in the code.
        for (watts, seconds) in [(0.0, 120.0), (100, 300), (200, 600), (249, 900)] {
            let r = reserve()
            var tank = r.full
            r.step(&tank, watts: 450, seconds: 80)
            XCTAssertEqual(tank.leftJ, 4_000, accuracy: 0.001)
            var euler = tank.leftJ
            for _ in 0..<Int(seconds * 100) { euler += 0.01 * (250 - watts) * (20_000 - euler) / 20_000 }
            r.step(&tank, watts: watts, seconds: seconds)
            XCTAssertEqual(tank.leftJ, euler, accuracy: 5, "\(watts) W")
            XCTAssertLessThan(tank.leftJ, 20_000)
        }
    }

    func testTheStepLengthChangesNothing() {
        let r = reserve()
        var a = r.full, b = r.full
        for w in [400.0, 120, 330, 0, 280] {
            r.step(&a, watts: w, seconds: 40)
            for _ in 0..<160 { r.step(&b, watts: w, seconds: 0.25) }
        }
        XCTAssertEqual(a.leftJ, b.leftJ, accuracy: 0.001)
    }

    func testIntervalsAreFoundOneByOne() throws {
        for (count, on, watts) in [(4, 180, 320.0), (6, 60, 400), (3, 240, 300)] {
            let parts: [(Int, Double?)] = [(600, 150)] + (0..<count).flatMap { _ in [(on, watts), (180, 120)] as [(Int, Double?)] }
            let c = try XCTUnwrap(reserve().course(grid(parts)))
            XCTAssertEqual(c.efforts.count, count, "\(count) x \(on) s")
            for (i, e) in c.efforts.enumerated() {
                let start = t0 + 600 + i * (on + 180)
                XCTAssertEqual(Double(e.endTs), Double(start + on), accuracy: 3)
                XCTAssertEqual(e.used, Double(on) * (watts - 250) / 20_000, accuracy: 0.03)
                XCTAssertEqual(Double(e.startTs), Double(start), accuracy: 8)
            }
            for (a, b) in zip(c.efforts, c.efforts.dropFirst()) { XCTAssertLessThanOrEqual(b.after, a.after + 0.001, "each repeat goes deeper") }
            XCTAssertEqual(c.lowest, c.efforts.last!.after)
        }
        XCTAssertEqual(try XCTUnwrap(reserve().course(grid([(3_600, 180)]))).efforts, [], "an easy ride has none")
    }

    func testLiveAndAfterwardsAreOneNumber() throws {
        var r = SeededRandom(4)
        let watts = (0..<1_800).map { i -> Double? in Double.random(in: 0...1, using: &r) < 0.05 ? nil : ((i / 120) % 2 == 0 ? 340 : 160) + r.normal(25) }
        let all = try XCTUnwrap(reserve().course(SecondGrid(firstTs: t0, values: watts)))
        for now in [30, 400, 1_111, 1_799] {
            let live = try XCTUnwrap(reserve().course(SecondGrid(firstTs: t0, values: Array(watts.prefix(now)))))
            XCTAssertEqual(live.left, Array(all.left.prefix(now)))
        }
    }

    func testSilenceIsRestAndIsCounted() throws {
        let c = try XCTUnwrap(reserve().course(grid([(120, 350), (4, nil), (60, 350), (300, nil), (60, 350)])))
        XCTAssertEqual(c.silentSeconds, 295, "a short gap keeps the last value")
        XCTAssertEqual(c.left[183], 1 - 184 * 100 / 20_000, accuracy: 0.001)
        XCTAssertGreaterThan(c.left[480], c.left[183])
        // The meter went silent a minute ago.
        let live = try XCTUnwrap(reserve().course(grid([(120, 350)]), until: t0 + 180))
        XCTAssertNil(live.watts)
        XCTAssertEqual(live.left.count, 180)
        XCTAssertGreaterThan(live.left.last!, live.left[119])
        XCTAssertEqual(try XCTUnwrap(reserve().course(grid([(120, 350)]), until: t0 + 122)).watts, 350)
        XCTAssertNil(reserve().course(SecondGrid(firstTs: t0, values: [])))
        XCTAssertEqual(try XCTUnwrap(reserve().course(grid([(10, 100)]), until: .max)).left.count, SecondGrid.maxSeconds)
    }

    func testGoingOnPastEmptyShowsTheEstimateIsTooLow() throws {
        let c = try XCTUnwrap(reserve().course(grid([(260, 350)])))
        XCTAssertEqual(c.lowest, 0)
        XCTAssertEqual(c.tank.beyondJ, 6_000, accuracy: 1)
        XCTAssertTrue(c.tooLow)
        XCTAssertFalse(try XCTUnwrap(reserve().course(grid([(205, 350)]))).tooLow)
    }

    func testItNeedsTheWearersOwnHardRides() {
        func hard(_ day: String, _ seconds: Int, _ cp: Double, _ w: Double) -> RideTrace {
            let watts = cp + w / Double(seconds)
            return RideTrace(day: day, power: SecondGrid(firstTs: t0, values: Array(repeating: 120, count: 300) + Array(repeating: watts, count: seconds) + Array(repeating: 100, count: 300)),
                             heartRate: SecondGrid(firstTs: t0, values: Array(repeating: 130, count: 300) + Array(repeating: 183, count: seconds) + Array(repeating: 130, count: 300)))
        }
        for (cp, w) in [(200.0, 14_000.0), (260, 20_000), (330, 25_000)] {
            let rides = [("2026-08-01", 180), ("2026-08-05", 360), ("2026-08-09", 720)].map { hard($0.0, $0.1, cp, w) }
            guard case .success(let r) = EffortReserve.learn(rides: rides, maxHeartRate: 190, today: "2026-08-20") else { XCTFail("\(cp)"); continue }
            XCTAssertEqual(r.lastingW, cp, accuracy: cp * 0.02)
            XCTAssertEqual(r.capacityJ, w, accuracy: w * 0.1)
            XCTAssertEqual(EffortReserve.learn(rides: Array(rides.prefix(2)), maxHeartRate: 190, today: "2026-08-20"), .failure(.tooFewEfforts))
            XCTAssertEqual(EffortReserve.learn(rides: rides, maxHeartRate: nil, today: "2026-08-20"), .failure(.noHeartRate))
        }
        XCTAssertEqual(EffortReserve.learn(rides: [], maxHeartRate: 190, today: "2026-08-20"), .failure(.noSessions))
        XCTAssertNil(EffortReserve(lastingW: 250, capacityJ: 500))
        XCTAssertNil(EffortReserve(lastingW: .nan, capacityJ: 20_000))
    }

    func testItIsShownInSteps() {
        XCTAssertEqual([0, 0.004, 0.03, 0.12, 0.13, 0.5, 0.99, 1, 1.2].map(EffortReserve.shown), [0, 5, 5, 10, 15, 50, 100, 100, 100])
    }
}
