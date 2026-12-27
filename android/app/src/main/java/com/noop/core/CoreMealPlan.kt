package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import org.json.JSONArray
import org.json.JSONObject

/**
 * The rest of today, the plan of the next days and what to buy (`mealPlan.*`; core-everyday.md, 2). [goals] are the days with what
 * they are to hold, `[{day, kcal, proteinG}]`, as `food.planDayGoal` answered them.
 */
object CoreMealPlan {
    suspend fun read(context: Context, goals: JSONArray): CoreAnswer = ask(context, "read", args("goals" to goals))
    suspend fun make(context: Context, goals: JSONArray, slots: List<String>? = null): CoreAnswer = ask(context, "make", args("goals" to goals, "slots" to slots))
    suspend fun alternatives(context: Context, goals: JSONArray, id: String): CoreAnswer = ask(context, "alternatives", args("goals" to goals, "id" to id))
    /** To one of [alternatives]; without a dish to the best one. */
    suspend fun swap(context: Context, goals: JSONArray, id: String, source: String? = null, sourceId: String? = null, servings: Double? = null): CoreAnswer =
        ask(context, "swap", args("goals" to goals, "id" to id, "source" to source, "sourceId" to sourceId, "servings" to servings))
    suspend fun servings(context: Context, goals: JSONArray, id: String, servings: Double): CoreAnswer =
        ask(context, "servings", args("goals" to goals, "id" to id, "servings" to servings))
    suspend fun remove(context: Context, goals: JSONArray, id: String): CoreAnswer = ask(context, "remove", args("goals" to goals, "id" to id))
    /** Logs it; `entries` go to the health store as after any other meal. */
    suspend fun eat(context: Context, id: String, at: Long? = null): CoreAnswer = ask(context, "eat", args("id" to id, "at" to at)).also { CoreRevisions.refresh() }
    suspend fun exclusions(context: Context): CoreAnswer = ask(context, "exclusions", JSONObject())
    suspend fun setExclusions(context: Context, diets: List<String>, foods: List<String>): CoreAnswer = ask(context, "setExclusions", args("diets" to diets, "foods" to foods))
    /** For the food page: whether the card stands there and what is planned next ([goalKcal] and [eatenKcal] as that page shows them). */
    suspend fun card(context: Context, day: String, goalKcal: Double?, eatenKcal: Double): CoreAnswer =
        ask(context, "card", args("day" to day, "goalKcal" to goalKcal, "eatenKcal" to eatenKcal))
    /** Days as yyyy-MM-dd; today without them. */
    suspend fun shopping(context: Context, from: String? = null, through: String? = null): CoreAnswer = ask(context, "shopping", args("from" to from, "through" to through))
    suspend fun tick(context: Context, id: String, on: Boolean, from: String? = null, through: String? = null): CoreAnswer =
        ask(context, "tick", args("id" to id, "on" to on, "from" to from, "through" to through))

    /** The diet plan the food page passes comes with the training settings (`plan`). */
    private suspend fun ask(context: Context, op: String, given: JSONObject): CoreAnswer {
        com.noop.ui.forge.ForgeDemoStart.mealPlan?.let { given.put("demo", it) }
        return CoreAsk.ask(context, "mealPlan.$op", given, Needs.Guidance)
    }
}
