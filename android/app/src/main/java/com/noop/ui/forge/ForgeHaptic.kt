package com.noop.ui.forge

import android.content.Context
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import com.noop.ui.NoopPrefs

/** How much the app vibrates (iOS `StrandHapticLevel`, the same key and values). Full until something sets it. */
internal enum class ForgeHapticLevel(val raw: String) {
    OFF("off"),
    /** Everything but the ticks of a value being dragged. */
    SUBTLE("subtle"),
    FULL("full");

    /** Whether [haptic] is felt at this level. */
    fun plays(haptic: ForgeHaptic): Boolean = when (this) {
        OFF -> false
        SUBTLE -> haptic != ForgeHaptic.TICK
        FULL -> true
    }

    companion object {
        const val KEY = "haptics.level"

        /** The stored level; missing or unknown is full. */
        fun of(raw: String?): ForgeHapticLevel = entries.firstOrNull { it.raw == raw } ?: FULL

        fun current(context: Context): ForgeHapticLevel =
            of(NoopPrefs.of(context).getString(KEY, null))

        fun set(context: Context, level: ForgeHapticLevel) = NoopPrefs.of(context).edit().putString(KEY, level.raw).apply()
    }
}

/**
 * What a touch means, felt (iOS `StrandHaptic`, the same names). Each word has a platform effect per Android version
 * ([constant]); the system's own touch-feedback setting still applies.
 */
internal enum class ForgeHaptic {
    /** A hold took: something can now be dragged, moved or read off a chart. */
    ENGAGE,
    /** A dragged value passed one step; the only one that repeats quickly. */
    TICK,
    /** The end of a range: it goes no further. */
    EDGE,
    /** A choice or page changed: a chip, a tab, a day. */
    SELECTION,
    /** A primary action went through (a workout saved, an interval finished). */
    COMMIT,
    /** A milestone reached. */
    SUCCESS,
    /** Not allowed or not valid. */
    WARNING;

    /** The effect on Android [api]: the newest that fits, else an older one that every phone has. */
    fun constant(api: Int): Int = when (this) {
        ENGAGE -> if (api >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) HapticFeedbackConstants.DRAG_START else HapticFeedbackConstants.LONG_PRESS
        TICK -> if (api >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK
        EDGE -> if (api >= Build.VERSION_CODES.R) HapticFeedbackConstants.GESTURE_END else HapticFeedbackConstants.VIRTUAL_KEY
        SELECTION -> if (api >= Build.VERSION_CODES.O_MR1) HapticFeedbackConstants.TEXT_HANDLE_MOVE else HapticFeedbackConstants.CLOCK_TICK
        COMMIT -> HapticFeedbackConstants.CONTEXT_CLICK
        SUCCESS -> if (api >= Build.VERSION_CODES.R) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS
        WARNING -> if (api >= Build.VERSION_CODES.R) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
    }

    /** Whether the wearer's level lets this through, for the few cues that drive the vibrator themselves. */
    fun isFelt(context: Context): Boolean = ForgeHapticLevel.current(context).plays(this)

    /** Fires on [view] now, if the wearer's level lets it through. */
    fun play(view: View) {
        if (isFelt(view.context)) view.performHapticFeedback(constant(Build.VERSION.SDK_INT))
    }
}
