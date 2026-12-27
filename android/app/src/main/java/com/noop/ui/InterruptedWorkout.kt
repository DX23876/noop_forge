package com.noop.ui

import com.noop.data.HrSample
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

    companion object {
        /** The readings kept so far, then the ones since. The second in both is the kept one's. */
        fun joined(kept: List<HrSample>, since: List<HrSample>): List<HrSample> {
            val last = kept.lastOrNull()?.ts ?: return since
            return kept + since.filter { it.ts > last }
        }
    }
}
