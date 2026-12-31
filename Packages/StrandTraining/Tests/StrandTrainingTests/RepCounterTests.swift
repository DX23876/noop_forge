import XCTest
@testable import StrandTraining

/// "20 push-ups" in between (`RepCounter`).
final class RepCounterTests: XCTestCase {
    private let noon = 1_800_000_000
    private var n = 0
    private func tap(_ reps: Int, _ at: Int = 0, day: String = "2027-01-15", _ move: RepMove = .pushUps) -> RepCounter.Tap {
        n += 1
        return .init(id: "\(n)", move: move, day: day, ts: noon + at, reps: reps)
    }

    func testNothing() {
        XCTAssertEqual(RepCounter.total(.pushUps, day: "2027-01-15", taps: [], workouts: []), 0)
        XCTAssertEqual(RepCounter.credits([], workouts: []), [])
        XCTAssertNil(RepCounterSettings().target(.pushUps))
        XCTAssertEqual(RepCounterSettings().amount(.pushUps), 10)
    }

    func testAWorkoutIsNeverCountedTwice() {
        let w = RepCounter.Logged(move: .pushUps, day: "2027-01-15", startTs: noon, endTs: noon + 1_800, reps: [15, 12])
        let taps = [tap(15, 600), tap(12, 1_800 + 899), tap(20, 1_800 + 901), tap(10, 600, .squats)]
        XCTAssertEqual(RepCounter.total(.pushUps, day: "2027-01-15", taps: taps, workouts: [w]), 47)
        XCTAssertEqual(RepCounter.total(.squats, day: "2027-01-15", taps: taps, workouts: [w]), 10)
        XCTAssertEqual(RepCounter.credits(taps, workouts: [w]).filter { $0.move == .pushUps }.map(\.reps), [20])
    }

    func testTapsTogetherAreOneSet() {
        XCTAssertEqual(RepCounter.credits([tap(10), tap(10, 60), tap(10, 600)], workouts: []).map(\.reps), [20], "ten is half of what the wearer does")
    }

    func testAFewRepetitionsAreNoSet() {
        XCTAssertEqual(RepCounter.credits([tap(4)], workouts: []), [])
        let strong = RepCounter.Logged(move: .pushUps, day: "2027-01-10", startTs: noon - 5 * 86_400, endTs: noon - 5 * 86_400 + 600, reps: [40])
        XCTAssertEqual(RepCounter.credits([tap(20)], workouts: [strong]), [])
        XCTAssertEqual(RepCounter.credits([tap(24)], workouts: [strong]).count, 1)
    }

    func testAtMostSixSetsADay() {
        XCTAssertEqual(RepCounter.credits((0..<10).map { tap(10, $0 * 3_600) }, workouts: []).count, 6)
    }

    func testStreakKeepsWaitingForToday() {
        let t = ["2027-01-13": 50, "2027-01-14": 60, "2027-01-15": 20]
        XCTAssertEqual(RepCounter.streak(.pushUps, target: 50, today: "2027-01-15", totals: t), 2)
        XCTAssertEqual(RepCounter.streak(.pushUps, target: 20, today: "2027-01-15", totals: t), 3)
        XCTAssertEqual(RepCounter.streak(.pushUps, target: 0, today: "2027-01-15", totals: t), 0)
    }

    func testSettingsStayInBounds() {
        let s = RepCounterSettings(amounts: ["pushUps": 9_000], targets: ["pushUps": 2, "squats": -1])
        XCTAssertEqual(s.amount(.pushUps), 200); XCTAssertEqual(s.target(.pushUps), 5); XCTAssertNil(s.target(.squats))
    }
}
