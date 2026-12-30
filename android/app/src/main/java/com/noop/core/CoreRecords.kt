package com.noop.core

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import com.noop.core.CoreStudio.str
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.forge.TrainingStepPrefs
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * The record day and the skill ladders (`studio.record.*`, `studio.skills.*`, `records.*`): every word and every decision is the
 * core's, as the iPhone reads them (`RecordDayPage`, `SkillLadderCard`, `RecordLivePage`).
 *
 * Analysis migration required: no.
 */
object CoreRecords {
    /** Today's page. With the wearer's consent the weather is fetched once and asked again. [demo] is a state for a photo round. */
    suspend fun today(context: Context, demo: String? = null): CoreAnswer {
        withContext(Dispatchers.IO) { CoreStudio.load(context) }
        val first = ask(context, "studio.record.today", args("demo" to demo))
        if (first.json?.optBoolean("wantsWeather") != true) return first
        runCatching { CoreRace.refreshWeather(context) }
        return ask(context, "studio.record.today", args("final" to true))
    }

    /** `run` with its attempt, or `routine` with the id for the logger. */
    suspend fun start(context: Context, day: String, demo: String? = null): CoreAnswer = ask(context, "studio.record.start", args("day" to day, "demo" to demo))
    suspend fun decline(context: Context, day: String): CoreAnswer = ask(context, "studio.record.decline", args("day" to day))

    suspend fun ladders(context: Context, demo: String? = null): CoreAnswer {
        withContext(Dispatchers.IO) { CoreStudio.load(context) }
        return ask(context, "studio.skills.list", args("demo" to demo))
    }
    /** The wearer's own workouts, each with whether it has the step already. */
    suspend fun workouts(context: Context, ladder: String, demo: String? = null): CoreAnswer = ask(context, "studio.skills.workouts", args("ladder" to ladder, "demo" to demo))
    suspend fun add(context: Context, ladder: String, workoutId: String, demo: String? = null): CoreAnswer =
        ask(context, "studio.skills.add", args("ladder" to ladder, "workoutId" to workoutId, "demo" to demo))
    suspend fun startStep(context: Context, ladder: String, demo: String? = null): CoreAnswer = ask(context, "studio.skills.start", args("ladder" to ladder, "demo" to demo))

    /** The weight unit and the steps decide which weights there are; the profile decides whom the pictures show. */
    private suspend fun ask(context: Context, op: String, given: JSONObject): CoreAnswer = withContext(Dispatchers.IO) {
        val settings = TrainingStepPrefs.roundArgs(context)
        settings.keys().forEach { if (!given.has(it)) given.put(it, settings.get(it)) }
        val profile = ProfileStore(NoopPrefs.of(context))
        given.put("sex", profile.sex).put("bodyFormulaSex", profile.bodyFormulaSex)
        CoreAsk.ask(context, op, given, Needs.Studio)
    }
}

/**
 * The record attempt that waits for its workout or runs beside it (iOS `RecordAttemptStore`). It outlives a restart of the app and
 * only counts on its own day.
 */
object RecordAttempts {
    private const val KEY = "records.attempt"
    private var loaded = false
    /** The core's `RecordAttempt`, passed back as it came. */
    var attempt by mutableStateOf<JSONObject?>(null)
        private set

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        attempt = NoopPrefs.of(context).getString(KEY, null)?.let { runCatching { JSONObject(it) }.getOrNull() }
    }

    fun set(context: Context, next: JSONObject?) {
        loaded = true
        attempt = next
        NoopPrefs.of(context).edit().apply { if (next == null) remove(KEY) else putString(KEY, next.toString()) }.apply()
    }

    /** The guide is over once its day passed, or the record day's own card says how it went. */
    fun settle(context: Context, page: JSONObject) {
        load(context)
        val day = attempt?.str("day") ?: return
        val card = page.optJSONObject("pageCard") ?: page.optJSONObject("card")
        if (day != LocalDate.now().toString() || (card?.str("day") == day && card.str("outcome") != null)) set(context, null)
    }

    /** The words beside the running workout. */
    suspend fun reading(context: Context, a: JSONObject, distanceM: Double, movingS: Double): JSONObject? =
        CoreAsk.ask(context, "records.live", args("attempt" to a, "distanceM" to distanceM, "movingS" to movingS)).json

    /** Back to the warm-up: the same goal, not begun yet (`RecordAttempt.again`). */
    fun again(context: Context, a: JSONObject) = set(context, JSONObject(a.toString()).apply { remove("fromM"); remove("fromS") })

    /** The record starts here. */
    suspend fun begin(context: Context, a: JSONObject, distanceM: Double, movingS: Double) {
        CoreAsk.ask(context, "records.begin", args("attempt" to a, "distanceM" to distanceM, "movingS" to movingS)).json?.let { set(context, it) }
    }
}

/** The quick counter (`counter.*`): its page, the card in the plus sheet and the widget. Every answer is the board after it. */
object CoreRepCounter {
    suspend fun board(context: Context, demo: String? = null): CoreAnswer = CoreAsk.ask(context, "counter.board", args("demo" to demo))
    /** The same [token] counts once. */
    suspend fun tap(context: Context, move: String, reps: Int, token: String): CoreAnswer =
        CoreAsk.ask(context, "counter.tap", args("move" to move, "reps" to reps, "token" to token))
    suspend fun undo(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "counter.undo", args("id" to id))
    /** A [target] of 0 takes it away. */
    suspend fun change(context: Context, move: String, amount: Int? = null, target: Int? = null, first: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "counter.change", args("move" to move, "amount" to amount, "target" to target, "first" to first))
}
