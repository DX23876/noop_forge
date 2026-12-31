import XCTest
@testable import StrandCore
import WhoopStore

/// The everyday actions from outside the app: a workout is started once and never by guesswork, a stale request opens
/// nothing, and a fast is turned on or off once however often the press arrives.
final class QuickActionsTests: XCTestCase {
    private let start = 1_766_000_000

    func testARunningWorkoutIsShownNotDoubled() {
        XCTAssertEqual(QuickWorkoutStart.answer(asked: "Running", recent: [], running: true), .backToRunning)
        XCTAssertEqual(QuickWorkoutStart.answer(asked: nil, recent: ["Cycling"], running: true), .backToRunning)
    }

    func testTheAskedSportElseTheLastOneElseThePage() {
        XCTAssertEqual(QuickWorkoutStart.answer(asked: "cycling", recent: ["Running"], running: false), .start("Cycling"))
        XCTAssertEqual(QuickWorkoutStart.answer(asked: "Weightlifting", recent: ["Running"], running: false), .strength)
        XCTAssertEqual(QuickWorkoutStart.answer(asked: "No such sport", recent: ["Running"], running: false), .choose)
        XCTAssertEqual(QuickWorkoutStart.answer(asked: nil, recent: ["Weightlifting", "Walking", "Running"], running: false),
                       .start("Walking"))
        XCTAssertEqual(QuickWorkoutStart.answer(asked: nil, recent: ["Weightlifting"], running: false), .choose)
        XCTAssertEqual(QuickWorkoutStart.answer(asked: nil, recent: [], running: false), .choose)
    }

    func testARequestIsOnlyGoodForAShortWhile() {
        let at = Date(timeIntervalSince1970: Double(start))
        let request = QuickActionRequest(page: .startWorkout, sport: "Running", at: at)
        XCTAssertTrue(request.isFresh(now: at))
        XCTAssertTrue(request.isFresh(now: at.addingTimeInterval(119)))
        XCTAssertFalse(request.isFresh(now: at.addingTimeInterval(120)))
        XCTAssertTrue(request.isFresh(now: at.addingTimeInterval(-3_600)))
    }

    func testTurningAFastOnTwiceKeepsTheFirstStart() async throws {
        let store = try await WhoopStore.inMemory()
        let first = try await FastingTimer.turn(on: true, store: store, now: start)
        guard case .started(let fast) = first else { return XCTFail("started") }
        let again = try await FastingTimer.turn(on: true, store: store, now: start + 5)
        XCTAssertEqual(again, .alreadyRunning(fast))
    }

    func testANewFastTakesTheLastLength() async throws {
        let store = try await WhoopStore.inMemory()
        try await FastingTimer.start(store: store, now: start, targetMinutes: 960)
        _ = try await FastingTimer.stop(store: store, at: start + 7_200)
        guard case .started(let next) = try await FastingTimer.turn(on: true, store: store, now: start + 9_000) else {
            return XCTFail("started")
        }
        XCTAssertEqual(next.targetMinutes, 960)
    }

    func testTurningAFastOffTwiceEndsItOnce() async throws {
        let store = try await WhoopStore.inMemory()
        try await FastingTimer.turn(on: true, store: store, now: start)
        guard case .ended(let fast) = try await FastingTimer.turn(on: false, store: store, now: start + 7_200) else {
            return XCTFail("ended")
        }
        XCTAssertEqual(fast.endTs, start + 7_200)
        let again = try await FastingTimer.turn(on: false, store: store, now: start + 7_201)
        XCTAssertEqual(again, .nothingRuns)
        try await FastingTimer.turn(on: true, store: store, now: start + 8_000)
        let slip = try await FastingTimer.turn(on: false, store: store, now: start + 8_010)
        XCTAssertEqual(slip, .dropped)
    }
}
