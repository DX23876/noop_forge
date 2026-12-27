import XCTest
@testable import StrandCore

final class NightRegularityTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    /// 23:00 on the evening before day `n` of June 2026, `late` minutes later.
    private func onset(_ n: Int, late: Int = 0) -> Int { 1_780_268_400 + (n - 1) * 86_400 + late * 60 }

    func testANightKeepsItsOwnStoredFigureWhateverCameAfterIt() {
        let stored = ["2026-06-01": 80.0, "2026-06-02": 84, "2026-06-04": 60]
        let night = NightRegularity.read(wakeDay: "2026-06-02", imported: [:], computed: stored, onsets: [], timeZone: utc)
        XCTAssertEqual(night.value, 84)
        XCTAssertEqual(night.usual, 82, "the later night is not part of this one's usual")
        XCTAssertEqual(night.series, [80, 84])
    }

    func testTheImportsFigureWinsItsDay() {
        let night = NightRegularity.read(wakeDay: "2026-06-02", imported: ["2026-06-02": 91],
                                         computed: ["2026-06-01": 80, "2026-06-02": 84], onsets: [], timeZone: utc)
        XCTAssertEqual(night.series, [80, 91])
    }

    func testANightWithoutAStoredFigureIsReadFromItsBedtimes() {
        let read = { (onsets: [Int]) in
            NightRegularity.read(wakeDay: "2026-06-03", imported: ["2026-06-01": 91], computed: [:], onsets: onsets, timeZone: self.utc)
        }
        // 23:00, 23:30 and 22:30: a spread of the square root of 600 minutes.
        XCTAssertEqual(try XCTUnwrap(read([onset(1), onset(2, late: 30), onset(3, late: -30)]).value), 79.58758, accuracy: 1e-4)
        XCTAssertNil(read([onset(1), onset(2)]).value, "two bedtimes say nothing")
        // Either side of midnight is one evening.
        XCTAssertEqual(try XCTUnwrap(read([onset(1, late: 50), onset(2, late: 70), onset(3, late: 60)]).value), 93.2, accuracy: 0.1)
    }

    func testTheSingleFigureIsTheReadingsOwn() {
        for count in [0, 1, 2, 3, 5, 14, 15, 40] {
            let onsets = (0..<count).map { onset($0 + 1, late: ($0 * 7919 % 97) * 3 / 2) }
            XCTAssertEqual(NightRegularity.value(wakeDay: "2026-07-30", imported: nil, computed: nil, onsets: onsets, timeZone: utc),
                           NightRegularity.read(wakeDay: "2026-07-30", imported: [:], computed: [:], onsets: onsets, timeZone: utc).value,
                           "\(count) nights")
        }
    }
}
