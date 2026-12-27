package com.noop.ui

import java.util.Locale

/** A vital sign's figure as every page prints it (iOS `VitalNumber`). */
internal object VitalNumber {
    /** Breaths a minute with one decimal: Sleep rounded to 15 the night Today and Health called 14.5. */
    fun breathing(perMinute: Double): String = String.format(Locale.getDefault(), "%.1f", perMinute)
}
