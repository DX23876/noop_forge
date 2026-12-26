import XCTest
@testable import StrandCore

final class CachedDateTextTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private func fresh(_ date: Date, _ template: String, _ locale: Locale, _ zone: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = zone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    func testItWritesWhatAFreshFormatterWrites() {
        let zones = [utc, TimeZone(identifier: "Asia/Tokyo")!, TimeZone(identifier: "America/New_York")!]
        for language in ["en", "de", "ru", "zh-Hans", "pt-PT"] {
            for zone in zones {
                for template in ["dMMM", "d MMM", "EEE", "dM"] {
                    for day in stride(from: 0.0, to: 400, by: 37) {
                        let date = Date(timeIntervalSince1970: 1_780_000_000 + day * 86_400)
                        let locale = Locale(identifier: language)
                        XCTAssertEqual(CachedDateText.string(date, template: template, locale: locale, timeZone: zone),
                                       fresh(date, template, locale, zone))
                    }
                }
            }
        }
    }

    func testADayKeyIsReadInItsTimeZone() {
        XCTAssertEqual(CachedDateText.day("2026-12-26", timeZone: utc), Date(timeIntervalSince1970: 1_798_243_200))
        XCTAssertEqual(CachedDateText.day("2026-12-26", timeZone: TimeZone(secondsFromGMT: 3600)!),
                       Date(timeIntervalSince1970: 1_798_243_200 - 3600))
        XCTAssertNil(CachedDateText.day("not a day"))
    }

    func testManyThreadsAtOnce() {
        let expected = fresh(Date(timeIntervalSince1970: 1_798_243_200), "dMMM", Locale(identifier: "de"), utc)
        DispatchQueue.concurrentPerform(iterations: 400) { _ in
            XCTAssertEqual(CachedDateText.string(Date(timeIntervalSince1970: 1_798_243_200), template: "dMMM",
                                                 locale: Locale(identifier: "de"), timeZone: utc), expected)
        }
    }
}
