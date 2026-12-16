import Foundation
import StrandAnalytics
import WhoopStore

/// A watch day's movement for Effort's fill (`SparseHeartRateFill`), read from the five-minute energy buckets the
/// Apple Health sync stores (`healthEnergyBucket`, the Apple Watch's own rows). Every Effort path of a day calls
/// it for the device that owns the day, so they all fill the same day the same way.
public enum WatchEffortActivity {
    /// nil when the fill is off or `owner` is not a health-platform device (a strap or ring day scores as before);
    /// otherwise the watch's movement in `[from, to)`, which may be empty (Health Connect stores none yet, so
    /// there the fill only bridges the short gaps between readings).
    public static func read(store: WhoopStore, owner: String, from: Int, to: Int) async
        -> [SparseHeartRateFill.Activity]? {
        guard SparseHeartRateFill.isEnabled, HealthPlatformDevice.isHealthPlatform(owner) else { return nil }
        guard owner == HealthPlatformDevice.appleWatch else { return [] }
        let rows = (try? await store.healthEnergyBuckets(deviceId: MetricResolver.appleHealthSource,
                                                         from: from - HealthEnergyBucketRow.durationSeconds,
                                                         to: to)) ?? []
        return rows.filter { $0.sourceKind == .appleWatch }.map {
            SparseHeartRateFill.Activity(start: $0.bucketStart, seconds: HealthEnergyBucketRow.durationSeconds,
                                         activeKcal: $0.activeKcal, steps: $0.steps)
        }
    }
}
