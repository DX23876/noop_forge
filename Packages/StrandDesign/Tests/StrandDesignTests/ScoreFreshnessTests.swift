import XCTest
@testable import StrandDesign

/// One rule for how old a score may look outside the app (decision 3, 2026-12-17): the watch and the phone's widgets
/// both read `ScoreFreshness`, so they cannot disagree about whether a figure is today's.
final class ScoreFreshnessTests: XCTestCase {
    private func noon(_ key: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: "\(key) 12:00")!
    }

    func testTheDayTheScoreIsAboutDecidesTheLabel() {
        let now = noon("2026-12-17")
        XCTAssertTrue(ScoreFreshness.isFreshToday(scoreDay: "2026-12-17", asOf: now, now: now))
        XCTAssertFalse(ScoreFreshness.isFreshToday(scoreDay: "2026-12-16", asOf: now, now: now))
        XCTAssertEqual(ScoreFreshness.kind(scoreDay: "2026-12-16", asOf: now, now: now), .yesterday)
        XCTAssertEqual(ScoreFreshness.kind(scoreDay: "2026-12-07", asOf: now, now: now), .daysAgo(10))
    }

    func testStaleAfterADayAndAHalf() {
        let asOf = noon("2026-12-15")
        XCTAssertFalse(ScoreFreshness.isStale(asOf: asOf, now: asOf.addingTimeInterval(35 * 3600)))
        XCTAssertTrue(ScoreFreshness.isStale(asOf: asOf, now: asOf.addingTimeInterval(37 * 3600)))
    }

    func testTheWatchSnapshotForwardsToTheSameRule() {
        let now = noon("2026-12-17")
        let snap = WatchScoreSnapshot(charge: 60, chargeCalibrating: false, effort: nil, effortCalibrating: false,
                                      rest: nil, restCalibrating: false, hr: nil, sleepSummary: "",
                                      asOf: now.addingTimeInterval(-40 * 3600), scoreDay: "2026-12-15")
        XCTAssertEqual(snap.isStale(now: now), ScoreFreshness.isStale(asOf: snap.asOf, now: now))
        XCTAssertEqual(snap.freshnessText(now: now), ScoreFreshness.text(scoreDay: "2026-12-15", asOf: snap.asOf, now: now))
        XCTAssertFalse(snap.isFreshToday(now: now))
    }
}
