import XCTest
@testable import NoopCore

/// The operations Kotlin may ask from the UI thread (issue #215): answered on the calling thread, so a page that draws
/// waits for no thread of the pool and no main actor, both of which the history rebuild can hold for seconds.
final class CoreCallImmediateTests: XCTestCase {
    func testTheWordsAndFiguresOfAPageAreAnsweredAtOnce() async {
        let asked: [(op: String, args: String)] = [
            ("l10n.format", #"{"items":[{"key":"Activity","args":[]}]}"#),
            ("workout.sportName", #"{"sport":"Running"}"#),
            ("widgets.scoreAge", #"{"asOf":1800000000,"now":1800000060,"scoreDay":"2027-01-14"}"#),
            ("strap.helloRetryDue", #"{"retries":0,"nowSec":1800000000}"#),
            ("backup.problemText", #"{"code":"noSpace","restoring":false}"#),
        ]
        for (op, args) in asked {
            let direct = CoreCall.immediate(op, args)
            XCTAssertNotNil(direct, op)
            XCTAssertEqual(direct?.contains(#""error""#), false, op)
            let through = await CoreCall.run(op, args)
            XCTAssertEqual(direct, through, "\(op) answers the same through both doors")
        }
    }

    func testATapOnTheDayLineIsAQuarterHour() {
        XCTAssertEqual(CoreCall.immediate("day.moment", #"{"from":0,"to":7200,"at":0.5}"#), #"{"ts":3600}"#)
    }

    /// What reads the store or needs the main actor may not slip in: on the calling thread it would hold that thread.
    func testWhatNeedsTheStoreIsNotAnsweredThere() {
        for op in ["read.tileHistory", "today.snapshot", "goals.snapshot", "sql.query", "day.page", "strap.health",
                   "backup.checks.list", "core.setResources", "studio.state"] {
            XCTAssertNil(CoreCall.immediate(op, "{}"), op)
        }
    }
}
