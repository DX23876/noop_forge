package com.noop.ui.forge

import android.content.Context

/**
 * The hours of past workouts this phone fetched from Open-Meteo and keeps. Package W3 fills it: fetching, keeping, handing them to
 * `CoreHeat.read`, always after the yes of `CorePastWeather`.
 */
internal object PastWeatherHours {
    /** After a no nothing fetched stays on the phone ([PastWeatherConsent]). */
    @Suppress("UNUSED_PARAMETER")
    fun deleteAll(context: Context) {}
}
