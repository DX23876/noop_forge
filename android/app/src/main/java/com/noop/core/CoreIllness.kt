package com.noop.core

import android.content.Context
import com.noop.analytics.IllnessDistance
import com.noop.analytics.IllnessSignalEngine
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import org.json.JSONObject

/**
 * Fork (DX23876), training plan phase 3 (Q70, Q76): the illness heads-up from the shared core (`health.illness` over
 * `IllnessSignalReading`, the reading the iPhone runs), in place of the Kotlin z-scores. The cycle context (the
 * wearer's own second-half rise from earlier cycles) is worked out there too. Kotlin keeps the result types for the
 * cards. Blocking; call off the main thread. Analysis migration required: no.
 */
object CoreIllness {
    data class Output(
        val result: IllnessSignalEngine.Result,
        val distance: IllnessDistance.Result,
        val baselineTrusted: Boolean,
        /** True when the heads-up is lower because the wearer's own cycle rise explains it. */
        val cycleAdjusted: Boolean,
    )

    fun read(context: Context, journal: IllnessSignalEngine.Context): Output? {
        if (!SwiftCore.available) return null
        CoreRead.open(context)
        val profile = ProfileStore.from(context)
        val args = JSONObject()
            .put("alcohol", journal.alcohol).put("stress", journal.stress).put("sauna", journal.sauna)
            .put("hardOrLateWorkout", journal.hardOrLateWorkout).put("travel", journal.travelPhaseJump)
            .put("alreadyUnwell", journal.alreadyUnwell)
            .put("labels", JSONObject().put("restingHR", "RHR up").put("skinTemp", "skin temp up")
                .put("hrv", "HRV down").put("respiration", "respiration up"))
            .put("sex", profile.sex).put("bodyFormulaSex", profile.bodyFormulaSex)
            .put("cycleTracking", NoopPrefs.cycleTracking(context))
            .put("context", NoopPrefs.of(context).getString(CoreCycle.KEY_CONTEXT, "") ?: "")
        val json = SwiftCore.call("health.illness", args.toString()) ?: return null
        if (json.trim() == "null") return null
        return runCatching {
            val o = JSONObject(json)
            fun strings(k: String) = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.getString(it) } }.orEmpty()
            Output(
                result = IllnessSignalEngine.Result(
                    score = o.getDouble("score"),
                    level = IllnessSignalEngine.Level.entries.firstOrNull { it.raw == o.getString("level") }
                        ?: IllnessSignalEngine.Level.QUIET,
                    firedSignals = strings("firedSignals"), suppressedBy = strings("suppressedBy"),
                    signalCount = o.getInt("signalCount"), copy = o.optString("copy")),
                distance = IllnessDistance.Result(o.getDouble("distance"), o.getInt("deviatingFeatures"),
                                                  o.getBoolean("distanceFires"), o.getBoolean("usedDiagonalFallback")),
                baselineTrusted = o.getBoolean("baselineTrusted"),
                cycleAdjusted = o.optBoolean("cycleAdjusted"),
            )
        }.getOrNull()
    }
}
