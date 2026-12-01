package com.noop.core

import android.content.Context
import com.noop.ui.NoopPrefs
import org.json.JSONObject

/**
 * Fork (DX23876), Training Load plan Q35, Q36, Q40, Q78: the running times and the fitness test through the core
 * (`CoreFitness` there). The test rule, the result and every word come from the core; this keeps the stored list
 * under the iPhone's key (`fitness.fieldTests`) and parses what the screens show.
 */
object CoreFitness {
    const val KEY = "fitness.fieldTests"
    /** The test kinds as the core names them (`FitnessFieldTests.Kind`). */
    const val WALK_MILE = "walkMile"
    const val COOPER_12 = "cooper12"

    data class Progress(val state: String, val vo2max: Double?, val line: String)
    data class Texts(val title: String, val walkName: String, val runName: String, val walkHow: String,
                     val runHow: String, val strapNeeded: String, val start: String, val warning: String,
                     val paused: String)

    /** The stored list, for the core calls that read the measured VO2max. */
    fun stored(context: Context): String? = NoopPrefs.of(context).getString(KEY, null)

    /** One tick of a test workout (`fitness.progress`). */
    fun progress(kind: String, elapsedSeconds: Double, meters: Double, pulse: Int?, weightKg: Double, age: Int,
                 male: Boolean): Progress? {
        if (!SwiftCore.available) return null
        val args = JSONObject().put("kind", kind).put("elapsedSeconds", elapsedSeconds).put("meters", meters)
            .put("weightKg", weightKg).put("age", age).put("male", male).apply { if (pulse != null) put("pulse", pulse) }
        val o = SwiftCore.call("fitness.progress", args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() }
            ?: return null
        return Progress(o.optString("state"), if (o.has("vo2max") && !o.isNull("vo2max")) o.optDouble("vo2max") else null,
                        o.optString("line"))
    }

    /** Stores a result through the core (`fitness.record`) and keeps the list it returns. */
    fun record(context: Context, kind: String, vo2max: Double) {
        if (!SwiftCore.available) return
        val prefs = NoopPrefs.of(context)
        val args = JSONObject().put("kind", kind).put("vo2max", vo2max)
            .apply { prefs.getString(KEY, null)?.let { put(KEY, it) } }
        val list = SwiftCore.call("fitness.record", args.toString()) ?: return
        prefs.edit().putString(KEY, list).apply()
    }

    fun texts(): Texts? {
        if (!SwiftCore.available) return null
        val o = SwiftCore.call("fitness.texts", "{}")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        fun s(k: String) = o.optString(k)
        return Texts(s("title"), s("walkName"), s("runName"), s("walkHow"), s("runHow"), s("strapNeeded"), s("start"),
                     s("warning"), s("paused"))
    }
}
