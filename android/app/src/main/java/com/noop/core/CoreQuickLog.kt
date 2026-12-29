package com.noop.core

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): logging with one tap away from the journal page (`QuickLog.swift` through `CoreQuickLog.swift`): what
 * the Log widget and the plus sheet offer, the write and its undo. The core decides what a tap means and that a tap
 * counts once; this carries it over and keeps the coffee card's own list beside it. Blocking; call off the main thread.
 */
object CoreQuickLog {
    const val WATER = "water"
    const val COFFEE = "caffeine"
    const val MOOD = "mood"

    data class Item(
        /** [outsideName]: what a widget calls it; a medicine is never named there. */
        val id: String, val name: String, val outsideName: String, val detail: String?, val symbol: String, val amount: Double?, val unit: String?,
        val steps: List<CoreJournal.Step>, val medication: Boolean, val active: Boolean, val loggedAt: Long?,
        val logged: Boolean, val tally: String?, val scale: Int?,
    )
    /** [morning]: "How did you sleep?" for last night, until it is answered or [morningUntil]. */
    data class Board(val day: String, val validUntil: Long, val items: List<Item>, val morning: Item? = null, val morningUntil: Long? = null)
    /** [change] is what an undo takes back, handed to the core as it came. */
    data class Receipt(val logged: Boolean, val day: String, val at: Long, val change: JSONObject)

    private fun call(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        return SwiftCore.call(op, args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { !it.has("error") }
    }
    private fun JSONObject.text(key: String): String? = if (isNull(key) || !has(key)) null else optString(key)
    private fun JSONObject.number(key: String): Double? = if (isNull(key) || !has(key)) null else optDouble(key).takeIf { !it.isNaN() }
    private fun JSONArray?.objects(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }

    /** Everything one tap can log now. Null when the core cannot be read. */
    fun board(context: Context): Board? {
        val args = CoreJournal.base(context)
        if (com.noop.ui.NoopPrefs.hydrationTracking(context)) args.put("waterUnits", com.noop.ui.UnitPrefs.system(context).raw)
        val o = call("journal.quickBoard", args) ?: return null
        fun item(i: JSONObject) = Item(i.optString("id"), i.optString("name"), i.optString("outsideName"), i.text("detail"), i.optString("symbol"), i.number("amount"), i.text("unit"),
                i.optJSONArray("steps").objects().map { CoreJournal.Step(it.optInt("value"), it.optString("emoji"), it.optString("word")) },
                i.optBoolean("medication"), i.optBoolean("active"), i.number("loggedAt")?.toLong(), i.optBoolean("logged"),
                i.text("tally"), i.number("scale")?.toInt())
        return Board(o.optString("day"), o.optLong("validUntil"), o.optJSONArray("items").objects().map(::item),
                     o.optJSONObject("morning")?.let(::item), o.number("morningUntil")?.toLong())
    }

    /**
     * The plus sheet as the core orders it (`PlusSheet`): [due] parts with the line that says why, the [blocks] after them,
     * the entries as id and name, and the last weigh-in in kilograms.
     */
    data class PlusSheet(val due: List<Pair<String, String>>, val blocks: List<String>, val frequent: List<Pair<String, String>>,
                         val more: List<Pair<String, String>>, val lastKg: Double?)

    /** What stands on the plus sheet now. The phone adds a running workout, the weigh-in reminder and whether water is tracked. */
    fun plusSheet(context: Context, workoutRunning: Boolean): PlusSheet? {
        val args = CoreJournal.base(context).put("workoutRunning", workoutRunning)
        if (com.noop.ui.NoopPrefs.hydrationTracking(context)) args.put("waterUnits", com.noop.ui.UnitPrefs.system(context).raw)
        if (com.noop.notif.BodyMeasurementReminder.dailyEnabled(context)) {
            args.put("weighMinutes", com.noop.notif.BodyMeasurementReminder.dailyMinutes(context))
                .put("weighDays", JSONArray(com.noop.notif.BodyMeasurementReminder.dailyWeekdays(context).toList()))
        }
        return call("journal.plusSheet", args)?.let(::plusSheet)
    }

    internal fun plusSheet(o: JSONObject): PlusSheet {
        fun entries(key: String) = o.optJSONArray(key).objects().map { it.optString("id") to it.optString("title") }
        return PlusSheet(o.optJSONArray("due").objects().map { it.optString("block") to it.optString("line") },
                         o.optJSONArray("blocks")?.let { a -> (0 until a.length()).map(a::optString) }.orEmpty(),
                         entries("frequent"), entries("more"), o.number("lastKg"))
    }

    /**
     * Stores one tap. [current] and [loggedAt] are the tile's token now and when it was last logged, so a tap on an
     * older drawing or a double tap stores nothing. Null when nothing could be stored; the same tap can be made again.
     */
    fun log(context: Context, id: String, token: String, amount: Double?, unit: String?, scale: Int?, current: String? = null,
            loggedAt: Long? = null): Receipt? {
        val o = call("journal.quickLog", CoreJournal.base(context).put("id", id).put("token", token).apply {
            amount?.let { put("amount", it) }; unit?.let { put("unit", it) }; scale?.let { put("scale", it) }
            current?.let { put("current", it) }; loggedAt?.let { put("loggedAt", it) }
        }) ?: return null
        val receipt = Receipt(o.optBoolean("logged"), o.optString("day"), o.optLong("at"), o.optJSONObject("change") ?: JSONObject())
        if (receipt.logged) when (id) {
            WATER -> com.noop.analytics.HydrationStore.listed(context, token, amount ?: 0.0, receipt.at, receipt.day)
            COFFEE -> com.noop.ui.addCaffeineIntake(context, receipt.at, amount?.toString(), id = token)
            // A mood fills in the day; one medication does not, so the evening reminder still comes.
            MOOD -> com.noop.notif.JournalReminder.noteLogged(context, receipt.day)
        }
        return receipt
    }

    /** Takes one tap back. False when the entry was changed since. */
    fun undo(context: Context, receipt: Receipt): Boolean =
        call("journal.undo", CoreJournal.base(context).put("change", receipt.change))?.optBoolean("ok") == true
}
