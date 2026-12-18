import Foundation
import WhoopStore

/// The logical day: the calendar date of `now` minus the rollover hour, so the small hours after midnight still
/// read as the day before (#144). The ONE definition of the app's day boundary, for the Apple apps (through
/// `Repository.logicalDayKey`) and the Android core alike. Every "which day is it" and "which day does this
/// moment belong to" goes through here with the clock passed in: Today, food, water and the cycle page.
public enum LogicalDay {
    /// The hour the LOGICAL day rolls (04:00 local). Between midnight and this hour, "Today" stays put.
    public static let rolloverHour = 4

    public static func date(_ now: Date, rolloverHour: Int = rolloverHour) -> Date {
        now.addingTimeInterval(-Double(rolloverHour) * 3_600)
    }

    /// `yyyy-MM-dd` key for the logical day of `now`. Also the day a logged moment belongs to: a drink at 01:30
    /// counts to the evening before, one at 04:30 to the new day.
    public static func key(_ now: Date, rolloverHour: Int = rolloverHour) -> String {
        StoreReader.localDayKey(date(now, rolloverHour: rolloverHour))
    }

    /// The moment with `time`'s clock time that belongs to the logical day `day`: a clock time before the rollover
    /// lies on the calendar date after `day`. A time picked or copied onto a day stays on that day this way, where
    /// "01:00 on the 3rd" would otherwise belong to the 2nd. Nil for a key that is not a day.
    public static func moment(onDay day: String, timeOf time: Date, calendar: Calendar = .current,
                              rolloverHour: Int = rolloverHour) -> Date? {
        let parts = DayKeyNumbers.of(day)
        guard parts.count == 3 else { return nil }
        let clock = calendar.dateComponents([.hour, .minute, .second], from: time)
        let hour = clock.hour ?? 12
        guard let base = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let date = hour < rolloverHour ? calendar.date(byAdding: .day, value: 1, to: base) : base else { return nil }
        return calendar.date(bySettingHour: hour, minute: clock.minute ?? 0, second: clock.second ?? 0, of: date)
    }
}
