package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/** The map of all ways, private places and every line that leaves the app (`ways.*`; core-endurance.md, 2). */
object CoreWays {
    /** Up to date after [CoreRouteRefresh]. [detailM] is coarser when zoomed out; [forSharing] hides what nobody else may see. */
    suspend fun map(context: Context, families: List<String>? = null, year: Int? = null, detailM: Double? = null, forSharing: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "ways.map", args("families" to families, "year" to year, "detailM" to detailM, "forSharing" to forSharing))
    suspend fun places(context: Context): CoreAnswer = CoreAsk.ask(context, "ways.places")
    suspend fun savePlace(context: Context, name: String, lat: Double, lon: Double, radiusM: Double, id: String? = null): CoreAnswer =
        CoreAsk.ask(context, "ways.savePlace", args("id" to id, "name" to name, "lat" to lat, "lon" to lon, "radiusM" to radiusM))
    suspend fun deletePlace(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "ways.deletePlace", args("id" to id))

    /** What of a line may be shown to others: none, one or several parts. */
    suspend fun shareLine(context: Context, polyline: String, showEnds: Boolean? = null, toleranceM: Double? = null): CoreAnswer =
        CoreAsk.ask(context, "ways.shareLine", args("polyline" to polyline, "showEnds" to showEnds, "toleranceM" to toleranceM))
}
