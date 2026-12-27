package com.noop.ui

import android.content.Context

/**
 * Per-event toggles for NOOP's IN-SESSION strap-haptic cues (#1115) — the cues that fire while you're
 * actively using a feature (Breathing pacer, Interval timer, Live Session coach cues, workout start/end,
 * biofeedback/resonance).
 *
 * Each cue defaults on within Wrist alerts. Its saved choice is independent of the master,
 * quiet hours and wear checks applied when the cue is delivered.
 *
 * Target-zone coaching has a separate Android preference.
 */
object HapticPrefs {
    private const val NAME = "noop_haptics_prefs"
    private fun p(ctx: Context) = ctx.getSharedPreferences(NAME, Context.MODE_PRIVATE)

    // In-session cue keys. BREATHING also covers the resonance / biofeedback session cues (on Android those
    // run through the Breathe path). Double-tap is NOT here: it's already opt-in via its DoubleTapAction
    // picker (a second gate would silently kill a configured action).
    const val BREATHING = "haptics.breathing"
    const val INTERVALS = "haptics.intervals"
    const val LIVE_SESSION = "haptics.liveSession"
    const val WORKOUT = "haptics.workout"
    const val TARGET_ZONE = "haptics.targetZone"

    /** Saved choice for this cue, even while wrist alerts are disabled. */
    fun enabled(ctx: Context, key: String): Boolean = p(ctx).getBoolean(key, true)

    fun setEnabled(ctx: Context, key: String, value: Boolean) {
        p(ctx).edit().putBoolean(key, value).apply()
    }
}

/**
 * Marked moments on their way into the shared core (`CoreMoments.takeOver`): a double tap is written here first, since
 * the core may be closed at that moment, and leaves once it is stored. Until 2026-12-27 this list was all there was, so
 * the moments marked before then move over the same way.
 */
object MomentsStore {
    private const val KEY = "moments"
    private fun p(ctx: Context) = ctx.getSharedPreferences("noop_moments", Context.MODE_PRIVATE)

    /** Epoch milliseconds, oldest first. */
    fun all(ctx: Context): List<Long> =
        p(ctx).getString(KEY, "").orEmpty().split(',').mapNotNull { it.toLongOrNull() }

    @Synchronized fun add(ctx: Context, epochMs: Long) {
        p(ctx).edit().putString(KEY, (all(ctx) + epochMs).joinToString(",")).apply()
    }

    /** Takes the stored ones off the list; one marked meanwhile stays. */
    @Synchronized fun remove(ctx: Context, stored: List<Long>) {
        p(ctx).edit().putString(KEY, (all(ctx) - stored.toSet()).joinToString(",")).apply()
    }
}
