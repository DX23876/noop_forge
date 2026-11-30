import XCTest
import StrandAnalytics
import WhoopProtocol
@testable import StrandCore

/// Training Load plan §9.7 Q69 (AI-40): a walk's cardio load counts only its readings at or above 40 % of the
/// heart-rate reserve, reading by reading, with no edge for the whole session; other sports are priced as before.
final class CardioWalkingPricingTests: XCTestCase {
    private let maxHR = 180.0, resting = 60.0    // reserve 120: 40 % sits at 108 bpm

    /// `minutes` of samples every two seconds at `bpm` from `start`.
    private func trace(from start: Int, minutes: Int, bpm: Int) -> [HRSample] {
        stride(from: start, to: start + minutes * 60, by: 2).map { HRSample(ts: $0, bpm: bpm) }
    }

    private func load(_ samples: [HRSample], start: Int, end: Int, sport: String) -> TrainingCardioLoad? {
        CardioLoadPricing.makeCardioLoad(sessionId: "s", samples: samples, start: start, end: end, source: .noopBand,
                                         maxHR: maxHR, restingHR: resting, sex: "male",
                                         minimumReserveShare: CardioLoadPricing.minimumReserveShare(sport: sport))
    }

    func testWhichSportsAreWalking() {
        for sport in ["Walking", "Hiking", "Spazieren", "outdoor_walk", "Wandern"] {
            XCTAssertTrue(CardioLoadPricing.isWalking(sport: sport), sport)
        }
        for sport in ["Running", "Treadmill run", "Trail running", "Cycling", "Swimming", "Strength"] {
            XCTAssertFalse(CardioLoadPricing.isWalking(sport: sport), sport)
        }
        XCTAssertEqual(CardioLoadPricing.minimumReserveShare(sport: "Walking"), ActiveMinutes.moderateReserve)
        XCTAssertEqual(CardioLoadPricing.minimumReserveShare(sport: "Running"), 0)
    }

    func testAWalkCountsOnlyItsModerateMinutes() throws {
        let start = 1_800_000_000
        let slow = trace(from: start, minutes: 15, bpm: 96)            // 30 % of the reserve: light movement
        let brisk = trace(from: start + 15 * 60, minutes: 15, bpm: 132) // 60 %: moderate and up
        let end = start + 30 * 60
        let walk = try XCTUnwrap(load(slow + brisk, start: start, end: end, sport: "Walking"))
        let run = try XCTUnwrap(load(slow + brisk, start: start, end: end, sport: "Running"))
        let briskOnly = try XCTUnwrap(load(trace(from: start, minutes: 15, bpm: 96).map { HRSample(ts: $0.ts, bpm: 0) }
                                           + brisk, start: start, end: end, sport: "Running"))
        XCTAssertLessThan(walk.trimp, run.trimp, "the slow half carries no load on a walk")
        XCTAssertEqual(walk.trimp, briskOnly.trimp, accuracy: 1e-6, "and the brisk half counts in full")
        XCTAssertGreaterThan(walk.trimp, 0)
    }

    /// A stroll entirely below the edge is a measured session with no load, never an unpriced one: an unpriced
    /// session would leave its day as unknown and blank the comparison.
    func testAStrollIsMeasuredWithNoLoad() throws {
        let start = 1_800_000_000
        let stroll = try XCTUnwrap(load(trace(from: start, minutes: 30, bpm: 96), start: start, end: start + 1_800,
                                        sport: "Walking"))
        XCTAssertEqual(stroll.trimp, 0)
        XCTAssertEqual(stroll.source, .noopBand)
        XCTAssertGreaterThan(stroll.coveredMinutes, 20)
    }

    /// No edge for the whole session: one more beat above the edge adds a little load, never the whole walk.
    func testNoCliffPerSession() throws {
        let start = 1_800_000_000
        let below = try XCTUnwrap(load(trace(from: start, minutes: 30, bpm: 107), start: start, end: start + 1_800,
                                       sport: "Walking"))
        let above = try XCTUnwrap(load(trace(from: start, minutes: 30, bpm: 108), start: start, end: start + 1_800,
                                       sport: "Walking"))
        XCTAssertEqual(below.trimp, 0)
        let mixed = trace(from: start, minutes: 29, bpm: 107) + trace(from: start + 29 * 60, minutes: 1, bpm: 108)
        let one = try XCTUnwrap(load(mixed, start: start, end: start + 1_800, sport: "Walking"))
        XCTAssertGreaterThan(one.trimp, 0)
        XCTAssertLessThan(one.trimp, above.trimp / 10, "a minute over the edge adds a minute's load")
    }

    /// The ledger version moved with the rule, so a row priced under the old rule is never read as current.
    func testLedgerMethodVersionMarksTheRule() {
        XCTAssertEqual(CardioLoadPricing.cardioLoadMethod, "banister-hrr")
        XCTAssertEqual(CardioLoadPricing.cardiovascularLoadRecipeVersion, 3)
    }
}
