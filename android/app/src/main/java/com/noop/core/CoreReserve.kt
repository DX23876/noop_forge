package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** What is left in hard intervals, with a power meter (`reserve.*`; core-endurance.md, 4). */
object CoreReserve {
    /** Goes through eight weeks of rides: once when a ride begins, its `reserve` is kept for [live]. */
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "reserve.read")

    /** Once a second. Nothing while no power was measured. */
    suspend fun live(context: Context, reserve: JSONObject, at: Double): CoreAnswer = CoreAsk.ask(context, "reserve.live", args("reserve" to reserve, "at" to at))
    suspend fun ride(context: Context, workout: CoreWorkoutKey): CoreAnswer = CoreAsk.ask(context, "reserve.ride", workout.into(JSONObject()))
}
