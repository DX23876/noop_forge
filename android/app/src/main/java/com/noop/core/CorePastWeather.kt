package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/** The one yes or no to the weather of past workouts (`weather.past.*`; core-gaps.md, 6). */
object CorePastWeather {
    /** `consent` (true, false or missing) and the words of the question. */
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "weather.past.read")
    suspend fun set(context: Context, on: Boolean): CoreAnswer = CoreAsk.ask(context, "weather.past.set", args("on" to on))
}
