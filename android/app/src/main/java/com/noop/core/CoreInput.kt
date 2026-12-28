package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import com.noop.ui.forge.TrainingStepPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** What was said, typed or printed, read by the core (`input.*`; core-input.md). Every answer is a proposal; nothing here is stored. */
object CoreInput {
    /** A word a reader found on a photo, with its place in pixels of the picture, y from its top, and the reader's confidence from 0 to 100. */
    data class Word(val text: String, val x: Double, val y: Double, val width: Double, val height: Double, val confidence: Double? = null, val page: Int = 0)

    /** A spoken set, from what the phone heard, best guess first. [lastSet] is a `NativeWorkoutSet` as it came. */
    suspend fun set(context: Context, heard: List<String>, pounds: Boolean, exerciseId: String? = null, lastSet: JSONObject? = null,
                    lastSetExerciseId: String? = null, recent: List<String>? = null): CoreAnswer =
        CoreAsk.ask(context, "input.set", args("alternatives" to heard, "unit" to if (pounds) "lb" else "kg", "exerciseId" to exerciseId, "lastSet" to lastSet,
            "lastSetExerciseId" to lastSetExerciseId, "recent" to recent))

    // A spoken set in the running workout (`SpokenSetSheet`): the proposal of a card goes back as it came.

    /** The words of the page; with [heard], what was understood at the row of [entry] too (`answer`: `cards`, `several`, `refusal`),
     *  read in the [language] it was listened to in. */
    suspend fun spoken(context: Context, heard: List<String>, entry: String? = null, chosen: String? = null, language: String? = null): CoreAnswer =
        logger(context, "input.spoken", args("alternatives" to heard, "entry" to entry, "chosen" to chosen, "language" to language))
    /** The `card` with a typed number; without one when it is none a set can have. */
    suspend fun spokenFill(context: Context, proposal: JSONObject, field: String, typed: String): CoreAnswer =
        logger(context, "input.spokenFill", args("proposal" to proposal, "field" to field, "typed" to typed))
    /** Puts the confirmed set into the open workout: `exercise`, `set`, and `isNew` when it was ticked off. */
    suspend fun spokenSave(context: Context, proposal: JSONObject, entry: String): CoreAnswer =
        logger(context, "training.spokenSave", args("proposal" to proposal, "entry" to entry), CoreAsk.Needs.Dismissed)
    /** The logger's own weight unit and steps come along; the unit may differ from the app's (`TrainingWeightUnit`). */
    private suspend fun logger(context: Context, op: String, given: JSONObject, vararg needs: CoreAsk.Needs): CoreAnswer = withContext(Dispatchers.IO) {
        val settings = TrainingStepPrefs.coreArgs(context)
        settings.keys().forEach { given.put(it, settings.get(it)) }
        CoreAsk.ask(context, op, given, *needs)
    }

    /** One line for anything. */
    suspend fun line(context: Context, text: String, pounds: Boolean): CoreAnswer = CoreAsk.ask(context, "input.line", args("text" to text, "pounds" to pounds))

    /** The line as cards (`QuickLineSheet`): `items` to keep, `cards` to draw and `leftover`, in the same order. [at]: the
     *  moment for whatever says no time itself. [language]: of the words, where the app wrote them and not the wearer. */
    suspend fun cards(context: Context, text: String, at: Long? = null, language: String? = null): CoreAnswer =
        CoreAsk.ask(context, "input.cards", args("text" to text).apply { at?.let { put("at", it) }; language?.let { put("lineLanguage", it) } })
    /** What the wearer chose or typed for one card: the new `item` and `card`, or a `refusal`. */
    suspend fun fill(context: Context, item: JSONObject, field: String, value: String): CoreAnswer =
        CoreAsk.ask(context, "input.fill", args("item" to item, "field" to field, "value" to value))
    /** Stores one card: `receipt`, or a `refusal`. Weight, food and workouts are the caller's. */
    suspend fun save(context: Context, item: JSONObject, token: String, deviceId: String): CoreAnswer =
        CoreAsk.ask(context, "input.save", args("item" to item, "token" to token, "deviceId" to deviceId))
    suspend fun undo(context: Context, receipt: JSONObject): Boolean =
        CoreAsk.ask(context, "input.undo", args("receipt" to receipt)).json?.optBoolean("ok") == true

    suspend fun lab(context: Context, text: String): CoreAnswer = CoreAsk.ask(context, "input.lab", args("text" to text))
    /** A photo wants two [readings] of the same sheet; with one, every value asks. */
    suspend fun lab(context: Context, readings: List<List<Word>>): CoreAnswer = CoreAsk.ask(context, "input.lab",
        args("readings" to json(readings)))
    private fun json(readings: List<List<Word>>) = JSONArray(readings.map { words -> JSONArray(words.map { w ->
        args("text" to w.text, "x" to w.x, "y" to w.y, "width" to w.width, "height" to w.height, "confidence" to w.confidence, "page" to w.page) }) })

    // The review of a report (`LabReportSheet`): the sheet goes back as it came.

    /** What was read as rows, notes and `words`. [readings]: every page recognised twice. Without anything it brings the words alone. */
    suspend fun report(context: Context, deviceId: String, readings: List<List<Word>>? = null, pages: Int = 0, demo: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "input.report", args("readings" to readings?.let(::json), "deviceId" to deviceId, "pages" to pages, "demo" to demo))
    suspend fun reportDay(context: Context, deviceId: String, sheet: JSONObject, day: String): CoreAnswer =
        CoreAsk.ask(context, "input.reportDay", args("sheet" to sheet, "day" to day, "deviceId" to deviceId))
    /** The row with the number the wearer typed; null when it is none a person can have. */
    suspend fun reportValue(context: Context, value: JSONObject, typed: String): JSONObject? =
        CoreAsk.ask(context, "input.reportValue", args("value" to value, "typed" to typed)).json?.optJSONObject("value")
    /** Stores the ticked rows: `receipt`, or a `refusal`. */
    suspend fun reportSave(context: Context, deviceId: String, sheet: JSONObject, ticked: Collection<String>): CoreAnswer =
        CoreAsk.ask(context, "input.reportSave", args("sheet" to sheet, "ticked" to ticked.toList(), "deviceId" to deviceId))
    suspend fun reportUndo(context: Context, receipt: JSONObject): Boolean =
        CoreAsk.ask(context, "input.reportUndo", args("receipt" to receipt)).json?.optBoolean("ok") == true
}
