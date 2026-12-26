import Foundation
import StrandAnalytics
import WhoopStore

// Analysis migration required: no.

/// What the store knows about the time a chart covers, for `ChartGapRule`: when the strap lay off the wrist and how
/// far it has handed its data over (`CurveReasons`), and when its battery was empty.
public enum ChartGapRead {
    /// At or below this the strap is about to stop measuring.
    static let emptyPercent = 3.0

    public static func facts(reader: StoreReader, from: Int, to: Int, hasSource: Bool = true) async -> ChartGapFacts {
        guard to > from else { return .none }
        let device = reader.activeDeviceId
        let arrived = (try? await reader.store.latestStrapTimes(deviceId: device))?.history
        let known = stillThere(await CurveReasons.read(reader: reader, from: from, to: to), arrivedUntil: arrived)
        let battery = (try? await reader.store.batterySamples(deviceId: device, from: from - 86_400, to: to, limit: 20_000)) ?? []
        return ChartGapFacts(known: known, emptyBattery: emptySpans(battery.map { ($0.ts, $0.soc) }, until: to), hasSource: hasSource)
    }

    /// `CurveReasons` looks at one window only, so the evening of a past day without readings reads there as still on the
    /// strap. Once the strap has handed over anything later, it is not: such a stretch loses its reason.
    static func stillThere(_ known: [CurveGaps.Known], arrivedUntil: Int?) -> [CurveGaps.Known] {
        guard let arrivedUntil else { return known }
        return known.compactMap { k in
            guard k.why == .notLoaded else { return k }
            return arrivedUntil < k.to ? CurveGaps.Known(from: max(k.from, arrivedUntil), to: k.to, why: k.why) : nil
        }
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
