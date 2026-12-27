package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import com.noop.core.CoreStudio.objects
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** The one yes or no to the weather of past workouts (`weather.past.*`; core-gaps.md, 6). */
object CorePastWeather {
    /** `consent` (true, false or missing) and the words of the question. */
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "weather.past.read")
    /**
     * Reads the hours a page named (`needs`) from the addresses the core gives, and hands the answers back; the core keeps them. True when an
     * hour is new, so that the page reads itself again. Without the wearer's yes the core names no address.
     */
    suspend fun fetch(context: Context, needs: JSONArray?): Boolean = withContext(Dispatchers.IO) {
        if (needs == null || needs.length() == 0) return@withContext false
        val requests = CoreAsk.now(context, "weather.past.due", args("needs" to needs)).json?.optJSONArray("requests") ?: return@withContext false
        if (requests.length() == 0) return@withContext false
        val bodies = JSONArray()
        for (request in requests.objects()) {
            ensureActive()
            bodies.put(CoreRace.body(request.getString("url")) ?: JSONObject.NULL)
        }
        CoreAsk.now(context, "weather.past.keep", args("requests" to requests, "bodies" to bodies)).json?.optBoolean("new") == true
    }

    /** A no also deletes the hours the core kept. */
    suspend fun set(context: Context, on: Boolean): CoreAnswer = CoreAsk.ask(context, "weather.past.set", args("on" to on))
}
