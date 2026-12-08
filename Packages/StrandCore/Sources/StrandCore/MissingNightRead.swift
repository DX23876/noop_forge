import Foundation
import StrandAnalytics
import WhoopStore

/// Whether last night is missing, read from the store (`MissingNightRule`, messages page plan B1): the sleep blocks of
/// the last two weeks and the usual wake time of the one sleep window. One read for both phones (Apple:
/// `AppModel.checkMissingNight`, Android: the core op `messages.nightCheck`).
public enum MissingNightRead {
    public static func check(reader: StoreReader, now: Int = Int(Date().timeIntervalSince1970),
                             wakeMinute: Int, calendar: Calendar = .current) async -> MissingNightRule.Finding? {
        let nights = await EnergyModelRefresh.sleepIntervals(reader: reader, from: now - MissingNightRule.lookback - 86_400,
                                                             to: now)
        return MissingNightRule.evaluate(nights: nights, now: now, wakeMinute: wakeMinute, calendar: calendar)
    }
}
