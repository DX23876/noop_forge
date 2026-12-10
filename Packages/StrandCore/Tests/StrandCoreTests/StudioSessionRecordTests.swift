import XCTest
@testable import StrandCore
import StrandTraining

final class StudioSessionRecordTests: XCTestCase {
    func testEveryFamilyMapsToACatalogueSport() {
        for family in PlannedDay.Family.allCases where family != .other {
            let name = StudioSessionRecord.workoutSport(family, title: "x")
            XCTAssertNotNil(WorkoutCatalog.sport(named: name), "\(family) -> \(name)")
        }
        XCTAssertEqual(StudioSessionRecord.workoutSport(.other, title: "Football"), "Football")
    }

    func testAGuidedSessionBecomesAManualWorkoutWithoutStrain() throws {
        let session = StudioSession(id: "s", family: .running, effort: .easy, title: "Easy run", weekday: .monday,
                                    minutes: 40, content: .fixed)
        XCTAssertNil(StudioSessionRecord.workout(session, seconds: 30, endTs: 10_000))
        let row = try XCTUnwrap(StudioSessionRecord.workout(session, seconds: 2_400, endTs: 10_000))
        XCTAssertEqual(row.startTs, 7_600)
        XCTAssertEqual(row.sport, "Running")
        XCTAssertEqual(row.source, "manual")
        XCTAssertNil(row.strain)
    }
}
