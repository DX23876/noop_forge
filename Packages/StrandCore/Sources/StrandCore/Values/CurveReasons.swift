import Foundation
import StrandAnalytics
import WhoopStore

/// Why a stretch of the day holds no readings, from what the strap itself stored: off the wrist, or not handed over yet.
/// The reasons for `CurveGaps.lay`. Analysis migration required: no.
public enum CurveReasons {
    public static func read(reader: StoreReader, from: Int, to: Int) async -> [CurveGaps.Known] {
        var out = await EnergyModelRefresh.offWristIntervals(reader: reader, from: from, to: to)
            .map { CurveGaps.Known(from: max(from, $0.start), to: min(to, $0.end), why: .notWorn) }.filter { $0.to > $0.from }
        // Motion only ever comes from the strap's stored history, oldest first, so its newest moment says how far the history has arrived.
        // Without any in the window (a watch, a ring, or a strap not read since) nothing is claimed.
        var arrived = 0
        for id in reader.rawPhysiologyReadIds {
            arrived = max(arrived, (try? await reader.store.gravityFingerprint(deviceId: id, from: from, to: to))?.maxTs ?? 0)
        }
        if arrived > from, arrived < to {
            // Known to be off beats not loaded.
            let off = out.filter { $0.to > arrived }.map(\.to).max() ?? arrived
            if off < to { out.append(.init(from: max(arrived, off), to: to, why: .notLoaded)) }
        }
        return out
    }

    /// Hours the stress reading leaves out because the wearer was moving.
    public static func moving(_ hours: [DaytimeStress.HourPoint]) -> [CurveGaps.Known] {
        hours.filter(\.maskedForActivity).map { .init(from: $0.startTs, to: $0.startTs + DaytimeStress.bucketSeconds, why: .moved) }
    }
}
