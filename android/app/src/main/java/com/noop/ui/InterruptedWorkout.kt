package com.noop.ui

import com.noop.analytics.WorkoutSport
import com.noop.core.StrapWorkoutClock
import com.noop.data.HrSample
import com.noop.location.GpsSession
import com.noop.location.WorkoutTrail

/**
 * A workout that was still running when the phone ended the app, put together from its two records: the core's journal ([pulse]) and the
 * phone's own trail ([trail]). Either may be missing.
 *
 * Analysis migration required: no.
 */
internal class InterruptedWorkout(pulse: ActiveWorkoutStore.Snapshot?, trail: WorkoutTrail.Kept?) {
    /** Only the trail of the same workout. */
    val trail = trail?.takeIf { pulse == null || it.startMs == pulse.startMs }
    val startMs: Long? = pulse?.startMs ?: trail?.startMs
    val sport: String = pulse?.sportName ?: trail?.sport.orEmpty()
    val hasRoute: Boolean = this.trail?.hasRoute == true
    val samples: List<HrSample> = pulse?.samples.orEmpty()
    val avgHr: Int = pulse?.avgHr ?: 0
    val peakHr: Int = pulse?.peakHr ?: 0
    val liveStrain: Double = pulse?.liveStrain ?: 0.0
    val pausedAtMs: Long? = pulse?.pausedAtMs
    val pausedDurationMs: Long = pulse?.pausedDurationMs ?: 0L

    /**
     * The last moment the records know of. A workout with a way stands paused from here on until the wearer decides, so the time without the
     * app counts neither as training nor against the pace.
     */
    val lastKnownMs: Long? = startMs?.let { start ->
        pausedAtMs ?: maxOf(start, this.trail?.points?.lastOrNull()?.tMs ?: 0L, samples.lastOrNull()?.let { it.ts * 1_000 } ?: 0L)
    }

    /**
     * The workout as it runs again, or null when no record holds one. One with a way takes its place in [GpsSession] and stands paused at
     * [lastKnownMs] until the wearer decides; [keep] goes on writing it. Without a way it goes on by itself, or stays paused if it was.
     */
    fun runningAgain(targetZone: Int?, keep: WorkoutTrail): AppViewModel.ActiveWorkout? {
        val startMs = startMs ?: return null
        val way = trail?.takeIf { hasRoute }
        val pausedAtMs = if (way != null) lastKnownMs else pausedAtMs
        if (way != null && pausedAtMs != null) GpsSession.restore(way, pausedAtMs, pausedDurationMs, keep)
        val route = GpsSession.state.value.takeIf { way != null }
        return AppViewModel.ActiveWorkout(
            startMs = startMs, sport = WorkoutSport.all.firstOrNull { it.name == sport } ?: WorkoutSport.default, gpsEnabled = way != null,
            samples = samples, avgHr = avgHr, peakHr = peakHr, liveStrain = liveStrain,
            track = route?.track.orEmpty(), distanceM = route?.distanceM ?: 0.0, paceSecPerKm = route?.paceSecPerKm,
            pausedAtMs = pausedAtMs, pausedDurationMs = pausedDurationMs, targetZone = targetZone,
            guidance = trail?.guidance, interruptedAtMs = pausedAtMs.takeIf { way != null },
        )
    }
}

/** When this workout ends if it is ended at [atMs]: what is saved of an interrupted one ends where its records do, not when it was found again. */
internal fun AppViewModel.ActiveWorkout.endsAt(atMs: Long): Long = interruptedAtMs ?: atMs

/** Its time as the strap's double tap reads it. */
internal val AppViewModel.ActiveWorkout.strapClock: StrapWorkoutClock
    get() = StrapWorkoutClock(startMs, pausedAtMs, autoPaused, pausedDurationMs)
