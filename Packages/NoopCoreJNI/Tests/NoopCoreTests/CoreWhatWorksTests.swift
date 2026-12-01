import XCTest
import StrandAnalytics
@testable import NoopCore

/// `fitness.whatWorks` carries one row per pair, in the pair order, with the shared words.
final class CoreWhatWorksTests: XCTestCase {
    func testRowsFollowThePairsWithTheSharedWords() throws {
        let findings = WhatWorksFeed.findings(days: [], journal: [], lifts: [], today: "2026-12-01")
        let wire = CoreFitness.whatWorksWire(findings)
        XCTAssertEqual(wire.rows.map(\.id), WhatWorksFeed.PairId.allCases.map(\.rawValue))   // all still counting: PairId order
        XCTAssertTrue(wire.rows.allSatisfy { $0.stage == "notEnough" })
        XCTAssertEqual(wire.rows[0].factor, "Alcohol the evening before")
        XCTAssertEqual(wire.rows[0].detail, "Counted so far: 0 with, 0 without. Each side needs at least 8.")
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(wire), encoding: .utf8))
        XCTAssertTrue(json.contains("\"stageText\":\"Too early\""))
    }
}
