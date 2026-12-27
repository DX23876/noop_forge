import StrandAnalytics
import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

final class AfterWorkoutTests: XCTestCase {
    private func mark(_ m: Double) -> BestTimes.Mark { .init(distanceM: m, seconds: m / 3, startTs: 0) }
    private func medal(_ id: String) -> Medals.Medal {
        .init(id: id, group: .records, kind: .weight, subject: nil, value: nil, unit: nil, reps: nil, before: nil, times: nil, earnedDay: "2026-12-20", evidenceId: "w", latestDay: nil, isNew: true)
    }
    private let stop = try! JSONDecoder().decode(ForgottenStop.Suggestion.self, from: Data(#"{"endTs":1000,"earliestTs":900,"latestTs":1100,"restMinutes":40,"motionKnown":true}"#.utf8))

    func testTheQuestionComesAloneAndFirst() {
        let a = AfterWorkout.order(startTs: 7, stop: stop, bests: [mark(5_000)], medals: [medal("a")], quiet: false)
        XCTAssertEqual(a.card, .stop); XCTAssertEqual(a.also, []); XCTAssertTrue(a.bests.isEmpty); XCTAssertTrue(a.medals.isEmpty)
        XCTAssertEqual(a.voiceId, "workoutMoment.7")
    }

    func testABestTimeThenAMedal() {
        let a = AfterWorkout.order(startTs: 7, stop: nil, bests: [mark(1_000), mark(5_000)], medals: [medal("a")], quiet: false)
        XCTAssertEqual(a.card, .bestTime); XCTAssertEqual(a.bests.first?.distanceM, 5_000); XCTAssertEqual(a.also, [.medal])
        XCTAssertEqual(AfterWorkout.order(startTs: 7, stop: nil, bests: [], medals: [medal("a")], quiet: false).card, .medal)
        XCTAssertNil(AfterWorkout.order(startTs: 7, stop: nil, bests: [], medals: [], quiet: false).card)
    }

    func testAnIllDayCelebratesNothingButStillAsks() {
        XCTAssertNil(AfterWorkout.order(startTs: 7, stop: nil, bests: [mark(1_000)], medals: [medal("a")], quiet: true).card)
        XCTAssertEqual(AfterWorkout.order(startTs: 7, stop: stop, bests: [], medals: [], quiet: true).card, .stop)
    }

    // MARK: The line
}
