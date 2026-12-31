import StrandTraining
import XCTest
@testable import StrandCore

/// What a followed route says at its end and when somebody wants to go back.
final class RouteFollowTextTests: XCTestCase {
    func testOnlyAWholeRouteIsARecord() {
        XCTAssertEqual(RunningText.Follow.say(raceAheadS: 40, isFinal: true).id, "follow.say.race.record")
        XCTAssertEqual(RunningText.Follow.say(raceAheadS: 40, isFinal: false).id, "follow.say.race.ahead")
    }

    func testEveryReasonForNoWayBackHasItsOwnSentence() {
        let said = RouteReturn.Nothing.allCases.map { RunningText.Follow.noWayBack($0) }
        XCTAssertEqual(Set(said.map(\.id)).count, said.count); XCTAssertEqual(Set(said.map(\.key)).count, said.count)
    }
}
