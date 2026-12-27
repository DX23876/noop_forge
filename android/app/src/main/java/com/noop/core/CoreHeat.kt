package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONArray
import org.json.JSONObject

/** Used to heat or not (`heat.*`; core-endurance.md, 3). */
object CoreHeat {
    /** [weather]: every hour the phone has, `[{lat, lon, ts, conditions}]`, only after the yes of [CorePastWeather]. */
    suspend fun read(context: Context, weather: JSONArray? = null): CoreAnswer = CoreAsk.ask(context, "heat.read", args("weather" to weather))

    /** Whether it was hot; null takes the answer back. */
    suspend fun answer(context: Context, workout: CoreWorkoutKey, hot: Boolean?): CoreAnswer =
        CoreAsk.ask(context, "heat.answer", workout.into(args("hot" to hot)))
    suspend fun advice(context: Context, conditions: JSONObject, lat: Double, lon: Double, usedToHeat: Boolean): CoreAnswer =
        CoreAsk.ask(context, "heat.advice", args("conditions" to conditions, "lat" to lat, "lon" to lon, "usedToHeat" to usedToHeat))
}
