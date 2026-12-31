import XCTest
@testable import StrandTraining

final class WorkoutTimerTotalTests: XCTestCase {
    /// The rest bar began again at zero after a pause or ±15 seconds, since both start the running stretch anew.
    func testTheLengthSurvivesAPauseAndFollowsAChange() throws {
        let start = try XCTUnwrap(WorkoutTimerCoordinator.start(kind: .rest, seconds: 150, now: 1_000))
        XCTAssertEqual(WorkoutTimerCoordinator.total(start), 150)
        let paused = WorkoutTimerCoordinator.pause(start, now: 1_075)
        XCTAssertEqual(WorkoutTimerCoordinator.total(paused), 150)
        let resumed = WorkoutTimerCoordinator.resume(paused, now: 1_500)
        XCTAssertEqual(WorkoutTimerCoordinator.total(resumed), 150)
        XCTAssertEqual(WorkoutTimerCoordinator.remaining(resumed, now: 1_510), 65)
        let longer = WorkoutTimerCoordinator.adjust(resumed, by: 15, now: 1_510)
        XCTAssertEqual(WorkoutTimerCoordinator.total(longer), 165)
        let shorterInPause = WorkoutTimerCoordinator.adjust(paused, by: -15, now: 1_200)
        XCTAssertEqual(WorkoutTimerCoordinator.total(shorterInPause), 135)
    }
}
