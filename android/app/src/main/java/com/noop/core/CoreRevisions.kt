package com.noop.core

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The core store's change counters per kind of data (`DataRevisions` in WhoopStore, op `store.revisions`), so a
 * screen reloads on its own kinds instead of on every write. Same rule as Apple's `Repository.reloadKey`.
 *
 * Read on one background thread after every [CoreShadow] change; the screens never call the core for it. Empty
 * until the first read lands, or always when the core is absent: a key then falls back to the single counter.
 */
object CoreRevisions {
    private val state = MutableStateFlow<Map<String, Int>>(emptyMap())
    val kinds = state.asStateFlow()

    @OptIn(ExperimentalCoroutinesApi::class)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))

    fun refresh() {
        if (!SwiftCore.available) return
        scope.launch {
            val json = runCatching { SwiftCore.call("store.revisions", "{}") }.getOrNull() ?: return@launch
            parse(json)?.let { if (it != state.value) state.value = it }
        }
    }

    /**
     * After every core call: whatever may have changed the food reads the counters again, so the Nutrition tab and
     * Today's tile follow a meal logged anywhere. The store counts, not this; the names below only spare a look at the
     * counters after the reads a page makes all the time. An operation missing from them costs one cheap read, and
     * cannot leave a page on old figures.
     */
    internal fun after(op: String) { if (mayChangeFood(op)) refresh() }

    internal fun mayChangeFood(op: String): Boolean =
        op.startsWith("coach.food") || (op.startsWith("food.") && op !in FOOD_READS)

    internal val FOOD_READS = setOf(
        "food.day", "food.week", "food.search", "food.recents", "food.favourites", "food.own", "food.recipes", "food.item",
        "food.barcode", "food.portions", "food.nutrients", "food.quality", "food.recap", "food.evening", "food.habit",
        "food.sentence", "food.meals", "food.ideas", "food.motifs", "food.mealAround", "food.overWarning", "food.pots",
        "food.portionEntries", "food.potLoggedPortions", "food.energyCheck", "food.correctable", "food.calorieGoal",
        "food.reminderTimes", "food.blockTemplate", "food.blockPreview", "food.blockResolve", "food.blockRemove",
        "food.blockChatValues", "food.planDay", "food.planDayGoal", "food.planResolve", "food.planAdvice", "food.planChange",
        "food.planTraining", "food.planProgress", "food.planPace", "food.planFit", "food.planDayComplete", "food.planWeekly",
    )

    internal fun parse(json: String): Map<String, Int>? = runCatching {
        val o = JSONObject(json)
        if (o.has("error")) return null
        o.keys().asSequence().associateWith { o.getInt(it) }
    }.getOrNull()
}
