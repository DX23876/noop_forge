package com.noop.core

import android.content.Context
import com.noop.ui.ProfileStore
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876), Android parity plan 2.3: AgeLess from the shared core (`CoreAgeLess` in NoopCore). Every number,
 * pace class, sentence and place on a curve comes resolved from the shared snapshot, engine and words
 * (`HealthspanText`), the ones the iPhone's pages show. Blocking; call off the main thread.
 */
object CoreAgeLess {
    data class Output(
        val weeks: List<Week>, val today: String, val measures: List<Measure> = emptyList(),
        /** The encouraging line of a measure that takes years off, and of one that adds them. */
        val helping: String? = null, val against: String? = null,
        /** What the first age still waits for; null once there is a week. */
        val building: Building? = null,
    ) {
        fun measure(component: String): Measure? = measures.firstOrNull { it.component == component }
    }

    /** iOS `ForgeAgeLessBuilding`: [calculating] when the nights are there and no pass has stored a count yet. */
    data class Building(val calculating: Boolean, val nights: Int, val need: Int, val parts: List<Part>)
    data class Part(val name: String, val missing: Boolean)

    data class Week(
        val day: String, val label: String, val provisional: Boolean, val coveredDays: Int, val age: Double,
        val actualAge: Double, val delta: Double, val pace: Double?, val paceClass: String?, val projectedAge: Double?,
        val narrative: String, val helper: String?, val lever: String?, val levers: List<Lever>, val leversYears: Double?,
        val details: List<Detail>, val vo2max: Double?,
    ) {
        fun detail(component: String): Detail? = details.firstOrNull { it.component == component }
        /** The measures with a value, the largest effect first. */
        val ranked: List<Detail> get() = details.filter { it.place != null }.sortedBy { it.place }
    }

    /** A next step. [goalId] is the open goal on the same number and [goalWords] what it asks for; without one [goal] is what "Set as goal" opens on. */
    data class Lever(val component: String, val currentText: String, val nextText: String, val years: Double,
                     val goalId: String?, val goal: Goal?, val goalWords: String? = null)
    data class Goal(val template: String, val step: CoreLongTermGoals.Step)

    /** One measure in one week. [position] and [recentPosition] lie on [Measure.ticks], 0…1. */
    data class Detail(
        val component: String, val valueText: String?, val years: Double?, val place: Int?, val of: Int,
        val sentence: String, val note: String?, val thin: Boolean, val position: Double?, val recentPosition: Double?,
        val recentText: String?,
    )

    /** A measure's words and its curve as ticks of years, better always to the right; the same for every week. */
    data class Measure(val component: String, val name: String, val ticks: List<Double>, val lowText: String,
                       val highText: String, val fact: String, val why: String, val how: String)

    /** The weekly fitness age under the AgeLess age (iOS `FitnessAgeSection`), every line resolved. */
    data class Fitness(
        val value: String?, val delta: String?, val younger: Boolean?, val fill: Double?, val stops: Boolean, val band: Int,
        val vo2max: Double?, val needsWaist: Boolean, val lead: String, val confidence: String,
        val confidenceWord: String, val rows: List<Row>,
    )
    data class Row(val label: String, val detail: String, val status: String, val word: String,
                   val drivesAge: Boolean, val fixable: Boolean)

    fun snapshot(context: Context): Output? = read(context, "ageless.snapshot")

    /** The newest week only (core `ageless.latest`): the week [snapshot] ends on, without pricing every stored week. */
    fun latest(context: Context): Output? = read(context, "ageless.latest")

    fun fitness(context: Context): Fitness? {
        if (!SwiftCore.available) return null
        val p = ProfileStore.from(context)
        val args = JSONObject().put("age", p.age).put("sex", p.sex).put("heightCm", p.heightCm).put("weightKg", p.weightKg)
            .put("waistCm", p.waistCm)
        if (p.vo2maxManual > 0 && p.vo2maxManualDay.length == 10)
            args.put("manualVO2max", p.vo2maxManual).put("manualVO2maxDay", p.vo2maxManualDay)
        return SwiftCore.call("ageless.fitness", args.toString())?.let(::parseFitness)
    }

    private fun read(context: Context, op: String): Output? {
        if (!SwiftCore.available) return null
        CoreUserInputs.ensure(context)
        val profile = ProfileStore.from(context)
        val json = SwiftCore.call(op, JSONObject().put("age", profile.age).put("dobMillis", profile.dateOfBirthMillis).put("sex", profile.sex).toString())
            ?: return null
        return parse(json)
    }

    internal fun parse(json: String): Output? {
        val o = runCatching { JSONObject(json) }.getOrNull() ?: return null
        if (o.has("error")) return null
        return Output(
            weeks = o.optJSONArray("weeks").objects().map(::week), today = o.optString("today"),
            measures = o.optJSONArray("measures").objects().map {
                Measure(it.getString("component"), it.getString("name"), it.optJSONArray("ticks").numbers(),
                        it.optString("lowText"), it.optString("highText"), it.optString("fact"), it.optString("why"),
                        it.optString("how"))
            },
            helping = o.str("helping"), against = o.str("against"),
            building = o.optJSONObject("building")?.let { b ->
                Building(b.optBoolean("calculating"), b.optInt("nights"), b.optInt("need"),
                         b.optJSONArray("parts").objects().map { Part(it.getString("name"), it.optBoolean("missing")) })
            },
        )
    }

    /** One `CoreAgeLess.Lever`; the sliders' answers carry the same shape. */
    internal fun lever(l: JSONObject) = Lever(l.getString("component"), l.optString("currentText"), l.optString("nextText"), l.getDouble("years"),
        l.str("goalId"), l.str("goalTemplate")?.let {
            Goal(it, CoreLongTermGoals.Step(l.optDouble("goalValue", 0.0), l.optDouble("goalStep", 0.0), l.optBoolean("goalHigher")))
        }, l.str("goalWords"))

    private fun week(w: JSONObject) = Week(
        day = w.getString("day"), label = w.optString("label"), provisional = w.optBoolean("provisional"),
        coveredDays = w.optInt("coveredDays"), age = w.getDouble("age"), actualAge = w.getDouble("actualAge"),
        delta = w.getDouble("delta"), pace = w.dbl("pace"), paceClass = w.str("paceClass"),
        projectedAge = w.dbl("projectedAge"), narrative = w.optString("narrative"), helper = w.str("helper"),
        lever = w.str("lever"),
        levers = w.optJSONArray("levers").objects().map(::lever),
        leversYears = w.dbl("leversYears"),
        details = w.optJSONArray("details").objects().map {
            Detail(it.getString("component"), it.str("valueText"), it.dbl("years"),
                   if (it.has("place") && !it.isNull("place")) it.getInt("place") else null, it.optInt("of"),
                   it.optString("sentence"), it.str("note"), it.optBoolean("thin"), it.dbl("position"),
                   it.dbl("recentPosition"), it.str("recentText"))
        },
        vo2max = w.dbl("vo2max"),
    )

    internal fun parseFitness(json: String): Fitness? {
        val o = runCatching { JSONObject(json) }.getOrNull() ?: return null
        if (o.has("error")) return null
        return Fitness(
            o.str("value"), o.str("delta"), if (o.has("younger") && !o.isNull("younger")) o.getBoolean("younger") else null,
            o.dbl("fill"), o.optBoolean("stops"), o.optInt("band"), o.dbl("vo2max"), o.optBoolean("needsWaist"), o.optString("lead"),
            o.optString("confidence"), o.optString("confidenceWord"),
            o.optJSONArray("rows").objects().map {
                Row(it.optString("label"), it.optString("detail"), it.optString("status"), it.optString("word"),
                    it.optBoolean("drivesAge"), it.optBoolean("fixable"))
            },
        )
    }

    private fun JSONArray?.objects(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }
    private fun JSONArray?.numbers(): List<Double> = if (this == null) emptyList() else (0 until length()).map { getDouble(it) }
    private fun JSONObject.dbl(k: String): Double? = if (has(k) && !isNull(k)) getDouble(k) else null
    private fun JSONObject.str(k: String): String? = if (has(k) && !isNull(k)) getString(k) else null
}
