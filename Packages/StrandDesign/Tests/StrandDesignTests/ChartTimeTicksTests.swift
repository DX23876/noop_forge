import XCTest
@testable import StrandDesign

/// The Swift half of a tier table written twice, in two languages: `chartTimeTicks` here and
/// `chartTimeTicks` in Kotlin `Charts.kt`, pinned there by `ChartTimeTicksTest`. Eight thresholds
/// duplicated across platforms is exactly the shape that drifts, and a drift is invisible in a build.
///
/// Only POSITIONS are compared, because only positions are shared: Swift draws its labels with
/// `chartTimeLabelFormat` in the viewer's locale while Kotlin formats "HH:mm" itself, so the function
/// returns dates and never formats a string.
final class ChartTimeTicksTests: XCTestCase {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Kyiv")!
        return c
    }()

    private func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int = 0) -> Date {
        var c = DateComponents()
        c.year = y; c.month = mo; c.day = d; c.hour = h; c.minute = mi; c.second = s
        return calendar.date(from: c)!
    }

    /// "HH:mm" purely so a failure reads as clock times rather than as epoch seconds.
    private func hhmm(_ dates: [Date]) -> [String] {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        return dates.map { f.string(from: $0) }
    }

    private func ticks(_ start: Date, _ end: Date, deepZoom: Bool = false) -> [String] {
        hhmm(chartTimeTicks(start: start, end: end, calendar: calendar, deepZoom: deepZoom))
    }

    // MARK: The static tiers, shared by every caller

    func testSixHourTicksAboveTwentyHours() {
        XCTAssertEqual(ticks(at(2026, 7, 9, 10, 30), at(2026, 7, 10, 10, 30)).filter { $0 == "00:00" },
                       ["00:00"], "a window crossing midnight lands on 00:00 exactly once")
    }

    func testTwoHourTicksAboveFiveHours() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 9, 30), at(2026, 7, 10, 15, 30)),
                       ["10:00", "12:00", "14:00"])
    }

    func testOneHourTicksAboveTwoHours() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 13, 10), at(2026, 7, 10, 16, 10)),
                       ["14:00", "15:00", "16:00"])
    }

    func testQuarterHourTicksOnAnHourWindow() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 14, 5), at(2026, 7, 10, 15, 5)),
                       ["14:15", "14:30", "14:45", "15:00"])
    }

    // MARK: The deep-zoom tiers, opened only by the surface that zooms

    /// Labels with minutes in them are wide: six or more run into each other on a phone. Every zoom from one minute
    /// to two hours, starting on a round time (the case with the most ticks).
    func testDeepZoomNeverHasMoreThanFiveTicks() {
        for minutes in 1..<120 {
            let count = ticks(at(2026, 7, 10, 14, 0), at(2026, 7, 10, 14 + minutes / 60, minutes % 60), deepZoom: true).count
            XCTAssertTrue((2...5).contains(count), "\(minutes) min: \(count) ticks")
        }
    }

    func testTenMinuteTicksOnHalfAnHour() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 14, 2), at(2026, 7, 10, 14, 32), deepZoom: true),
                       ["14:10", "14:20", "14:30"])
    }

    func testFiveMinuteTicksOnTenMinutes() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 14, 1), at(2026, 7, 10, 14, 11), deepZoom: true),
                       ["14:05", "14:10"])
    }

    func testTwoMinuteTicksOnFiveMinutes() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 14, 0, 30), at(2026, 7, 10, 14, 5, 30), deepZoom: true),
                       ["14:02", "14:04"])
    }

    /// The Today guarantee. Today's HR card shares this chart and hands it the RENDERED extent of its
    /// banked buckets, not a nominal window, so a morning holding ten minutes of HR arrives here with a
    /// ten-minute span. Without `deepZoom` the walk must stay at 15-minute steps: the per-tick dotted
    /// gridlines have no overlap-skip, so finer tiers would put ten of them on a small card.
    func testAShortWindowKeepsQuarterHourTicksWithoutDeepZoom() {
        XCTAssertEqual(ticks(at(2026, 7, 10, 14, 1), at(2026, 7, 10, 14, 11)), [],
                       "no quarter-hour boundary falls inside, so there is nothing to draw")
        XCTAssertEqual(ticks(at(2026, 7, 10, 14, 10), at(2026, 7, 10, 14, 20)), ["14:15"],
                       "one boundary inside gives exactly one tick, not six")
    }

    /// A malformed window yields nothing rather than spinning the bounded walk.
    func testAnEmptyOrInvertedWindowHasNoTicks() {
        let t = at(2026, 7, 10, 14, 0)
        XCTAssertEqual(ticks(t, t), [])
        XCTAssertEqual(ticks(at(2026, 7, 10, 15, 0), at(2026, 7, 10, 14, 0)), [])
    }

    // MARK: The labels

    private func labels(_ start: Date, _ end: Date, _ locale: String) -> [String] {
        let dates = chartTimeTicks(start: start, end: end, calendar: calendar, deepZoom: true)
        let format = chartTimeLabelFormat(for: dates, calendar: calendar, locale: Locale(identifier: locale))
        return dates.map { $0.formatted(format).replacingOccurrences(of: "\u{202F}", with: " ") }
    }

    /// Swift Charts' own labels add the date to every tick here, and they run into each other on a phone.
    func testLabelsAcrossMidnightAreTimesOnly() {
        XCTAssertEqual(labels(at(2026, 7, 9, 12, 0), at(2026, 7, 10, 12, 0), "en_US"), ["12 PM", "6 PM", "12 AM", "6 AM", "12 PM"])
        XCTAssertEqual(labels(at(2026, 7, 9, 23, 10), at(2026, 7, 10, 0, 40), "en_US"), ["11:30 PM", "12:00 AM", "12:30 AM"])
        XCTAssertEqual(labels(at(2026, 7, 9, 23, 10), at(2026, 7, 10, 0, 40), "de_DE"), ["23:30", "00:00", "00:30"])
    }
}
