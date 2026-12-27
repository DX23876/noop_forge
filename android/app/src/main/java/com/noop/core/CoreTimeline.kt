package com.noop.core

import android.content.Context
import com.noop.data.WorkoutRow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import org.json.JSONArray
import org.json.JSONObject

/**
 * Today's timeline from the shared core (`coach.timeline`, the iPhone's `ForgeTimeline.build` and `.blocks`): what stands
 * in it, in which order and beside which note is decided once for both phones. The host hands in the rows it already
 * read; here is also what the wearer does with an entry, and the notes the coach writes on its own. Blocking; call off
 * the main thread.
 */
object CoreTimeline {
    data class Entry(
        val id: String, val date: Long,
        /** coach, workout, wake, nap, weight, drink, food, journal, meal, ecg, fast, moment, dayEnd or walks. */
        val kind: String,
        val title: String, val detail: String, val value: Double?, val sourceId: String?,
        /** False for a figure that only knows its day: the row shows no time. */
        val timed: Boolean = true,
        val origin: String? = null,
        /** The kind the coach writes on its own with its own switch: morning, afterWorkout or evening. */
        val noteKind: String? = null,
        val replies: List<String> = emptyList(), val followUps: List<Pair<String, String>> = emptyList(),
        val workoutId: String? = null, val wake: Long? = null,
        /** The day's figures moved after the note was written. */
        val outdated: Boolean = false, val memory: Boolean = false, val rating: Int = 0, val read: List<String> = emptyList(),
        val walkIds: List<String> = emptyList(), val sessions: Int = 0, val bedtime: Long? = null,
    )

    /** [rows]: small events that share one card; else one entry on a card of its own. */
    data class Block(val id: String, val rows: Boolean, val entries: List<Entry>)
    data class Day(val id: String, val date: Long, val blocks: List<Block>)
    data class Timeline(
        val today: String, val days: List<Day>, val explanations: Map<String, String>, val hasHeartRate: Boolean,
        /** A session's Effort beside the usual one of its sport ("12 above usual"), by [workoutId]. */
        val usual: Map<String, String>,
        val coachReady: Boolean, val morningLine: String?, val lowCharge: Boolean,
    )

    /** A session as the timeline names it. */
    fun workoutId(row: WorkoutRow): String = "${row.startTs}|${row.sport}"

    /** Goes up when the coach wrote or the wearer changed something the timeline shows; no stored value moved. */
    val revision = MutableStateFlow(0)

    /** Four months of sessions: the older ones only say what a sport's usual Effort is (`ForgeTodayReads.workoutDays`). */
    internal const val WORKOUT_DAYS = 121L

    /** What the page's own reads hand to the core. [charge] is the one the ring shows, [ownCharge] only today's own. A weigh-in without a time stands at its day. */
    internal fun args(
        now: Long, workouts: List<WorkoutRow>, nights: List<Triple<Long, Long, Double>>, naps: List<CoreRead.Nap>,
        weighIns: List<CoreBody.Reading>, ecgs: List<CoreEcg.Reading>, fasts: List<CoreFasting.Line>, moments: List<CoreMoments.Line>,
        bedtime: Long?, sleepDebtGrows: Boolean, adviceId: String?, coachOn: Boolean, charge: Double?, ownCharge: Double?, effortScale: String,
        /** When the last drink of a day was logged, by day; a day without single drinks stands without a time. */
        drinkTimes: Map<String, Long> = emptyMap(),
    ): JSONObject {
        fun <T> rows(list: List<T>, row: (T) -> JSONObject) = JSONArray().also { a -> list.forEach { a.put(row(it)) } }
        return JSONObject()
            .put("workouts", rows(workouts.filter { it.endTs >= now - WORKOUT_DAYS * 86_400 }) {
                JSONObject().put("start", it.startTs).put("end", it.endTs).put("sport", it.sport).put("source", it.source).putOpt("effort", it.strain)
            })
            .put("nights", rows(nights) { (start, end, asleep) -> JSONObject().put("start", start).put("end", end).put("asleep", asleep) })
            .put("naps", rows(naps) { JSONObject().put("start", it.startTs).put("end", it.endTs).put("asleep", it.asleepMinutes) })
            .put("weights", rows(weighIns) { JSONObject().putOpt("at", it.takenAt).put("day", it.day).put("kg", it.value) })
            .put("ecgs", rows(ecgs) { JSONObject().put("id", it.id).put("end", it.startTs + it.seconds).putOpt("hr", it.averageHr) })
            .put("fasts", rows(fasts) { JSONObject().put("id", it.id).put("start", it.startTs).put("end", it.endTs).put("text", it.durationText) })
            .put("moments", rows(moments) { JSONObject().put("ts", it.ts).putOpt("note", it.note).putOpt("pulse", it.pulse) })
            .putOpt("bedtime", bedtime).put("sleepDebtGrows", sleepDebtGrows).putOpt("adviceId", adviceId).put("coachOn", coachOn)
            .put("drinkTimes", JSONObject().apply { drinkTimes.forEach { (day, at) -> put(day, at) } })
            .putOpt("charge", charge).putOpt("ownCharge", ownCharge).put("effortScale", effortScale)
    }

    fun read(args: JSONObject): Timeline? = call("coach.timeline", args)?.let(::parse)

    internal fun parse(o: JSONObject): Timeline? = runCatching {
        fun words(m: JSONObject?) = m?.keys()?.asSequence()?.associateWith { m.getString(it) }.orEmpty()
        Timeline(o.getString("today"), o.getJSONArray("days").objects().map { d ->
            Day(d.getString("id"), d.getDouble("date").toLong(), d.getJSONArray("blocks").objects().map { b ->
                Block(b.getString("id"), b.getBoolean("rows"), b.getJSONArray("entries").objects().map(::entry))
            })
        }, words(o.optJSONObject("explanations")), o.optBoolean("hasHeartRate"), words(o.optJSONObject("usual")),
           o.optBoolean("coachReady"), o.text("morningLine"), o.optBoolean("lowCharge"))
    }.getOrNull()

    private fun entry(e: JSONObject) = Entry(
        e.getString("id"), e.getDouble("date").toLong(), e.getString("kind"), e.optString("title"), e.optString("detail"),
        if (e.isNull("value")) null else e.getDouble("value"), e.text("sourceId"), e.optBoolean("timed", true), e.text("origin"),
        e.text("noteKind"), e.optJSONArray("replies").jsonStrings(),
        e.optJSONArray("followUps")?.objects().orEmpty().map { it.optString("question") to it.optString("answer") },
        e.text("workoutId"), e.time("wake"), e.optBoolean("outdated"), e.optBoolean("memory"), e.optInt("rating"),
        e.optJSONArray("read").jsonStrings(), e.optJSONArray("walkIds").jsonStrings(), e.optInt("sessions"), e.time("bedtime"))

    private fun JSONObject.text(key: String): String? = if (isNull(key)) null else optString(key).takeIf { it.isNotEmpty() }
    private fun JSONObject.time(key: String): Long? = if (isNull(key)) null else getDouble(key).toLong()
    private fun JSONArray.objects(): List<JSONObject> = (0 until length()).map(::getJSONObject)

    // What the wearer does with an entry.

    fun hide(id: String) = done(call("coach.timeline.hide", JSONObject().put("id", id)))

    /** A thumb under a note, 1 or -1; the same one again takes it back. True when the page should ask whether to hear
     *  this kind less often. */
    fun rate(id: String, origin: String, value: Int): Boolean =
        call("coach.note.rate", JSONObject().put("id", id).put("origin", origin).put("value", value)).also(::done)?.optInt("ask") == 1

    fun lessOften(kind: String) = done(call("coach.note.lessOften", JSONObject().put("kind", kind)))

    /** The switch of one kind of note, read, or set with [on]. */
    fun noteKind(kind: String, on: Boolean? = null): Boolean =
        call("coach.note.kind", JSONObject().put("kind", kind).putOpt("on", on))?.optBoolean("on", true) ?: true

    /** Makes the conversation the note [id] stands in the open one, so the chat shows it there. */
    fun focus(id: String) { call("coach.note.focus", JSONObject().put("id", id)) }

    // What the coach writes; each may take one model call.

    /** Answers [question] under the note [id]; false when the coach cannot answer there and the chat takes it. */
    suspend fun answer(context: Context, id: String, question: String): Boolean {
        CoreCoach.configureFromStores(context)
        return call("coach.note.answer", JSONObject().put("id", id).put("question", question)).also(::done)?.optBoolean("able") ?: false
    }

    /** The morning note again over today's figures, only on request. */
    suspend fun rewrite(context: Context) {
        CoreCoach.configureFromStores(context)
        done(call("coach.note.rewrite", JSONObject()))
    }

    suspend fun explain(context: Context, key: String, title: String, figures: String) {
        CoreCoach.configureFromStores(context)
        done(call("coach.explain", JSONObject().put("key", key).put("title", title).put("figures", figures)))
    }

    /** What the notification of a note says; [workoutStart] for the one after a session. */
    data class Announcement(val id: String, val title: String, val body: String, val workoutStart: Long?)

    /**
     * Writes the note due now, after a workout or in the evening (`AICoachEngine.writeDueNote`): at most one per call and
     * three a day, never at night, never before the coach's first-use note was read. Null when nothing was written.
     */
    suspend fun writeDueNote(context: Context, bedtime: Long): Announcement? {
        if (!SwiftCore.available || !com.noop.ui.NoopPrefs.coachEnabled(context) || !CoreCoach.configureFromStores(context)) return null
        val out = call("coach.notes.run", JSONObject().put("bedtime", bedtime)) ?: return null
        if (out.optBoolean("wrote")) done(out)
        return out.optJSONObject("announce")?.let {
            Announcement(it.getString("id"), it.getString("title"), it.getString("body"), it.time("workoutStart"))
        }
    }

    /** Whether the coach's own note tells about the session starting at [start], so its summary stays silent
     *  (`ReportSummary`). [mayNotify]: a note may go out as a notification now. */
    suspend fun speaksAfter(context: Context, start: Long, mayNotify: Boolean): Boolean {
        if (!mayNotify || !SwiftCore.available || !com.noop.ui.NoopPrefs.coachEnabled(context) ||
            !CoreCoach.configureFromStores(context)) return false
        return call("coach.notes.speaks", JSONObject().put("start", start).put("mayNotify", true))?.optBoolean("speaks") ?: false
    }

    /** The coach's conversations moved outside these calls (the morning note): the page reads again. */
    fun changed() { revision.update { it + 1 } }

    private fun done(answer: JSONObject?) { if (answer != null) changed() }

    private fun call(op: String, args: JSONObject): JSONObject? =
        if (!SwiftCore.available) null
        else SwiftCore.call(op, args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { !it.has("error") }
}
