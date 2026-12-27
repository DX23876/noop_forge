import XCTest
@testable import StrandAnalytics

/// One wake schedule out of two: no alarm that is on may move or fall silent.
final class SharedWakeTimesTests: XCTestCase {

    private func stored(phone: Int = 420, phoneOver: [Int: Int] = [:], phoneOn: Bool = false, phoneSet: Bool = false,
                        phoneDays: Set<Int> = [], strap: Int = 420, strapOver: [Int: Int] = [:], strapOn: Bool = false,
                        strapSet: Bool = false, strapDays: Set<Int> = [], follows: Bool = false,
                        buzz: Bool = false) -> SharedWakeTimes.Stored {
        .init(phone: .init(minutes: phone, overrides: phoneOver), phoneOn: phoneOn, phoneSet: phoneSet, phoneDays: phoneDays,
              strap: .init(minutes: strap, overrides: strapOver), strapOn: strapOn, strapSet: strapSet, strapDays: strapDays,
              strapFollowsPhone: follows, buzzWithPhone: buzz)
    }

    /// The minutes the strap buzzes at on each weekday, from both ways it can be asked to.
    private func strapBuzzes(_ s: SharedWakeTimes.Stored) -> [Int: Set<Int>] {
        var out: [Int: Set<Int>] = [:]
        for day in 1...7 {
            if s.strapOn, !s.strapFollowsPhone, s.strapDays.isEmpty || s.strapDays.contains(day) {
                out[day, default: []].insert(s.strap.minute(on: day))
            }
            if s.buzzWithPhone, s.phoneDays.isEmpty || s.phoneDays.contains(day) {
                out[day, default: []].insert(s.phone.minute(on: day))
            }
        }
        return out
    }

    private func phoneRings(_ s: SharedWakeTimes.Stored) -> [Int: Int] {
        guard s.phoneOn else { return [:] }
        return Dictionary(uniqueKeysWithValues: (1...7).filter { s.phoneDays.isEmpty || s.phoneDays.contains($0) }
            .map { ($0, s.phone.minute(on: $0)) })
    }

    func testNoAlarmThatIsOnMovesOrFallsSilent() {
        let sets: [Set<Int>] = [[], [2, 3, 4, 5, 6], [1, 7]]
        for phoneOn in [false, true] { for strapOn in [false, true] { for buzz in [false, true] { for follows in [false, true] {
            for (phone, strap) in [(420, 420), (390, 405)] { for over in [[:], [7: 540]] as [[Int: Int]] {
                for phoneDays in sets { for strapDays in sets { for touched in [false, true] {
                    let before = stored(phone: phone, phoneOver: over, phoneOn: phoneOn, phoneSet: touched, phoneDays: phoneDays,
                                        strap: strap, strapOn: strapOn, strapSet: touched, strapDays: strapDays,
                                        follows: follows, buzz: buzz)
                    let after = SharedWakeTimes.joined(before).alarms
                    XCTAssertEqual(phoneRings(before), phoneRings(after), "\(before)")
                    XCTAssertEqual(strapBuzzes(before), strapBuzzes(after), "\(before)")
                    XCTAssertEqual(before.strapOn && before.strapFollowsPhone, after.strapOn && after.strapFollowsPhone)
                    // Joining what is joined changes nothing.
                    let again = SharedWakeTimes.joined(after)
                    XCTAssertEqual(again.alarms, after)
                } } }
            } }
        } } } }
    }

    func testTheAlarmThatIsOnNamesTheTime() {
        let strapOnly = SharedWakeTimes.joined(stored(phone: 420, phoneSet: true, strap: 375, strapOver: [7: 540], strapOn: true))
        XCTAssertEqual(strapOnly.alarms.phone, .init(minutes: 375, overrides: [7: 540]))
        XCTAssertFalse(strapOnly.strapKeepsOwn)
        let phoneOnly = SharedWakeTimes.joined(stored(phone: 390, phoneOn: true, strap: 375, strapSet: true))
        XCTAssertEqual(phoneOnly.alarms.strap.minutes, 390)
    }

    func testWithNoAlarmOnTheTimeThatWasSetCounts() {
        XCTAssertEqual(SharedWakeTimes.joined(stored(phone: 420, strap: 375, strapSet: true)).alarms.phone.minutes, 375)
        XCTAssertEqual(SharedWakeTimes.joined(stored(phone: 390, phoneSet: true, strap: 375, strapSet: true)).alarms.strap.minutes, 390)
    }

    func testTwoAlarmsOnWithDifferentTimesStayTwo() {
        let both = stored(phone: 390, phoneOn: true, strap: 375, strapOn: true)
        let result = SharedWakeTimes.joined(both)
        XCTAssertTrue(result.strapKeepsOwn)
        XCTAssertEqual(result.alarms, both)
    }

    func testTheOlderBuzzBecomesTheStrapAlarm() {
        let result = SharedWakeTimes.joined(stored(phone: 390, phoneOn: true, phoneDays: [2, 3], strap: 420, buzz: true)).alarms
        XCTAssertTrue(result.strapOn)
        XCTAssertFalse(result.buzzWithPhone)
        XCTAssertEqual(result.strapDays, [2, 3])
        XCTAssertEqual(result.strap.minutes, 390)
    }
}
