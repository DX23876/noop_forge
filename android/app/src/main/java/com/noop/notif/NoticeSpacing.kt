package com.noop.notif

import android.content.Context
import com.noop.core.CoreMath
import com.noop.ui.NoopPrefs
import java.util.TimeZone
import org.json.JSONObject

/**
 * When one of the app's own suggestions comes: some distance from the others and not inside the quiet hours. The rule is
 * the core's (`notices.place`, `NoticePlan`), the one the iPhone's `NoticeDesk` asks; this keeps the times between two
 * questions. What the wearer set to a time and what is urgent is never moved. The identifiers are the iPhone's, since
 * the core reads the kind from them. Blocking; call off the main thread. Analysis migration required: no.
 */
internal object NoticeSpacing {
    private const val PLACED = "noop.notices.placed"
    private val lock = Any()

    /** When [id], wanted for [at] (epoch seconds), comes. [at] itself when the core gives no answer. */
    fun place(context: Context, id: String, at: Long, now: Long = System.currentTimeMillis() / 1000L): Long =
        synchronized(lock) {
            val prefs = NoopPrefs.of(context)
            val args = JSONObject().put("id", id).put("at", at).put("now", now)
                .put("timeZone", TimeZone.getDefault().id).put("placed", placed(context))
            if (NotifPrefs.getBool(context, NotifPrefs.QUIET, false)) {
                WristAlertPolicy.alertWindow(context)?.let { args.put("quietStart", it.first).put("quietEnd", it.second) }
            }
            val answer = CoreMath.call("notices.place", args) ?: return@synchronized at
            answer.optJSONObject("placed")?.let { prefs.edit().putString(PLACED, it.toString()).apply() }
            answer.optLong("at", at)
        }

    /** [id] was taken back before it came: its time is free again. One that came keeps the others at a distance. */
    fun forget(context: Context, id: String, now: Long = System.currentTimeMillis() / 1000L) {
        synchronized(lock) {
            val times = placed(context)
            if (times.optLong(id, 0L) > now) {
                times.remove(id)
                NoopPrefs.of(context).edit().putString(PLACED, times.toString()).apply()
            }
        }
    }

    private fun placed(context: Context): JSONObject =
        NoopPrefs.of(context).getString(PLACED, null)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()
}
