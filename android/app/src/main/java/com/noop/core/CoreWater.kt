package com.noop.core

import android.content.Context
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * Amounts of water in the wearer's unit (core `WaterUnits`, `WaterText`): unit, rounding, quick amounts and words are the
 * iPhone's. Stored amounts stay in millilitres. Pure and quick, so a page may ask while it is drawn, remembered.
 */
object CoreWater {
    /**
     * An amount as it is written: [value] and [unit] apart for a tile, together in [text], in full words in [spoken].
     * [number] and [decimals] are for a figure that counts up.
     */
    data class Figure(val value: String, val unit: String, val text: String, val spoken: String, val number: Double, val decimals: Int,
                      /** The share of the goal it was asked with, cut off: 100 only once it is reached. */
                      val percent: Int? = null) {
        /** A number on its way to this one, written with the same decimals. */
        fun counting(at: Double): String = String.format(java.util.Locale.getDefault(), "%.${decimals}f", at)
    }

    private fun call(op: String, units: UnitSystem, args: JSONObject = JSONObject()): JSONObject? =
        if (!SwiftCore.available) null
        else SwiftCore.call(op, args.put("units", units.raw).toString())?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { !it.has("error") }

    private fun figure(op: String, ml: Double, units: UnitSystem, goalMl: Double? = null): Figure =
        call(op, units, JSONObject().put("ml", ml).putOpt("goalMl", goalMl))?.let {
            Figure(it.optString("value"), it.optString("unit"), it.optString("text"), it.optString("spoken"), it.optDouble("number"), it.optInt("decimals"),
                   if (it.has("percent")) it.optInt("percent") else null)
        } ?: ml.roundToInt().let { Figure("$it", "ml", "$it ml", "$it ml", it.toDouble(), 0) }

    /** One drink: "250 ml", "8 fl oz". */
    fun drink(ml: Double, units: UnitSystem): Figure = figure("water.drink", ml, units)

    /** A day's water, its goal or an average: "1.3 L", "44 fl oz". With [goalMl], the goal it stands beside, it reads as
     *  the goal only once that is reached. */
    fun total(ml: Double, units: UnitSystem, goalMl: Double? = null): Figure = figure("water.total", ml, units, goalMl)

    /** The day against its goal: "1.2 / 3.2 L", "41 / 108 fl oz". */
    fun card(ml: Double, goalMl: Int, units: UnitSystem): String =
        call("water.card", units, JSONObject().put("ml", ml).put("goalMl", goalMl))?.optString("text") ?: "${ml.roundToInt()} / $goalMl ml"

    /** One button of the water page; [vessel] is "sip", "cup", "glass" or "bottle". */
    data class Amount(val vessel: String, val name: String, val ml: Int)

    /** The buttons, the line with their amounts, and the [largest] amount the field takes, in [unit]. */
    data class Quick(val amounts: List<Amount>, val line: String, val cupMl: Int, val bottleMl: Int, val largest: String, val unit: String)

    fun quick(units: UnitSystem): Quick = call("water.quick", units)?.let { o ->
        val a = o.getJSONArray("amounts")
        Quick((0 until a.length()).map { a.getJSONObject(it).run { Amount(getString("id"), getString("name"), getInt("ml")) } },
              o.getString("line"), o.getInt("cupMl"), o.getInt("bottleMl"), o.getString("largest"), o.getString("unit"))
    } ?: Quick(emptyList(), "", 250, 500, "3000 ml", "ml")

    fun quick(context: Context): Quick = quick(UnitPrefs.system(context))

    /** A typed whole number in the wearer's unit as millilitres; null when it cannot be logged. */
    fun typed(text: String, units: UnitSystem): Int? {
        val amount = text.trim().toIntOrNull() ?: return null
        return call("water.typed", units, JSONObject().put("amount", amount))?.takeIf { it.has("ml") }?.optInt("ml")
    }
}
