package com.noop.core

import android.content.Context
import com.noop.ui.ProfileStore
import com.noop.ui.forge.dismissedTrainingWorkouts
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876), Android parity plan 2.3: the Energy detail from the shared core (`CoreEnergyDetail`): the last 30
 * days, one day's burn-rate curve with its sessions and split, and a comparison curve. Blocking; call off the main
 * thread.
 */
object CoreEnergyDetail {
    data class Summary(
        val day: String, val total: Double?, val active: Double?, val basal: Double?, val bmr24h: Double?,
        val projectedLow: Double?, val projectedHigh: Double?, val projected: Double? = null, val source: String, val sourceLabel: String,
        val confidence: String, val confidenceLabel: String, val compactLine: String?,
        /** Everyday burn (awake still time above lying basal), a strap day only; inside [total], not [active]. */
        val everyday: Double? = null,
        /** The part of [everyday] digestion cost, and whether it came from a fully logged day's own food. */
        val digestion: Double? = null, val digestionFromLog: Boolean = false,
        /** A finished day's likely range (`EnergyRange.likely`), narrowed once the scale corrects the strap. */
        val likelyLow: Double? = null, val likelyHigh: Double? = null, val likelyByScale: Boolean = false,
        /** A usual day's burn (`EnergyUsualDay`), only from [today]; the page reads its own from [Detail.usualTotal]. */
        val usualTotal: Double? = null,
        /** The share of the day so far that was measured, 0 to 1 (`EnergyCoverage.overall`), for the Lumen energy card. */
        val coverageOverall: Double? = null,
    )
    /** [run] counts the stretches of measured time: a line is drawn within one and never across the gap to the next. */
    data class Point(val start: Double, val duration: Double, val kcalPerMinute: Double, val run: Int = 0)
    /** One row of "How this was calculated": a label with its value, or a sentence under the row before it. */
    data class Item(val label: String?, val value: String?, val note: String?)
    data class Band(val start: Double, val end: Double, val sport: String)
    data class Detail(
        val today: String, val day: String, val summaries: List<Summary>, val selected: Summary?, val points: List<Point>,
        val bands: List<Band>, val trainingKcal: Double?, val movementKcal: Double?, val comparison: String,
        val comparisonPoints: List<Point>, val comparisonCaption: String?, val comparisonUnavailable: String?,
        /** Eaten per day of the window (`NutritionReads.nutritionByDay`), and a usual day's burn (`EnergyUsualDay`). */
        val intake: Map<String, Double> = emptyMap(), val usualTotal: Double? = null,
        /** The burn as the Today tile states it, from the page's own days. */
        val tile: CoreTile.History = CoreTile.History.none,
        /** What the shown day's figure rests on in one sentence, the day taken apart row by row, and the long-horizon
         *  estimate from food and weigh-ins with how certain it is (the core's `EnergyWords`, the iPhone's words). */
        val note: String? = null, val calculation: List<Item> = emptyList(), val adaptive: List<Item> = emptyList(),
        val adaptiveConfidence: String? = null,
    )

    fun read(context: Context, day: String?, comparison: String, dismissedWorkouts: List<String>): Detail? {
        if (!SwiftCore.available) return null
        CoreUserInputs.ensure(context)
        val profile = ProfileStore.from(context)
        val args = JSONObject().withGoalProfile(profile).withGoalHostSettings(context).put("sex", profile.sex)
            .put("lastSync", goalLastSync(context)).put("dismissedWorkouts", JSONArray(dismissedWorkouts))
            .put("day", day ?: "").put("comparison", comparison)
            .put("bodyUnit", com.noop.ui.UnitPrefs.system(context).raw)
        return parse(SwiftCore.call("energy.detail", args.toString()) ?: return null)
    }

    /**
     * Active energy day by day, from the health stores and, where they counted nothing, from the energy model
     * (`CoreEnergyDetail.activeHistory`); the tile and its page both read it here. Blocking.
     */
    fun activeHistory(context: Context, dismissedWorkouts: List<String>, today: String? = null, from: String? = null): CoreTile.History {
        if (!SwiftCore.available) return CoreTile.History.none
        CoreUserInputs.ensure(context)
        val profile = ProfileStore.from(context)
        val args = JSONObject().withGoalProfile(profile).withGoalHostSettings(context).put("sex", profile.sex)
            .put("lastSync", goalLastSync(context)).put("dismissedWorkouts", JSONArray(dismissedWorkouts))
        today?.let { args.put("today", it) }
        from?.let { args.put("from", it) }
        val json = SwiftCore.call("energy.activeHistory", args.toString()) ?: return CoreTile.History.none
        return runCatching { CoreTile.parseHistory(JSONObject(json)) }.getOrDefault(CoreTile.History.none)
    }

    private val repriceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val repriceLock = Mutex()

    /**
     * The stored energy days from the one holding [startTs] priced again by the core (`energy.repriceFrom`), as iOS's
     * `scheduleEnergyRefresh(coveringStart:)` does after a weigh-in: the model resolves body mass per day from the
     * weight series. In the background and one at a time, since a weigh-in weeks back reprices up to 120 days; the
     * screens reload on [CoreShadow.dataRevision] once it has written.
     */
    fun repriceFrom(context: Context, startTs: Long) {
        val app = context.applicationContext
        repriceScope.launch {
            repriceLock.withLock {
                if (!SwiftCore.available) return@withLock
                val written = runCatching {
                    CoreUserInputs.ensure(app)
                    val profile = ProfileStore.from(app)
                    val args = JSONObject().withGoalProfile(profile).withGoalHostSettings(app).put("sex", profile.sex)
                        .put("lastSync", goalLastSync(app)).put("dismissedWorkouts", JSONArray(dismissedTrainingWorkouts(app)))
                        .put("from", startTs)
                    SwiftCore.call("energy.repriceFrom", args.toString())
                }.getOrNull()
                if (written != null && runCatching { JSONObject(written).optBoolean("ok") }.getOrDefault(false)) {
                    CoreShadow.noteDataChanged()
                }
            }
        }
    }

    /** Today's summary for the Today card; null without a profile or a figure. */
    fun today(context: Context, dismissedWorkouts: List<String>): Summary? {
        if (!SwiftCore.available) return null
        CoreUserInputs.ensure(context)
        val profile = ProfileStore.from(context)
        val args = JSONObject().withGoalProfile(profile).withGoalHostSettings(context).put("sex", profile.sex)
            .put("lastSync", goalLastSync(context)).put("dismissedWorkouts", JSONArray(dismissedWorkouts))
        val json = SwiftCore.call("energy.today", args.toString()) ?: return null
        if (json == "null") return null
        return parse(JSONObject().put("today", "").put("day", "").put("summaries", JSONArray())
                         .put("selected", JSONObject(json)).toString())?.selected
    }

    internal fun parse(json: String): Detail? {
        val o = runCatching { JSONObject(json) }.getOrNull() ?: return null
        if (!o.has("summaries")) return null
        fun JSONObject.dbl(k: String) = if (has(k) && !isNull(k)) getDouble(k) else null
        fun JSONObject.str(k: String) = if (has(k) && !isNull(k)) getString(k) else null
        fun JSONArray?.objects() = if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }
        fun summary(s: JSONObject) = Summary(
            s.getString("day"), s.dbl("total"), s.dbl("active"), s.dbl("basal"), s.dbl("bmr24h"), s.dbl("projectedLow"),
            s.dbl("projectedHigh"), s.dbl("projected"), s.optString("source"), s.optString("sourceLabel"), s.optString("confidence"),
            s.optString("confidenceLabel"), s.str("compactLine"), s.dbl("everyday"), s.dbl("digestion"),
            s.optBoolean("digestionFromLog"), s.dbl("likelyLow"), s.dbl("likelyHigh"), s.optBoolean("likelyByScale"),
            s.dbl("usualTotal"), s.dbl("coverageOverall"))
        fun points(a: JSONArray?) = a.objects().map { Point(it.getDouble("start"), it.getDouble("duration"), it.getDouble("kcalPerMinute"), it.optInt("run")) }
        fun items(k: String) = o.optJSONArray(k).objects().map { Item(it.str("label"), it.str("value"), it.str("note")) }
        return Detail(
            today = o.getString("today"), day = o.getString("day"), summaries = o.optJSONArray("summaries").objects().map(::summary),
            selected = o.optJSONObject("selected")?.let(::summary), points = points(o.optJSONArray("points")),
            bands = o.optJSONArray("bands").objects().map { Band(it.getDouble("start"), it.getDouble("end"), it.optString("sport")) },
            trainingKcal = o.dbl("trainingKcal"), movementKcal = o.dbl("movementKcal"), comparison = o.optString("comparison"),
            comparisonPoints = points(o.optJSONArray("comparisonPoints")), comparisonCaption = o.str("comparisonCaption"),
            comparisonUnavailable = o.str("comparisonUnavailable"),
            intake = o.optJSONObject("intake")?.let { m -> m.keys().asSequence().associateWith { m.getDouble(it) } }.orEmpty(),
            usualTotal = o.dbl("usualTotal"),
            tile = o.optJSONObject("tile")?.let { runCatching { CoreTile.parseHistory(it) }.getOrNull() } ?: CoreTile.History.none,
            note = o.str("note"), calculation = items("calculation"), adaptive = items("adaptive"),
            adaptiveConfidence = o.str("adaptiveConfidence"),
        )
    }
}
