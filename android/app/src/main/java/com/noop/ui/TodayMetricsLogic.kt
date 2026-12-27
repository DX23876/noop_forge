package com.noop.ui

import androidx.annotation.StringRes
import com.noop.R
import com.noop.analytics.ProfileWeightSync
import com.noop.data.AppleDaily
import com.noop.data.WorkoutRow

/** Today footer state cached by the ViewModel across remounts. */
data class TodayFooterState(
    val recentWorkouts: List<WorkoutRow> = emptyList(),
    val whoopDays: Int? = null,
    val whoopWorkouts: Int? = null,
    val appleDays: Int? = null,
    val appleWorkouts: Int? = null,
    val hcDays: Int? = null,
    val hcWorkouts: Int? = null,
)

/** The Today "Last Workouts" contract: cross-source dedup, newest first, at most four. */
internal fun lastWorkoutsFeed(rows: List<WorkoutRow>): List<WorkoutRow> =
    WorkoutEditing.dedupCrossSource(rows)
        .sortedByDescending { it.startTs }
        .take(4)

/** S5: the Key-Metric overflow cap, mirroring TodayView.metricsCollapsedCap (two columns, three rows). */
internal const val METRICS_COLLAPSED_CAP = 6

/** The Weight tile's display string and an honest caption. */
internal enum class WeightCaption(@StringRes val labelRes: Int) {
    LATEST(R.string.today_weight_latest),
    FROM_PROFILE(R.string.today_weight_from_profile),
}

internal data class WeightTileText(val value: String, val caption: WeightCaption?)

/**
 * The newest body weight across the two Apple-side sources (apple-health + health-connect), or null
 * when neither carries one. Days are ISO `yyyy-MM-dd`, which sorts chronologically, so the lexically
 * greatest day with a non-null `weightKg` is the most recent, no date parsing needed. (#107)
 *
 * With "Use weight from Health Connect" ON, [healthConnectOnly] drops the Apple Health rows: the profile
 * then holds the newest Health Connect weight, and a newer Apple Health file must not let the tile name
 * a different weight than the one the analytics use. Both go through [ProfileWeightSync.newest].
 */
internal fun latestWeightKg(
    apple: List<AppleDaily>,
    healthConnect: List<AppleDaily>,
    healthConnectOnly: Boolean = false,
): Double? {
    val rows = if (healthConnectOnly) healthConnect else apple + healthConnect
    return ProfileWeightSync.newest(HealthConnectWeightSync.weightReadings(rows))?.kg
}

/**
 * Steps for [dayKey] from the imported Apple Health / Health Connect daily aggregates, or null when
 * neither source carries a step total for that day. Backs the Today Steps-tile fallback for straps
 * NOOP can't read steps off over Bluetooth, notably the WHOOP 4.0, which DOES count steps (in the
 * official WHOOP app) but doesn't expose them to NOOP, so on a 4.0 the tile shows imported steps
 * rather than "No Data". On-device WHOOP 5/MG steps (DailyMetric.steps) still take precedence at the
 * call site. When both sources report the same day, the larger (most-complete) total wins so we never
 * sum and double-count. Mirrors the macOS TodayView, which already falls back to imported steps. (#150)
 */
internal fun stepsForDay(apple: List<AppleDaily>, healthConnect: List<AppleDaily>, dayKey: String): Int? =
    (apple + healthConnect)
        .filter { it.day == dayKey }
        .mapNotNull { it.steps }
        .maxOrNull()

/**
 * Resolve the Weight tile text: prefer the latest Apple/Health-Connect weight, else fall back to the
 * SI profile weight with a "from profile" caption so the source stays honest. Both are formatted
 * through the shared [UnitFormatter] so the Imperial/Metric toggle reaches this tile too. (#107)
 */
internal fun weightTile(latestWeightKg: Double?, profileWeightKg: Double, system: UnitSystem): WeightTileText =
    if (latestWeightKg != null) {
        WeightTileText(UnitFormatter.massFromKilograms(latestWeightKg, system), WeightCaption.LATEST)
    } else {
        WeightTileText(UnitFormatter.massFromKilograms(profileWeightKg, system), WeightCaption.FROM_PROFILE)
    }
