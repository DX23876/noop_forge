import XCTest
@testable import StrandTraining

final class RecordAttemptTests: XCTestCase {
    func testNothingBeforeTheStart() {
        let a = RecordAttempt(day: "2027-01-15", meters: 5_000, under: 1_500)
        XCTAssertNil(a.reading(distanceM: 2_000, movingS: 700))
        XCTAssertEqual(a.paceS, 300)
    }

    func testAnEvenPaceIsNeitherAheadNorBehind() throws {
        var a = RecordAttempt(day: "2027-01-15", meters: 5_000, under: 1_500)
        a.begin(distanceM: 1_800, movingS: 720)
        let r = try XCTUnwrap(a.reading(distanceM: 1_800 + 2_500, movingS: 720 + 750))
        XCTAssertEqual(try XCTUnwrap(r.aheadS), 0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(r.needsS), 300, accuracy: 0.01)
        XCTAssertEqual(r.leftM, 2_500); XCTAssertEqual(r.share, 0.5); XCTAssertFalse(r.done)
    }

    func testAheadBehindAndTheFirstMetres() throws {
        var a = RecordAttempt(day: "d", meters: 1_000, under: 240)
        a.begin(distanceM: 0, movingS: 0)
        XCTAssertNil(try XCTUnwrap(a.reading(distanceM: 100, movingS: 20)).aheadS)
        XCTAssertEqual(try XCTUnwrap(a.reading(distanceM: 500, movingS: 110)?.aheadS), 10, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(a.reading(distanceM: 500, movingS: 130)?.aheadS), -10, accuracy: 0.01)
    }

    func testAGoalOutOfReachNamesNoPace() throws {
        var a = RecordAttempt(day: "d", meters: 1_000, under: 240)
        a.begin(distanceM: 0, movingS: 0)
        XCTAssertNil(try XCTUnwrap(a.reading(distanceM: 500, movingS: 230)).needsS)
        let end = try XCTUnwrap(a.reading(distanceM: 1_010, movingS: 238))
        XCTAssertTrue(end.done); XCTAssertNil(end.needsS); XCTAssertEqual(end.share, 1); XCTAssertEqual(end.leftM, 0)
    }

    func testOnlyARunIsAnAttempt() {
        let lift = RecordCall(day: "d", goal: .bodyweight(exerciseId: "noop:push-up", reps: 20), best: 19, bestDay: nil, chance: .good, why: [], madeAt: 0)
        XCTAssertNil(RecordAttempt(lift))
    }
}
