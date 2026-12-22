package com.noop.ui.forge

import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow

/** An instant and the time zone it is read in. */
internal data class LocalMoment(val epochSec: Long, val zone: ZoneId) {
    companion object {
        fun now() = LocalMoment(System.currentTimeMillis() / 1000, ZoneId.systemDefault())
    }
}

/** The local moment now and every minute, so a screen left open follows midnight and a new time zone. */
internal fun localMoments(read: () -> LocalMoment = { LocalMoment.now() }): Flow<LocalMoment> = flow {
    while (true) {
        emit(read())
        delay(60_000)
    }
}

/**
 * Whether a workout belongs to the tile's rolling 30 days. A start after [nowSec] (an import with a wrong date) is in
 * neither the count nor the bars. Twin of Swift `WorkoutWeeks.inLastThirtyDays`.
 */
internal fun inLastThirtyDays(startTs: Long, nowSec: Long): Boolean = nowSec - startTs in 0L..30L * 86_400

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
