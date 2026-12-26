import Foundation
import StrandAnalytics
import StrandCore

/// The hourly stress of a span that may reach over midnight, one local day after the other, with the inputs and the lens
/// of every other stress readout (`DaytimeStressDay`). Shared by both phones for the energy battery.
///
/// A day that is over is kept: after midnight every read would otherwise fold thirty days of history twice, because
/// `StressLensCache` holds the lens of one day only.
@MainActor
enum DaytimeStressSpan {
    private static var finished: (key: String, hours: [DaytimeStress.HourPoint])?

    static func hours(source: some DaytimeStressSource, from: Int, to: Int, calendar: Calendar, personalBaseline: Bool) async -> [DaytimeStress.HourPoint] {
        var out: [DaytimeStress.HourPoint] = []
        var day = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(from)))
        while Int(day.timeIntervalSince1970) <= to {
            let next = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: day.addingTimeInterval(7_200)) ?? day.addingTimeInterval(90_000))
            let end = Int(next.timeIntervalSince1970) - 1, isOver = end < to
            let key = isOver ? "\(source.stressSourceId)|\(Int(day.timeIntervalSince1970))|\(calendar.timeZone.identifier)|\(personalBaseline)|"
                + (await source.hrFingerprintUnion(from: Int(day.timeIntervalSince1970), to: end)) : ""
            if isOver, let kept = finished, kept.key == key {
                out += kept.hours
            } else {
                let now = Date(timeIntervalSince1970: TimeInterval(min(end, to)))
                var hours: [DaytimeStress.HourPoint] = []
                if let i = await DaytimeStressDay.inputs(source: source, now: now, calendar: calendar, personalBaseline: personalBaseline) {
                    hours = DaytimeStress.analyze(hr: i.hr, rr: i.rr, gravity: i.gravity, tzOffsetSeconds: i.tzOffsetSeconds, mode: i.mode,
                                                  includeTimeline: true, movement: i.movement).hours
                }
                if isOver { finished = (key, hours) }
                out += hours
            }
            day = next
        }
        return out.filter { $0.startTs + 3_600 > from && $0.startTs <= to }
    }
}
