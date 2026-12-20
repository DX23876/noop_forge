import Foundation

/// Day-scale buckets for the band's own `sleep_state` track (0 wake / 1 still / 2 asleep / 3 up, #175).
///
/// The codes are categories, not a scale, so a bucket must never show their arithmetic mean: half wake (0)
/// and half up (3) averages 1.5, which a readout rounds to "asleep" though the strap reported no sleep in
/// that bucket. Each bucket shows the state the strap reported MOST often in it instead, so every point is
/// an observed state. A tie goes to the state reported last, the one the bucket ended in. Zoomed in, the
/// timeline reads raw rows and never comes here. Display only. Twin of Kotlin `dominantBandStateBuckets`.
public enum BandSleepStateBuckets {
    /// One point per non-empty `bucketSeconds` bucket (start = floor(ts / bucket) * bucket), ascending.
    public static func dominant(_ samples: [(ts: Int, state: Int)], bucketSeconds: Int) -> [(ts: Int, state: Int)] {
        let bucket = max(1, bucketSeconds)
        var tally: [Int: [Int: (count: Int, last: Int)]] = [:]
        for s in samples {
            let key = (s.ts / bucket) * bucket
            let seen = tally[key]?[s.state] ?? (0, Int.min)
            tally[key, default: [:]][s.state] = (seen.count + 1, max(seen.last, s.ts))
        }
        return tally.keys.sorted().map { key in
            let best = tally[key]!.max { a, b in
                (a.value.count, a.value.last, a.key) < (b.value.count, b.value.last, b.key)
            }!
            return (key, best.key)
        }
    }
}
