package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/** "What if": the body age with other values (`ageSliders.*`; core-everyday.md, 3). Plays through and stores nothing. */
object CoreAgeSliders {
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "ageSliders.read")

    /** [values] holds the moved sliders only, by component. */
    suspend fun outcome(context: Context, values: Map<String, Double>): CoreAnswer = CoreAsk.ask(context, "ageSliders.outcome", args("values" to values))
    suspend fun way(context: Context, wished: Double, using: List<String>? = null): CoreAnswer =
        CoreAsk.ask(context, "ageSliders.way", args("wished" to wished, "using" to using))
}
