package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import com.noop.ui.forge.TrainingStepPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * A test week for strength (`studio.strengthTest.*`; core-running.md, 7). Every answer is the page as the iPhone draws it
 * (`StrengthTestPage.swift`): `standing`, `days` with their `lifts`, and every word.
 */
object CoreStrengthTest {
    /** [state] or [offer] for a page that opens: the Studio is read first. */
    suspend fun load(context: Context): Boolean = withContext(Dispatchers.IO) { CoreStudio.load(context) != null }
    suspend fun offer(context: Context): CoreAnswer = ask(context, "offer", JSONObject())
    /** The weekdays, two to four. The refusal `running` means another test is under way. */
    suspend fun start(context: Context, days: List<Int>, place: String? = null): CoreAnswer = ask(context, "start", args("days" to days, "place" to place))
    suspend fun state(context: Context): CoreAnswer = ask(context, "state", JSONObject())
    /** [left] is how many more would have gone, as the state names the choices. */
    suspend fun set(context: Context, exerciseId: String, weightKg: Double, reps: Int, left: String): CoreAnswer =
        ask(context, "set", args("exerciseId" to exerciseId, "weightKg" to weightKg, "reps" to reps, "left" to left))
    suspend fun hurts(context: Context, exerciseId: String): CoreAnswer = ask(context, "hurts", args("exerciseId" to exerciseId))
    suspend fun undo(context: Context, exerciseId: String): CoreAnswer = ask(context, "undo", args("exerciseId" to exerciseId))
    /** The weights go into the coming weeks of the followed plan. */
    suspend fun confirm(context: Context, weights: Map<String, Double>): CoreAnswer = ask(context, "confirm", args("weights" to weights))
    suspend fun end(context: Context): CoreAnswer = ask(context, "end", JSONObject())

    /** The weight unit, the steps and the plates come along: they decide which weights there are. */
    private suspend fun ask(context: Context, op: String, given: JSONObject): CoreAnswer = withContext(Dispatchers.IO) {
        val settings = TrainingStepPrefs.roundArgs(context)
        settings.keys().forEach { if (!given.has(it)) given.put(it, settings.get(it)) }
        CoreAsk.ask(context, "studio.strengthTest.$op", given, Needs.Studio)
    }
}
