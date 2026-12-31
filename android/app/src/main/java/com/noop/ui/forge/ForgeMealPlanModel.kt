package com.noop.ui.forge

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.noop.core.CoreAnswer
import com.noop.core.CoreDietPlan
import com.noop.core.CoreEnergyPlan
import com.noop.core.CoreFood
import com.noop.core.CoreMealPlan
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import com.noop.ingest.FoodHealthConnect
import com.noop.ui.logicalDayNow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** A change that was not made, said beside the meal it was about; at the day itself without an [item]. */
internal data class MealRefusal(val item: String?, val text: String)

/** One of the usual groups to leave out, with its name from the core. */
internal data class MealDiet(val id: String, val text: String, val on: Boolean)

/** What the wearer leaves out, as the core answers it (`mealPlan.exclusions`). */
internal data class MealLeftOut(val diets: List<MealDiet> = emptyList(), val foods: List<String> = emptyList(),
                                val unmatched: Map<String, String> = emptyMap(), val planText: String? = null, val allergyText: String = "") {
    companion object {
        fun of(json: JSONObject) = MealLeftOut(
            json.optJSONArray("diets").objects().map { MealDiet(it.optString("id"), it.optString("text"), it.optBoolean("on")) },
            json.optJSONArray("foods").strings(),
            json.optJSONArray("unmatched").objects().associate { it.optString("word") to it.optString("text") },
            json.str("planText"), json.optString("allergyText"))
    }
}

/**
 * The meal plan's page, iOS `MealPlanModel`: today and tomorrow from the shared core, with the goal the Nutrition page shows for each
 * of them (`CoreDietPlan.dayGoal`). Nothing is planned, swapped or logged without a tap.
 *
 * Analysis migration required: no.
 */
internal class MealPlanModel(private val context: Context) {
    enum class Phase { Loading, Failed, Ready }

    var tomorrow by mutableStateOf(false)
        private set
    var phase by mutableStateOf(Phase.Loading)
        private set
    var days by mutableStateOf<Map<String, JSONObject>>(emptyMap())
        private set
    /** The sentences under the page (`estimateText`, `allergyText`). */
    var notes by mutableStateOf<List<String>>(emptyList())
        private set
    var leftOut by mutableStateOf(MealLeftOut())
        private set
    var busy by mutableStateOf(false)
        private set
    var refusal by mutableStateOf<MealRefusal?>(null)
        private set
    /** Planned again with the same dishes as before, in the core's words. */
    var sameText by mutableStateOf<String?>(null)
        private set

    private val today: String get() = logicalDayNow().toString()
    private val next: String get() = logicalDayNow().plusDays(1).toString()
    private var goals: Map<String, JSONObject> = emptyMap()

    val day: JSONObject? get() = days[if (tomorrow) next else today]
    /** The day has changed since the plan was read: what is held is of yesterday. */
    val isOfAnotherDay: Boolean get() = phase == Phase.Ready && today !in days
    val items: List<JSONObject> get() = day?.optJSONArray("items").objects()
    /** The meal to eat next: the first one still open that can be logged as it stands. */
    val nextId: String? get() = if (tomorrow) null
        else items.firstOrNull { !it.optBoolean("eaten") && it.has("dish") && it.str("conflict") != "holds" }?.str("id")
    /** Something is planned on one of the two days, so there is something to buy. */
    val hasShopping: Boolean get() = days.values.any { d -> d.optJSONArray("items").objects().any { !it.optBoolean("eaten") && it.has("dish") } }

    fun show(tomorrow: Boolean) {
        if (tomorrow == this.tomorrow) return
        this.tomorrow = tomorrow
        refusal = null; sameText = null
    }

    // Reading

    /** The goals first, then the plan. Called again when the page comes back and when a goal was set. */
    suspend fun open() {
        goals = withContext(Dispatchers.IO) {
            val dismissed = dismissedTrainingWorkouts(context)
            val plan = CoreEnergyPlan.plan(context, dismissed)
            val inputs = planInputs(plan)
            val diet = CoreDietPlan.load(context)
            listOf(today, next).associateWith { day ->
                val goal = CoreDietPlan.dayGoal(context, diet, dietPerson(context), inputs.first, inputs.second,
                                                plan?.burnedByDay ?: emptyMap(), day, dismissed, plan)
                JSONObject().put("day", day).apply { goal?.let { put("kcal", it.kcal); it.proteinG?.let { p -> put("proteinG", p) } } }
            }
        }
        read()
    }

    suspend fun read() {
        CoreMealPlan.exclusions(context).json?.let { leftOut = MealLeftOut.of(it) }
        if (!take(CoreMealPlan.read(context, all()))) phase = Phase.Failed
    }

    private fun all() = JSONArray(goals.values.toList())
    /** The shown day alone, for what changes one day; what it answers replaces that day. */
    private fun shown() = JSONArray(listOfNotNull(goals[if (tomorrow) next else today]))

    private fun take(answer: CoreAnswer): Boolean {
        val json = answer.json?.takeIf { it.has("days") } ?: return false
        val read = json.optJSONArray("days").objects().associateBy { it.optString("day") }
        days = days.filterKeys { it == today || it == next } + read
        notes = listOfNotNull(json.str("estimateText"), json.str("allergyText"))
        sameText = json.str("sameText")
        phase = Phase.Ready
        return true
    }

    // Changing

    /** One change at a time. A refusal is said beside its meal and the plan is read again, since something else moved it. */
    private suspend fun change(item: String?, work: suspend () -> CoreAnswer): CoreAnswer? {
        if (busy) return null
        busy = true
        refusal = null; sameText = null
        try {
            val answer = work()
            if (answer.ok) return answer
            if (answer.refusalText != null && !answer.failed) take(CoreMealPlan.read(context, all()))
            refusal = MealRefusal(item, answer.refusalText ?: notSaved())
            return null
        } finally {
            busy = false
        }
    }

    private fun notSaved() = StudioText.t("This could not be saved. Try again.")

    /** Plans the open meals of the shown day; [slots] are meals picked after the usual hours. */
    suspend fun make(slots: List<String>? = null) { change(null) { CoreMealPlan.make(context, shown(), slots) }?.let(::take) }

    /** Logged now, as every meal is, and handed to Health Connect like every other one. True when it was logged. */
    suspend fun eat(id: String): Boolean {
        val json = change(id) { CoreMealPlan.eat(context, id) }?.json ?: return false
        withContext(Dispatchers.IO) { FoodHealthConnect.wrote(context, CoreFood.entriesOf(json)) }
        take(CoreMealPlan.read(context, all()))
        return true
    }

    /** Takes the tap back: the entries it made leave the food log and the meal is open again. */
    suspend fun notEaten(item: JSONObject) {
        val id = item.optString("id")
        change(id) {
            val removed = withContext(Dispatchers.IO) {
                CoreFood.delete(item.optJSONArray("entryIds").strings()).also { FoodHealthConnect.removed(context, it) }
            }
            if (removed.isEmpty()) CoreAnswer(null, refusal = "notSaved") else CoreMealPlan.read(context, all())
        }?.let(::take)
    }

    private var wantedServings: Double? = null

    /** Quarter portions up or down. Quick taps add up: each counts from the last one asked for, not from the last one written. */
    suspend fun stepServings(item: JSONObject, step: Double) {
        val id = item.optString("id")
        var written = item.optJSONObject("dish")?.optDouble("servings") ?: return
        val running = wantedServings != null
        wantedServings = ((wantedServings ?: written) + step).coerceIn(0.25, 10.0)
        if (running) return
        try {
            while (true) {
                val wanted = wantedServings?.takeIf { it != written } ?: break
                take(change(id) { CoreMealPlan.servings(context, shown(), id, wanted) } ?: break)
                written = wanted
            }
        } finally {
            wantedServings = null
        }
    }

    suspend fun remove(id: String) { change(id) { CoreMealPlan.remove(context, shown(), id) }?.let(::take) }

    /** Other dishes for one meal; null when they could not be read. */
    suspend fun alternatives(id: String): List<JSONObject>? = CoreMealPlan.alternatives(context, shown(), id).json?.optJSONArray("dishes")?.objects()

    suspend fun swap(id: String, dish: JSONObject) {
        change(id) {
            CoreMealPlan.swap(context, shown(), id, dish.optString("source"), dish.optString("sourceId"), dish.optDouble("servings"))
        }?.let(::take)
    }

    private val leaving = Mutex()
    private var leavingCount = 0

    /**
     * Kept at once, as every other setting, one after the other in the order of the taps. False when it was not kept: then the old
     * choice still counts and stands there again. The meals are read again when the sheet closes, which no longer takes back what
     * was tapped before: it may still wait behind an earlier tap.
     */
    suspend fun leaveOut(diets: List<MealDiet>, foods: List<String>): Boolean = withContext(NonCancellable) {
        refusal = null
        leftOut = leftOut.copy(diets = diets, foods = foods)
        val mine = ++leavingCount
        leaving.withLock {
            val answer = CoreMealPlan.setExclusions(context, diets.filter { it.on }.map { it.id }, foods)
            // Something tapped since then is still on its way: its own turn shows what is kept.
            if (answer.ok && mine != leavingCount) return@withContext true
            if (!answer.ok) refusal = MealRefusal(null, answer.refusalText ?: notSaved())
            (answer.json ?: CoreMealPlan.exclusions(context).json)?.let { leftOut = MealLeftOut.of(it) }
            answer.ok
        }
    }
}
