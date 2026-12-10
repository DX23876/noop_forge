@testable import StrandCore
import XCTest

/// How the Today hero names the provider of a score, on both platforms (`ScoreProvenance.label`).
final class ScoreProvenanceTests: XCTestCase {
    func testAProviderIsNamedByItsStableIdOrItsBrand() {
        XCTAssertEqual(ScoreProvenance.label(sourceId: "apple-health", brand: nil), .name("Apple Watch"))
        XCTAssertEqual(ScoreProvenance.label(sourceId: "oura-api", brand: nil), .name("Oura"))
        XCTAssertEqual(ScoreProvenance.label(sourceId: "my-whoop", brand: nil), .name("WHOOP"))
        XCTAssertEqual(ScoreProvenance.label(sourceId: "whoop-AB12", brand: "whoop"), .name("WHOOP"),
                       "the registry brand wins, spelled as the product spells it")
        XCTAssertEqual(ScoreProvenance.label(sourceId: "polar-1", brand: "Polar"), .name("Polar"))
    }

    func testTheWordsEachPlatformTranslatesStayTokens() {
        XCTAssertEqual(ScoreProvenance.label(sourceId: "activity-file", brand: nil), .workoutFiles)
    }

    func testAnUnknownIdStaysVisibleRatherThanClaimingWhoop() {
        XCTAssertEqual(ScoreProvenance.label(sourceId: "something-new", brand: nil), .name("something-new"))
    }

    /// A watch's own rows and the scores computed from them name the watch, in the hero and in row lists,
    /// and nothing else is claimed as one (NOOP without a strap).
    func testAWatchAndItsComputedScoresAreNamedByTheWatch() {
        for id in ["apple-watch", "apple-watch-noop"] {
            XCTAssertEqual(ScoreProvenance.healthPlatformName(sourceId: id), "Apple Watch")
            XCTAssertEqual(ScoreProvenance.label(sourceId: id, brand: nil), .name("Apple Watch"))
        }
        for id in ["health-connect-watch", "health-connect-watch-noop"] {
            XCTAssertEqual(ScoreProvenance.healthPlatformName(sourceId: id), "Health Connect")
            XCTAssertEqual(ScoreProvenance.label(sourceId: id, brand: nil), .name("Health Connect"))
        }
        for id in ["my-whoop", "my-whoop-noop", "apple-health", "oura-import"] {
            XCTAssertNil(ScoreProvenance.healthPlatformName(sourceId: id))
        }
    }
}
