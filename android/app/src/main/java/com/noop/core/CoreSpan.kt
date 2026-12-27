package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** Shortening a workout, bringing its start and end back, and a stop that was forgotten (`span.*`; core-training-care.md, 1 and 2). */
object CoreSpan {
    /** The workout as the page shows it, detected and imported ones too. */
    data class Shown(val startTs: Long, val sport: String, val source: String)

    suspend fun read(context: Context, row: Shown): CoreAnswer = CoreAsk.ask(context, "span.read", given(row), Needs.Dismissed)

    /** The values for that span; writes nothing. */
    suspend fun preview(context: Context, row: Shown, from: Long, to: Long): CoreAnswer =
        CoreAsk.ask(context, "span.preview", given(row).put("from", from).put("to", to), Needs.Dismissed, Needs.Energy)
    suspend fun set(context: Context, row: Shown, from: Long, to: Long): CoreAnswer =
        CoreAsk.ask(context, "span.set", given(row).put("from", from).put("to", to), Needs.Dismissed, Needs.Energy)
    suspend fun restore(context: Context, row: Shown): CoreAnswer = CoreAsk.ask(context, "span.restore", given(row), Needs.Dismissed)

    /** Whether the stop was forgotten. [lastActionTs]: when the last set was ticked off or the last lap ended. */
    suspend fun stop(context: Context, row: Shown, lastActionTs: Long? = null): CoreAnswer =
        CoreAsk.ask(context, "span.stop", given(row).apply { lastActionTs?.let { put("lastActionTs", it) } }, Needs.Dismissed)
    suspend fun keepEnd(context: Context, row: Shown): CoreAnswer = CoreAsk.ask(context, "span.keepEnd", given(row), Needs.Dismissed)

    private fun given(row: Shown): JSONObject = args("startTs" to row.startTs, "sport" to row.sport, "source" to row.source)
}

/** A best time or a medal in words (`AfterWorkoutNews`). */
data class CoreWorkoutNews(val title: String, val detail: String)

/** The one card after a workout (`afterWorkout.read`; core-gaps.md, 2). */
object CoreAfterWorkout {
    /** The good news of the workout that began at [startTs] as one line (`AfterWorkoutNews`), or null without any. */
    suspend fun news(context: Context, startTs: Long): CoreWorkoutNews? =
        CoreAsk.ask(context, "afterWorkout.read", args("startTs" to startTs), Needs.Guidance)
            .takeIf { it.ok }?.json?.optJSONObject("news")?.let { CoreWorkoutNews(it.optString("title"), it.optString("detail")) }

    suspend fun read(context: Context, workout: CoreWorkoutKey, source: String, lastActionTs: Long? = null): CoreAnswer =
        CoreAsk.ask(context, "afterWorkout.read", workout.into(args("source" to source, "lastActionTs" to lastActionTs)), Needs.Guidance)
}
