import Foundation
import StrandAnalytics
import WhoopStore

/// A watch day's movement, read from the five-minute energy buckets the Apple Health sync stores
/// (`healthEnergyBucket`, the Apple Watch's own rows). Read for the device that owns the day, so every reader of a
/// day sees the same movement: Effort's fill (`WatchEffortActivity`) and the hour-by-hour stress motion gate.
public enum WatchMovement {
    /// nil when `owner` is not a health-platform device (a strap or ring day keeps its own motion); otherwise the
    /// watch's movement in `[from, to)`, which may be empty (Health Connect stores none yet).
    public static func read(store: WhoopStore, owner: String, from: Int, to: Int) async
        -> [SparseHeartRateFill.Activity]? {
        guard HealthPlatformDevice.isHealthPlatform(owner) else { return nil }
        guard owner == HealthPlatformDevice.appleWatch else { return [] }
        let rows = (try? await store.healthEnergyBuckets(deviceId: MetricResolver.appleHealthSource,
                                                         from: from - HealthEnergyBucketRow.durationSeconds,
                                                         to: to)) ?? []
        return rows.filter { $0.sourceKind == .appleWatch && $0.bucketStart < to }.map {
            SparseHeartRateFill.Activity(start: $0.bucketStart, seconds: HealthEnergyBucketRow.durationSeconds,
                                         activeKcal: $0.activeKcal, steps: $0.steps)
        }
    }
}

extension WatchMovement {
    /// The movement the hour-by-hour stress reads for a watch day: only where the watch's movement is stored
    /// (the Apple Watch). Without it walking hours could not be told from tense ones, so a Health Connect watch
    /// stays without hourly stress (nil, the strap rule, which its sparse readings never meet).
    public static func forStress(store: WhoopStore, owner: String, from: Int, to: Int) async
        -> [SparseHeartRateFill.Activity]? {
        guard owner == HealthPlatformDevice.appleWatch else { return nil }
        return await read(store: store, owner: owner, from: from, to: to)
    }
}

/// A watch day's movement for Effort's fill (`SparseHeartRateFill`). Every Effort path of a day calls it for the
/// device that owns the day, so they all fill the same day the same way.
public enum WatchEffortActivity {
    /// nil when the fill is off or `owner` is not a health-platform device (a strap or ring day scores as before).
    public static func read(store: WhoopStore, owner: String, from: Int, to: Int) async
        -> [SparseHeartRateFill.Activity]? {
        guard SparseHeartRateFill.isEnabled else { return nil }
        return await WatchMovement.read(store: store, owner: owner, from: from, to: to)
    }
}
