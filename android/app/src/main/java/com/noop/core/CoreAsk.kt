package com.noop.core

import android.content.Context
import com.noop.NoopApplication
import com.noop.core.CoreStudio.str
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/**
 * What the core answered to one operation of round B (`docs/fork/handoff/round-b-index.md`): [json], [rows] where the answer is a
 * list, or the name of its [refusal] with its sentence where it has one ([refusalText]). All null when it had nothing to say, or
 * is not in this build.
 */
class CoreAnswer(val json: JSONObject?, val rows: JSONArray? = null, val refusal: String? = null, val refusalText: String? = null) {
    val ok: Boolean get() = json != null || rows != null
    /** Not read or not written: the page keeps what it shows and offers another try. Every other refusal is about what was asked. */
    val failed: Boolean get() = refusal in FAILURES

    companion object {
        private val FAILURES = setOf("read", "write", "store", "noStore", "notSaved")

        internal fun parse(text: String?): CoreAnswer {
            if (text != null && text.startsWith("[")) return CoreAnswer(null, rows = runCatching { JSONArray(text) }.getOrNull())
            val json = text?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return CoreAnswer(null)
            val error = json.str("error") ?: return CoreAnswer(json)
            // Some say "refused" and name the reason beside it.
            return CoreAnswer(null, refusal = json.str("refusal") ?: error, refusalText = json.str("refusalText") ?: json.str("text"))
        }
    }
}

/**
 * Fork (DX23876), round B: how Android asks the operations of the shared core. The wrappers beside this file (`CoreSober`,
 * `CoreWays`, ...) name the operation and its arguments; this adds what the core cannot know by itself (the clock and zone, the
 * units, the profile, the training settings) and gives the answer back as it came. Nothing is worked out here: the pages
 * read the finished words and numbers.
 *
 * Analysis migration required: no.
 */
object CoreAsk {
    /** What an operation needs besides the clock, the units and the profile. */
    enum class Needs {
        /** The arguments of `training.guidance`: focus, safety record, plans, the workouts put away. */
        Guidance,
        /** The workouts the wearer said were none (`dismissedWorkouts`). */
        Dismissed,
        /** What prices a workout (`energyProfile`, the formula and the scale's correction). */
        Energy,
        /** What every `studio.` operation takes. `studio.load` has to have run ([CoreStudio.load]). */
        Studio,
    }

    /** One operation off the main thread. What the caller puts into [args] wins over what is added here. */
    suspend fun ask(context: Context, op: String, args: JSONObject = JSONObject(), vararg needs: Needs): CoreAnswer = withContext(Dispatchers.IO) {
        if (Needs.Dismissed in needs || Needs.Guidance in needs) {
            val app = context.applicationContext as NoopApplication
            args.fill("dismissedWorkouts", JSONArray(app.repository.dismissedDetectedUnion(app.activeDeviceId).map { "${it.startTs}:${it.endTs}" }))
        }
        now(context, op, args, *needs)
    }

    /** The same for a caller that is on a background thread already (a worker, a receiver's thread). Without the workouts put away. */
    fun now(context: Context, op: String, args: JSONObject = JSONObject(), vararg needs: Needs): CoreAnswer {
        if (!SwiftCore.available) return CoreAnswer(null)
        CoreRead.open(context)
        host(context, args, needs.toSet())
        return CoreAnswer.parse(runCatching { SwiftCore.call(op, args.toString()) }.getOrNull())
    }

    private fun host(context: Context, args: JSONObject, needs: Set<Needs>) {
        val prefs = NoopPrefs.of(context)
        val profile = ProfileStore(prefs)
        if (Needs.Guidance in needs) args.fill(CoreTrainingGuidance.hostArgs(context))
        if (Needs.Energy in needs || Needs.Studio in needs) {
            if (Needs.Studio in needs) CoreUserInputs.ensure(context)
            args.fill(JSONObject().withGoalProfile(profile).withGoalHostSettings(context))
        }
        if (Needs.Studio in needs) {
            for ((name, key) in STUDIO_SETTINGS) prefs.getString(key, null)?.let { args.fill(name, it) }
        }
        args.fill("now", System.currentTimeMillis() / 1000).fill("timeZone", java.time.ZoneId.systemDefault().id)
            .fill("firstWeekday", if (prefs.getString("training.weekStartsOn", null) == "sunday") 1 else 2)
            .fill("imperial", UnitPrefs.system(context) == UnitSystem.IMPERIAL)
            .fill("distanceUnit", UnitPrefs.distanceSystem(context).raw)
            .fill("age", profile.age).fill("dobMillis", profile.dateOfBirthMillis).fill("sex", profile.sex).fill("bodyFormulaSex", profile.bodyFormulaSex)
            .fill("picturePerson", profile.picturePerson)
            .fill("maxHR", profile.hrMax).fill("heightCm", profile.heightCm)
        // Nobody's weight is guessed: without one of their own the core says what it cannot tell.
        if (profile.hasWeight) args.fill("weightKg", profile.weightKg)
    }

    /** The settings the iPhone's core reads by itself, by the name the operations give them (`studioHostArgs`). */
    private val STUDIO_SETTINGS = listOf("weekStartsOn" to "training.weekStartsOn", "dietPlan" to CoreDietPlan.KEY,
        "equipmentProfiles" to "training.equipmentProfiles", "painReports" to "training.jointPainReports", "runPlan" to "training.runPlan")

    private fun JSONObject.fill(key: String, value: Any): JSONObject = apply { if (!has(key)) put(key, value) }
    private fun JSONObject.fill(from: JSONObject): JSONObject = apply { from.keys().forEach { fill(it, from.get(it)) } }

    /** Arguments by name; one that is null is left out. `JSONObject.NULL` is how a value is taken away. */
    internal fun args(vararg pairs: Pair<String, Any?>): JSONObject = JSONObject().apply {
        for ((key, value) in pairs) when (value) {
            null -> Unit
            is Collection<*> -> put(key, JSONArray(value))
            is Map<*, *> -> put(key, JSONObject(value))
            else -> put(key, value)
        }
    }
}

/** Which workout an operation is about, as the core keys them (`WorkoutKey`). */
data class CoreWorkoutKey(val deviceId: String, val startTs: Long, val sport: String) {
    internal fun into(args: JSONObject): JSONObject = args.put("deviceId", deviceId).put("startTs", startTs).put("sport", sport)
}

/** A place on the way with its time in seconds (`TimedFix`). A pause starts a new [segment]. */
data class CoreFix(val lat: Double, val lon: Double, val ts: Double, val accuracyM: Double? = null, val segment: Int? = null) {
    internal fun json(): JSONObject = CoreAsk.args("lat" to lat, "lon" to lon, "ts" to ts, "accuracyM" to accuracyM, "segment" to segment)
}

internal fun List<CoreFix>.wire(): JSONArray = JSONArray(map { it.json() })
