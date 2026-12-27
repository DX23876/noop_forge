package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/**
 * A picture of a workout (`share.workout.*`; core-sharing-and-voice.md, 1). Ask [place] before every picture; a line for others
 * comes only from [picture], [CoreWays.shareLine] or [CoreWays.map] with `forSharing`.
 */
object CoreShare {
    /** Whether to ask if a spot is private: for one workout, for [polyline], or for the map of all ways. */
    suspend fun place(context: Context, workout: CoreWorkoutKey? = null, polyline: String? = null, map: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "share.workout.place", args("polyline" to polyline, "map" to map.takeIf { it }).also { workout?.into(it) })
    suspend fun notPrivate(context: Context, lat: Double, lon: Double): CoreAnswer = CoreAsk.ask(context, "share.workout.notPrivate", args("lat" to lat, "lon" to lon))

    /** [distance] is `drawn` or `whole`. */
    suspend fun picture(context: Context, workout: CoreWorkoutKey, fields: List<String>? = null, distance: String? = null, showEnds: Boolean? = null,
                        toleranceM: Double? = null): CoreAnswer =
        CoreAsk.ask(context, "share.workout.picture", workout.into(args("fields" to fields, "distance" to distance, "showEnds" to showEnds, "toleranceM" to toleranceM)))
}
