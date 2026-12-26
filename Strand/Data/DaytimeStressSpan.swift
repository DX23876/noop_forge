import Foundation
import StrandAnalytics
import StrandCore

/// The hourly stress of a span that may reach over midnight, one local day after the other, with the inputs of every other
/// stress readout (`DaytimeStressDay`), always against the calm pulse of the wearer's last thirty days, whatever lens the
/// stress page is set to. A day without that baseline yet has no stress here. Shared by both phones for the energy battery.
///
/// A day that is over is kept: after midnight every read would otherwise fold thirty days of history twice, because
/// `StressLensCache` holds the lens of one day only.
@MainActor
enum DaytimeStressSpan {
    private static var finished: (key: String, day: EnergyBatteryRead.Stress)?

    static func hours(source: some DaytimeStressSource, from: Int, to: Int, calendar: Calendar) async -> EnergyBatteryRead.Stress {
        var out = EnergyBatteryRead.Stress(calmPulse: nil, hours: [])
        var day = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(from)))
        while Int(day.timeIntervalSince1970) <= to {
            let next = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: day.addingTimeInterval(7_200)) ?? day.addingTimeInterval(90_000))
            let end = Int(next.timeIntervalSince1970) - 1, isOver = end < to
            let key = isOver ? "\(source.stressSourceId)|\(Int(day.timeIntervalSince1970))|\(calendar.timeZone.identifier)|"
                + (await source.hrFingerprintUnion(from: Int(day.timeIntervalSince1970), to: end)) : ""
            if isOver, let kept = finished, kept.key == key {
                out.add(kept.day)
            } else {
                let now = Date(timeIntervalSince1970: TimeInterval(min(end, to)))
                var one = EnergyBatteryRead.Stress(calmPulse: nil, hours: [])
                if let i = await DaytimeStressDay.inputs(source: source, now: now, calendar: calendar, personalBaseline: true),
                   case .baselineRelative(let calm, _) = i.mode {
                    one.calmPulse = calm.baseline
                    one.hours = DaytimeStress.analyze(hr: i.hr, rr: i.rr, gravity: i.gravity, tzOffsetSeconds: i.tzOffsetSeconds, mode: i.mode,
                                                  includeTimeline: true, movement: i.movement).hours
                }
                if isOver { finished = (key, one) }
                out.add(one)
            }
            day = next
        }
        out.hours.removeAll { $0.startTs + 3_600 <= from || $0.startTs > to }
        return out
    }
}
