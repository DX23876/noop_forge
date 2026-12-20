package com.noop.ui

/**
 * Day-scale buckets for the band's own `sleep_state` track (0 wake / 1 still / 2 asleep / 3 up, #175).
 *
 * The codes are categories, not a scale, so a bucket must never show their arithmetic mean: half wake (0)
 * and half up (3) averages 1.5, which the readout rounds to "asleep" though the strap reported no sleep in
 * that bucket. Each bucket shows the state the strap reported MOST often in it instead, so every point is
 * an observed state. A tie goes to the state reported last, the one the bucket ended in. Zoomed in, the
 * day chart reads raw rows and never comes here. Display only. Twin of Swift `BandSleepStateBuckets.dominant`.
 *
 * @return one (bucket start, state) per non-empty bucket (start = floor(ts / bucket) * bucket), ascending.
 */
internal fun dominantBandStateBuckets(samples: List<Pair<Long, Int>>, bucketSeconds: Long): List<Pair<Long, Int>> {
    val bucket = bucketSeconds.coerceAtLeast(1L)
    // bucket start -> state -> (count, last ts)
    val tally = HashMap<Long, HashMap<Int, Pair<Int, Long>>>()
    for ((ts, state) in samples) {
        val byState = tally.getOrPut((ts / bucket) * bucket) { HashMap() }
        val seen = byState[state] ?: (0 to Long.MIN_VALUE)
        byState[state] = (seen.first + 1) to maxOf(seen.second, ts)
    }
    return tally.keys.sorted().map { key ->
        val best = tally.getValue(key).entries.maxWith(
            compareBy<Map.Entry<Int, Pair<Int, Long>>>({ it.value.first }, { it.value.second }, { it.key }))
        key to best.key
    }
}
