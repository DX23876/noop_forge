package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Supplements, food planned ahead and the usual foods of a meal (2026-12-27) from the shared core
 * (`FoodSupplements`, `FoodPlan`, `FoodUsual`). Every rule runs in Swift; this only turns the JSON into Kotlin
 * values. Blocking; call off the main thread.
 */
object CoreFoodAhead {
    /** One product with what was taken of it on the day; [listed] is false when the product was deleted since. With
     *  [onMedicationList] the medication list asks for it, so the row only shows it. */
    data class Supplement(val id: String, val name: String, val doseLabel: String?, val perDose: Map<String, Double>, val doses: Double,
                          val listed: Boolean, val onMedicationList: Boolean = false)
    /** The day's products; [offersAll] when "All taken" saves taps (core `FoodSupplements.offersAll`). */
    data class SupplementDay(val rows: List<Supplement> = emptyList(), val offersAll: Boolean = false)
    /** One time something was taken, with the amounts of its label, for Health Connect. */
    data class Intake(val id: String, val name: String, val takenAt: Long, val totals: Map<String, Double>)
    /** A unit an amount can be typed in; [perStored] of it make one of the stored unit. */
    data class AmountUnit(val name: String, val perStored: Double)
    data class Field(val nutrient: String, val units: List<AmountUnit>)
    data class Preset(val nutrient: String, val amount: Double)
    data class Form(val fields: List<Field>, val presets: List<Preset>)
    /** One typed amount: the nutrient, the text as typed and the index of its unit. */
    data class Typed(val nutrient: String, val text: String, val unit: Int)

    data class Item(val id: String, val name: String, val brand: String?, val grams: Double, val portionLabel: String?, val kcal: Double?)
    data class Meal(val kind: String, val items: List<Item>, val kcal: Double?)
    data class Later(val day: String, val foods: Int, val kcal: Double)
    /** [canEat] is false for a day ahead: tomorrow's breakfast has not been eaten. */
    data class Plan(val meals: List<Meal>, val ahead: List<Later>, val kcal: Double, val canEat: Boolean)

    data class Usual(val item: CoreFood.Item, val grams: Double, val days: Int)
    data class UsualFoods(val kind: String, val items: List<Usual>)

    /** The core's `FoodPlan.daysAhead` and `FoodUsual.windowDays`. */
    const val DAYS_AHEAD = 14
    const val USUAL_WINDOW = 60

    private fun call(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        val text = SwiftCore.call(op, args.toString())?.takeIf { it != "null" } ?: return null
        return runCatching { JSONObject(text) }.getOrNull()?.takeIf { !it.has("error") }
    }

    private fun JSONObject.text(key: String): String? = if (isNull(key) || !has(key)) null else optString(key).ifEmpty { null }
    private fun JSONObject.number(key: String): Double? = if (isNull(key) || !has(key)) null else optDouble(key).takeIf { !it.isNaN() }
    private fun JSONObject.objects(key: String): List<JSONObject> {
        val array = optJSONArray(key) ?: return emptyList()
        return (0 until array.length()).mapNotNull { array.optJSONObject(it) }
    }
    private fun numbers(json: JSONObject?): Map<String, Double> =
        json?.let { o -> o.keys().asSequence().associateWith { o.optDouble(it) }.filterValues { !it.isNaN() } } ?: emptyMap()

    // Supplements

    fun supplements(day: String): SupplementDay {
        val json = call("food.supplements", JSONObject().put("day", day)) ?: return SupplementDay()
        return SupplementDay(json.objects("rows").map {
            Supplement(it.optString("id"), it.optString("name"), it.text("doseLabel"), numbers(it.optJSONObject("perDose")), it.optDouble("doses", 0.0),
                       it.optBoolean("listed", true), it.optBoolean("onMedicationList"))
        }, json.optBoolean("offersAll"))
    }

    /** What the edit page offers: the nutrients in their order with the units of each, and the usual sizes. */
    fun form(): Form? = call("food.supplementForm", JSONObject())?.let { json ->
        Form(json.objects("fields").map { field ->
            Field(field.optString("nutrient"), field.objects("units").map { AmountUnit(it.optString("name"), it.optDouble("perStored")) })
        }, json.objects("presets").map { Preset(it.optString("nutrient"), it.optDouble("amount")) })
    }

    /** Keeps a product; false when a name or every amount is missing, or one is no number. */
    fun saveSupplement(id: String?, name: String, doseLabel: String, amounts: List<Typed>): Boolean {
        val array = JSONArray()
        amounts.forEach { array.put(JSONObject().put("nutrient", it.nutrient).put("text", it.text).put("unit", it.unit)) }
        val args = JSONObject().put("name", name).put("doseLabel", doseLabel).put("amounts", array)
        id?.let { args.put("id", it) }
        return call("food.supplementSave", args)?.has("id") == true
    }

    fun deleteSupplement(id: String) { call("food.supplementDelete", JSONObject().put("id", id)) }
    private fun intakes(json: JSONObject?): List<Intake> = json?.objects("intakes").orEmpty().map {
        Intake(it.optString("id"), it.optString("name"), it.optLong("takenAt"), numbers(it.optJSONObject("totals")))
    }

    /** One dose; with [onlyFirst] nothing is added when something of it was taken that day. Answers what it added. */
    fun take(id: String, day: String, onlyFirst: Boolean): List<Intake> =
        intakes(call("food.supplementTake", JSONObject().put("id", id).put("day", day).put("onlyFirst", onlyFirst)))
    /** One dose of everything still open that day. */
    fun takeAll(day: String): List<Intake> = intakes(call("food.supplementTakeAll", JSONObject().put("day", day)))
    /** Takes back the day's doses of a product and answers the ids of the removed intakes. */
    fun untake(id: String, day: String): List<String> =
        call("food.supplementUntake", JSONObject().put("id", id).put("day", day))?.optJSONArray("ids")
            ?.let { ids -> (0 until ids.length()).map { ids.optString(it) } }.orEmpty()

    // Food planned ahead

    fun plan(day: String): Plan? = call("food.ahead", JSONObject().put("day", day))?.let { json ->
        Plan(json.objects("meals").map { meal ->
            Meal(meal.optString("kind"), meal.objects("items").map {
                Item(it.optString("id"), it.optString("name"), it.text("brand"), it.optDouble("grams"), it.text("portionLabel"), it.number("kcal"))
            }, meal.number("kcal"))
        }, json.objects("ahead").map { Later(it.optString("day"), it.optInt("foods"), it.optDouble("kcal", 0.0)) },
             json.optDouble("kcal", 0.0), json.optBoolean("canEat"))
    }

    private fun add(day: String, meal: String, args: JSONObject): Boolean =
        call("food.aheadAdd", args.put("day", day).put("meal", meal))?.optBoolean("ok") == true

    fun planCart(lines: List<CoreFood.CartLine>, day: String, meal: String): Boolean =
        add(day, meal, JSONObject().put("items", CoreFood.cartJson(lines)))

    /** Logged foods again on another day. */
    fun planEntries(ids: List<String>, day: String, meal: String): Boolean = add(day, meal, JSONObject().put("ids", JSONArray(ids)))

    fun planSaved(id: String, day: String, meal: String): Boolean = add(day, meal, JSONObject().put("savedId", id))

    fun change(id: String, day: String, grams: Double) { call("food.aheadChange", JSONObject().put("id", id).put("day", day).put("grams", grams)) }
    fun remove(ids: List<String>) { call("food.aheadRemove", JSONObject().put("ids", JSONArray(ids))) }

    /** Planned foods logged as eaten; the entries come back for Health Connect. */
    fun eat(ids: List<String>, coach: Boolean, fillGaps: Boolean): List<CoreFood.Entry> =
        call(if (coach) "coach.foodAheadEat" else "food.aheadEat", JSONObject().put("ids", JSONArray(ids)).put("fillGaps", fillGaps))
            ?.let { CoreFood.entriesOf(it) } ?: emptyList()

    // Usual foods

    /** What the wearer usually eats at a meal, that of the hour at [atEpoch] when [meal] is null. */
    fun usual(day: String, meal: String?, atEpoch: Long): UsualFoods? {
        val args = JSONObject().put("day", day).put("at", atEpoch)
        meal?.let { args.put("meal", it) }
        return call("food.usual", args)?.let { json ->
            UsualFoods(json.optString("kind"), json.objects("items").mapNotNull {
                Usual(CoreFood.item(it.optJSONObject("item") ?: return@mapNotNull null), it.optDouble("grams"), it.optInt("days"))
            })
        }
    }
}
