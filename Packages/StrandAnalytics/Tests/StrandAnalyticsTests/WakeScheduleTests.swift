import XCTest
@testable import StrandAnalytics

final class WakeScheduleTests: XCTestCase {
    private var berlin: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    /// 2026-12-23 is a Wednesday (weekday 4).
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        berlin.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    /// The first moment one of the weekly alarms rings after `now`, as the phone would work it out.
    private func firstRing(_ rings: [WeeklyRing], after now: Date) -> Date? {
        rings.flatMap { ring in
            ring.weekdays.compactMap { weekday in
                berlin.nextDate(after: now, matching: DateComponents(hour: ring.minute / 60, minute: ring.minute % 60,
                                                                     second: 0, weekday: weekday),
                                matchingPolicy: .nextTime)
            }
        }.min()
    }

    // MARK: One time for strap and phone

    /// The phone's alarms ring first exactly when the strap is armed for, over schedules with left-out days, days with
    /// their own time and clocks on both sides of a wake.
    func testThePhoneRingsWhenTheStrapBuzzes() {
        let schedules = [
            WakeSchedule(minutes: 420, weekdays: []),
            WakeSchedule(minutes: 420, weekdays: [2, 3, 4, 5, 6]),
            WakeSchedule(minutes: 420, weekdays: [2, 3, 4, 5, 6], overrides: [4: 210, 7: 600]),
            WakeSchedule(minutes: 0, weekdays: [1], overrides: [1: 1439]),
            WakeSchedule(minutes: 390, weekdays: [], overrides: [1: 540, 7: 540]),
        ]
        for schedule in schedules {
            for hour in stride(from: 0, to: 24 * 8, by: 5) {
                let now = at(23, 0).addingTimeInterval(Double(hour) * 3600 + 17)
                XCTAssertEqual(schedule.next(from: now, calendar: berlin), firstRing(schedule.weekly, after: now),
                               "\(schedule) at \(now)")
            }
        }
    }

    func testADayWithItsOwnTimeAndADayLeftOutCountForBoth() {
        let schedule = WakeSchedule(minutes: 420, weekdays: [2, 3, 4, 5, 6], overrides: [4: 210, 7: 600])
        XCTAssertEqual(schedule.weekly, [WeeklyRing(minute: 210, weekdays: [4]),
                                         WeeklyRing(minute: 420, weekdays: [2, 3, 5, 6])])
        XCTAssertEqual(schedule.next(from: at(22, 21), calendar: berlin), at(23, 3, 30))
        // Friday evening: Saturday has a time of its own but is left out, so Monday is next.
        XCTAssertEqual(schedule.next(from: at(25, 21), calendar: berlin), at(28, 7))
    }

    func testTheMomentItselfIsOver() {
        let schedule = WakeSchedule(minutes: 420, weekdays: [4])
        XCTAssertEqual(schedule.next(from: at(23, 7), calendar: berlin), at(30, 7))
    }

    func testValuesOutOfRangeAreNotTimesOrDays() {
        XCTAssertEqual(WakeSchedule(minutes: 420, weekdays: [0, 8]).weekly, [])
        XCTAssertNil(WakeSchedule(minutes: 420, weekdays: [0, 8]).next(from: at(23, 6), calendar: berlin))
        XCTAssertEqual(WakeSchedule(minutes: 420, weekdays: [], overrides: [0: 60, 4: 1440]).weekly,
                       [WeeklyRing(minute: 420, weekdays: Set(1...7))])
        XCTAssertEqual(WakeSchedule(minutes: -1, weekdays: []).weekly, [])
    }

    // MARK: What the phone holds

    private let week = WakeSchedule(minutes: 420, weekdays: [])

    func testThePhoneHoldsNothingUnlessBothSwitchesAreOn() {
        XCTAssertEqual(PhoneRing.wanted(switchedOn: true, alarmOn: true, followsPhone: false, schedule: week), week.weekly)
        XCTAssertEqual(PhoneRing.wanted(switchedOn: false, alarmOn: true, followsPhone: false, schedule: week), [])
        XCTAssertEqual(PhoneRing.wanted(switchedOn: true, alarmOn: false, followsPhone: false, schedule: week), [])
    }

    /// The wearer's own phone alarm rings already; a second one would ring over it.
    func testNoSecondAlarmWhileTheStrapFollowsThePhone() {
        XCTAssertEqual(PhoneRing.wanted(switchedOn: true, alarmOn: true, followsPhone: true, schedule: week), [])
    }

    /// Arming again after the buzz must not cancel the alarm that is ringing.
    func testAnAlarmThatIsRightIsLeftAlone() {
        let held = [PhoneRing.Held(id: UUID(), ring: WeeklyRing(minute: 420, weekdays: Set(1...7)))]
        XCTAssertTrue(PhoneRing.changes(wanted: week.weekly, held: held).isEmpty)
    }

    func testAChangedTimeCancelsTheOldAlarm() {
        let old = UUID()
        let changes = PhoneRing.changes(wanted: WakeSchedule(minutes: 390, weekdays: []).weekly,
                                        held: [.init(id: old, ring: WeeklyRing(minute: 420, weekdays: Set(1...7)))])
        XCTAssertEqual(changes, .init(cancel: [old], schedule: [WeeklyRing(minute: 390, weekdays: Set(1...7))]))
    }

    func testSwitchingOffCancelsEverything() {
        let ids = [UUID(), UUID()]
        let changes = PhoneRing.changes(wanted: [], held: [.init(id: ids[0], ring: week.weekly[0]), .init(id: ids[1], ring: nil)])
        XCTAssertEqual(changes, .init(cancel: ids, schedule: []))
    }

    func testASecondCopyGoes() {
        let ids = [UUID(), UUID()]
        let changes = PhoneRing.changes(wanted: week.weekly, held: ids.map { .init(id: $0, ring: week.weekly[0]) })
        XCTAssertEqual(changes, .init(cancel: [ids[1]], schedule: []))
    }
}
