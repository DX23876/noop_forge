import XCTest
@testable import StrandCore

final class PhotoPlaceLightTests: XCTestCase {
    /// 2026-12-21 00:00 and 2026-06-21 00:00 in Berlin.
    private let winter = 1_797_807_600.0, summer = 1_781_992_800.0
    private func light(_ day: Double, _ hour: Double) -> PhotoPlaceLight {
        PhotoPlaceLight.at(Date(timeIntervalSince1970: day + hour * 3600))
    }

    func testADayPassesThroughTheSixLightsInOrder() {
        for day in [winter, summer] {
            var seen: [PhotoPlaceLight.Mood] = []
            for minute in stride(from: 0.0, to: 1440, by: 5) {
                let mood = light(day, minute / 60).still
                if seen.last != mood { seen.append(mood) }
            }
            XCTAssertEqual(seen, [.night, .dawn, .morning, .noon, .evening, .dusk, .night])
        }
    }

    func testAShortDayHasItsMiddayAndALongEveningItsLight() {
        XCTAssertEqual(light(winter, 12.5), PhotoPlaceLight(from: .noon, to: .noon, mix: 0))
        XCTAssertEqual(light(winter, 18).still, .night)
        XCTAssertEqual(light(summer, 19).still, .evening)
    }

    /// The picture is redrawn once a minute; no minute of a year may show a jump.
    func testTheLightNeverJumps() {
        func shares(_ t: Double) -> [Double] {
            let l = PhotoPlaceLight.at(Date(timeIntervalSince1970: t))
            return PhotoPlaceLight.Mood.allCases.map { ($0 == l.from ? 1 - l.mix : 0) + ($0 == l.to ? l.mix : 0) }
        }
        for day in stride(from: 0.0, to: 365, by: 13) {
            var last = shares(summer + day * 86400)
            for minute in 1..<1440 {
                let now = shares(summer + day * 86400 + Double(minute) * 60)
                XCTAssertLessThan(zip(now, last).map { abs($0 - $1) }.max() ?? 0, 0.08, "day \(day) minute \(minute)")
                last = now
            }
        }
    }
}
