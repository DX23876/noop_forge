import Foundation
import StrandAnalytics
import WhoopStore

/// The sleep window read from the store (`SleepWindow`): the main nights of the last two weeks and a little more,
/// resolved as of `now`, with the alarm's wake time and the sleep need as the fallback the caller knows. One read for
/// both phones (Apple: `Repository.sleepWindow`, Android: the core op `sleep.window`).
public enum SleepWindowRead {
    public static func current(reader: StoreReader, now: Int = Int(Date().timeIntervalSince1970),
                               alarmWakeMinute: Int? = nil, sleepNeedMinutes: Int? = nil,
                               calendar: Calendar = .current) async -> SleepWindow {
        let from = now - (UsualSleepWindow.nightsConsidered + 2) * 86_400
        let nights = await EnergyModelRefresh.sleepIntervals(reader: reader, from: from, to: now)
        return SleepWindow.resolve(nights: nights, now: now, alarmWakeMinute: alarmWakeMinute,
                                   sleepNeedMinutes: sleepNeedMinutes, calendar: calendar)
    }
}
