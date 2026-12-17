package com.noop.analytics

import com.noop.data.GravitySample
import com.noop.data.HrSample
import kotlin.math.abs
import kotlin.math.sqrt

/*
 * WorkoutDetector.kt — retroactive workout detection from the 1 Hz store.
 *
 * Faithful Kotlin port of StrandAnalytics/WorkoutDetector.swift (verified on macOS),
 * itself ported from server/ingest/app/analysis/exercise.py (+ activity.py, calories.py).
 *
 * A workout is a SUSTAINED window (≥ MIN_EXERCISE_MIN) of elevated HR (above
 * resting + HR_MARGIN_BPM) AND sustained motion (gravity-derived intensity above
 * MOTION_THRESHOLD). Both gates must hold for a sample to count as active.
 *
 * Per detected bout: avg/peak HR, duration, Edwards zone time-%, mean %HRR,
 * strain (StrainScorer), and estimated calories (Keytel 2005 active + revised
 * Harris–Benedict BMR resting, age/sex/weight/height adjusted).
 *
 * All intensity/energy outputs are APPROXIMATE and not medical advice.
 *
 * Types note: [UserProfile], [ExerciseSession] and [ActivityPoint] live in
 * AnalyticsModels.kt (shared value types) and are NOT redefined here. Inputs are
 * the Room entities com.noop.data.HrSample (ts:Long seconds, bpm:Int) and
 * com.noop.data.GravitySample (ts:Long seconds, x/y/z:Double). All `ts`/`start`/`end`
 * are unix SECONDS as Long. The Swift source used Int seconds.
 */
object WorkoutDetector {
    // ---- Constants (exercise.py) ----

    const val motionThreshold: Double = 0.20
    const val motionSmoothS: Double = 10.0

    // ---- Activity series (activity.py) ----

    /**
     * Per-record motion-intensity series: L2 magnitude of the gravity change vs
     * the previous record. First row → 0. Empty input → []. (GravitySample always
     * carries finite x/y/z, so no dropout sentinel is required here.)
     */
    fun activitySeries(gravity: List<GravitySample>): List<ActivityPoint> {
        if (gravity.isEmpty()) return emptyList()
        val rows = gravity.sortedBy { it.ts }
        val series = ArrayList<ActivityPoint>(rows.size)
        var prev: GravitySample? = null
        for ((i, row) in rows.withIndex()) {
            val intensity: Double
            val p = prev
            if (i == 0) {
                intensity = 0.0
            } else if (p != null) {
                val dx = row.x - p.x
                val dy = row.y - p.y
                val dz = row.z - p.z
                intensity = sqrt(dx * dx + dy * dy + dz * dz)
            } else {
                intensity = 0.0
            }
            series.add(ActivityPoint(ts = row.ts, intensity = intensity))
            prev = row
        }
        return series
    }

    // ---- Helpers ----

    /** Values at or above this print as "nil", as the Swift twin does. */
    internal const val PRINTABLE_MAGNITUDE_LIMIT = 1e15

    internal fun round0(v: Double?): String {
        if (v == null || !v.isFinite() || abs(v) >= PRINTABLE_MAGNITUDE_LIMIT) return "nil"
        return (if (v < 0) "-" else "") + Math.round(abs(v)).toString()
    }

    /** Trailing rolling mean (over window_s) of intensities (all finite here). */
    internal fun smoothedIntensity(motion: List<ActivityPoint>, windowS: Double): List<Double> {
        val ts = motion.map { it.ts }
        val raw = motion.map { if (it.intensity.isFinite()) it.intensity else 0.0 }
        val out = ArrayList<Double>(motion.size)
        var lo = 0
        var running = 0.0
        for (i in motion.indices) {
            running += raw[i]
            while ((ts[i] - ts[lo]).toDouble() > windowS) {
                running -= raw[lo]
                lo += 1
            }
            out.add(running / (i - lo + 1).toDouble())
        }
        return out
    }

}

/**
 * HR-based calorie estimation (Keytel 2005 active + revised Harris–Benedict BMR).
 * APPROXIMATE — not laboratory calorimetry, not medical advice.
 *
 * Faithful port of the `Calories` enum that ships inside WorkoutDetector.swift.
 */
object Calories {
    /**
     * Estimate (kcal, kJ) for a workout bout, computed by the shared core (`math.boutCalories`), which weights
     * each sample by the elapsed time to the next one.
     *
     * @param hrSamples the bout's HR samples (any order; sorted by ts here).
     * @param profile weight/height/age/sex for the BMR + active-EE coefficients.
     * @param hrmax effective HRmax (bpm); null → 220.
     * @param restingHR resting HR (bpm); null → 60.
     */
    fun estimateBoutCalories(
        hrSamples: List<HrSample>,
        profile: UserProfile,
        hrmax: Double?,
        restingHR: Double?,
    ): Pair<Double, Double> {
        // The shared core's estimate, as iOS (`math.boutCalories`). The Kotlin copy is gone with the Kotlin scoring
        // (decisions 2026-12-17): without the core a bout has no calories, (0, 0).
        return com.noop.core.CoreMath.boutCalories(hrSamples, profile, hrmax, restingHR) ?: (0.0 to 0.0)
    }
}
