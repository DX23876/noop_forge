import Foundation
import WhoopStore

// Analysis migration required: no.

/// What the store knows about the time a chart covers, for `ChartGapRule`: when the strap lay off the wrist, when its
/// battery was empty and how far it has handed its data over.
public enum ChartGapRead {
    /// At or below this the strap is about to stop measuring.
    static let emptyPercent = 3.0

    public static func facts(reader: StoreReader, from: Int, to: Int, hasSource: Bool = true) async -> ChartGapFacts {
        guard to > from else { return .none }
        let off = await EnergyModelRefresh.offWristIntervals(reader: reader, from: from, to: to)
            .filter { $0.end > $0.start }.map { $0.start..<$0.end }
        let device = reader.activeDeviceId
        let battery = (try? await reader.store.batterySamples(deviceId: device, from: from - 86_400, to: to, limit: 20_000)) ?? []
        let times = try? await reader.store.latestStrapTimes(deviceId: device)
        return ChartGapFacts(offWrist: off, emptyBattery: emptySpans(battery.map { ($0.ts, $0.soc) }, until: to),
                             arrivedUntil: [times?.history, times?.live].compactMap { $0 }.max(), hasSource: hasSource)
    }

    /// From a reading at the bottom of the battery to the next reading of any level, or to the end.
    static func emptySpans(_ samples: [(ts: Int, percent: Double?)], until end: Int) -> [Range<Int>] {
        let known = samples.compactMap { s in s.percent.map { (ts: s.ts, percent: $0) } }.sorted { $0.ts < $1.ts }
        return known.indices.compactMap { i in
            guard known[i].percent <= emptyPercent else { return nil }
            let next = i + 1 < known.count ? known[i + 1].ts : end
            return next > known[i].ts ? known[i].ts..<next : nil
        }
    }
}
