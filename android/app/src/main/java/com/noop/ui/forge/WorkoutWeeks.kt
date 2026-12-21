package com.noop.ui.forge

import java.time.Instant
import java.time.ZoneId

/**
 * Workouts in each of four seven-day groups ending today, oldest first: the groups start at the local midnight of
 * 27, 20, 13 and 6 days ago, the same boundaries iOS's `WorkoutWeeks` counts and labels with. A start before the
 * oldest midnight (the first two of the 30 days) or after [nowSec] is in no group. Twin of Swift `WorkoutWeeks`.
 */
internal fun workoutWeekCounts(startTs: List<Long>, nowSec: Long, zone: ZoneId = ZoneId.systemDefault()): List<Double> {
    val today = Instant.ofEpochSecond(nowSec).atZone(zone).toLocalDate()
    val starts = listOf(-27L, -20L, -13L, -6L).map { today.plusDays(it).atStartOfDay(zone).toEpochSecond() }
    val totals = DoubleArray(starts.size)
    for (ts in startTs) {
        if (ts > nowSec) continue
        val index = starts.indexOfLast { it <= ts }
        if (index >= 0) totals[index] += 1.0
    }
    return totals.toList()
}
