import Foundation
import StrandCore
import WhoopStore

/// `today.header`: the usual ranges and the sentence of Today's header (`TodayHeaderText`), over the days and the
/// Rest series Today's rings are read from (`CoreTodaySnapshot`). The host hands in the newest night as its Last night
/// card shows it and asks only when the wearer's header needs it. Writes nothing.
enum CoreTodayHeader {
    static func run(_ args: [String: Any], reader: StoreReader, now: Date = Date()) async -> String {
        let today = LogicalDay.key(now)
        func day(_ seconds: Double) -> String { StoreReader.localDayKey(now.addingTimeInterval(seconds)) }
        let to = day(86_400)
        let days = await CoreRead.dailyRows(from: day(-Double(CoreTodaySnapshot.windowDays) * 86_400), to: to, reader: reader)
        let rest = await reader.exploreSeries(key: "sleep_performance", source: MetricResolver.whoopSource,
                                              from: day(-Double(CoreTodaySnapshot.restSeriesDays) * 86_400), to: to,
                                              dailyRows: days, suppressedSleepWakeDays: [])
        return CoreRead.json(TodayHeaderText.read(asleepMinutes: (args["asleepMin"] as? NSNumber)?.intValue,
                                                  wakeDay: args["wakeDay"] as? String,
                                                  charge: (args["charge"] as? NSNumber)?.doubleValue, days: days,
                                                  rest: rest.map { (day: $0.day, value: $0.value) }, today: today))
    }
}
