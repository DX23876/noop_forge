package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** The medication plan and what the journal knows of it (`medications.*`; core-round-b.md, 2, and core-gaps.md, 1). */
object CoreMedications {
    enum class Answer { taken, skipped, open }
    /** One dose of a day, by its [minute] after midnight. */
    data class Dose(val medicationId: String, val day: String, val minute: Int)

    suspend fun state(context: Context): CoreAnswer = CoreAsk.ask(context, "medications.state")
    suspend fun days(context: Context, to: String, count: Int): CoreAnswer = CoreAsk.ask(context, "medications.days", args("to" to to, "count" to count))

    /**
     * [entry]: `id` to change one, `name`, `note`, `times` (minutes after midnight), `weekdays`, `startDay`, `endDay`, `remind`.
     * With `id` a missing key stays and `JSONObject.NULL` clears.
     */
    suspend fun save(context: Context, entry: JSONObject): CoreAnswer = CoreAsk.ask(context, "medications.save", entry)
    suspend fun delete(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "medications.delete", args("id" to id))
    suspend fun answer(context: Context, doses: List<Dose>, answer: Answer): CoreAnswer = CoreAsk.ask(context, "medications.answer", given(doses, answer))

    /** The same for the button of a reminder, on a background thread of the receiver. */
    fun answerNow(context: Context, doses: List<Dose>, answer: Answer): CoreAnswer = CoreAsk.now(context, "medications.answer", given(doses, answer))

    /** What the switch says: off, nothing is reminded of and the journal asks for its medicines again. Blocking, as [reminders]. */
    fun setOn(context: Context, on: Boolean): CoreAnswer = CoreAsk.now(context, "medications.setOn", args("on" to on))

    /** The last [count] days up to today, for the scheduler. Blocking, as [reminders]. */
    fun daysNow(context: Context, count: Int): CoreAnswer = CoreAsk.now(context, "medications.days", args("count" to count))

    /** The reminders of the next [days], 14 at most. Blocking: the scheduler runs on a thread of its own. */
    fun reminders(context: Context, days: Int = 14): CoreAnswer = CoreAsk.now(context, "medications.reminders", args("days" to days))

    /** The medicines the journal knows and the list does not. */
    suspend fun journal(context: Context, language: String): CoreAnswer = CoreAsk.ask(context, "medications.journal", args("lang" to language))

    /** [found] is one of `journal`'s as it came; [entry] what [save] takes. */
    suspend fun takeOver(context: Context, found: JSONObject, entry: JSONObject): CoreAnswer {
        for (key in listOf("behaviourId", "amount", "unit")) if (found.has(key) && !found.isNull(key)) entry.put(key, found.get(key))
        return CoreAsk.ask(context, "medications.takeOver", entry)
    }

    private fun given(doses: List<Dose>, answer: Answer): JSONObject =
        args("doses" to doses.map { args("medicationId" to it.medicationId, "day" to it.day, "minute" to it.minute) }, "answer" to answer.name)
}
