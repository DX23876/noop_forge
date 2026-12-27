package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * The food additions of 2026-12-26 from the shared core (`CoreFoodMore.swift`): foods by nutrient, own nutrient
 * targets, what usually comes with a food, a pasted recipe, own charts and the printable report. Every rule runs in
 * Swift; this only turns the JSON into Kotlin values. Blocking; call off the main thread.
 */
object CoreFoodMore {
    data class RichRow(val item: CoreFood.Item, val amount: Double, val grams: Double, val portionLabel: String?)
    data class Companion(val item: CoreFood.Item, val grams: Double, val together: Int, val meals: Int)
    data class RecipeLine(val text: String, val item: CoreFood.Item, val grams: Double, val assumed: Boolean, val word: String,
                          val alternatives: List<CoreFood.Item>)
    data class Recipe(val name: String?, val servings: Double?, val lines: List<RecipeLine>, val unmatched: List<String>,
                      val withoutAmount: List<String>)
    /** One saved chart; [beside] is a nutrient's or a measure's key, null for a chart of one. */
    data class Chart(val id: String, val nutrient: String, val beside: String?, val days: Int)
    data class Charts(val charts: List<Chart>, val stored: String, val nutrients: List<String>, val measures: List<String>, val spans: List<Int>)
    data class ChartContent(val weekly: Boolean, val first: List<CoreRead.Point>, val second: List<CoreRead.Point>,
                            val firstMean: Double?, val secondMean: Double?, val incompleteDays: Int)
    data class Energy(val kcal: Double, val lowKcal: Double, val highKcal: Double,
                      /** Protein, carbohydrate and fat in grams and as a percentage of the energy, by nutrient key. */
                      val macros: List<Triple<String, Double, Double?>>)
    data class Weight(val firstDay: String, val firstKg: Double, val lastDay: String, val lastKg: Double)
    data class ReportFood(val name: String, val days: Int, val energyShare: Double)
    data class Report(val from: String, val to: String, val days: Int, val loggedDays: Int, val completeDays: Int, val energy: Energy?,
                      val nutrients: CoreFood.NutrientReport?, val foods: List<ReportFood>, val weight: Weight?, val estimatedShare: Double)

    private fun parse(text: String?): JSONObject? =
        text?.takeIf { it != "null" }?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { !it.has("error") }

    private fun call(op: String, args: JSONObject): JSONObject? = if (SwiftCore.available) parse(SwiftCore.call(op, args.toString())) else null

    private fun JSONObject.text(key: String): String? = if (isNull(key) || !has(key)) null else optString(key).ifEmpty { null }
    private fun JSONObject.number(key: String): Double? = if (isNull(key) || !has(key)) null else optDouble(key).takeIf { !it.isNaN() }
    private fun JSONObject.objects(key: String): List<JSONObject> {
        val array = optJSONArray(key) ?: return emptyList()
        return (0 until array.length()).mapNotNull { array.optJSONObject(it) }
    }
    private fun JSONObject.texts(key: String): List<String> {
        val array = optJSONArray(key) ?: return emptyList()
        return (0 until array.length()).map { array.optString(it) }
    }

    /** The foods with the most of [nutrient]; [per] is `portion`, `per100g` or `per100kcal`. */
    fun richest(nutrient: String, per: String, text: String): List<RichRow> =
        call("food.richest", JSONObject().put("nutrient", nutrient).put("per", per).put("text", text))?.objects("rows").orEmpty().mapNotNull {
            RichRow(CoreFood.item(it.optJSONObject("item") ?: return@mapNotNull null), it.optDouble("amount"), it.optDouble("grams"), it.text("portionLabel"))
        }

    /** What the wearer usually eats with the foods in the cart (core `FoodCompanions`). */
    fun companions(cart: List<String>, day: String, meal: String?): List<Companion> {
        val args = JSONObject().put("cart", JSONArray(cart)).put("day", day)
        meal?.let { args.put("meal", it) }
        return call("food.companions", args)?.objects("items").orEmpty().mapNotNull {
            Companion(CoreFood.item(it.optJSONObject("item") ?: return@mapNotNull null), it.optDouble("grams"), it.optInt("together"), it.optInt("meals"))
        }
    }

    /** The stored targets with [nutrient]'s set to what was typed, or taken back for an empty text; null for no number. */
    fun target(targets: String?, nutrient: String, atMost: Boolean, text: String): String? {
        val args = JSONObject().put("nutrient", nutrient).put("kind", if (atMost) "atMost" else "atLeast").put("text", text.trim())
        targets?.let { args.put("targets", it) }
        return call("food.target", args)?.optString("targets")
    }

    /** A pasted recipe read on the phone; nothing is written. */
    fun recipe(text: String): Recipe? = call("food.recipeText", JSONObject().put("text", text))?.let { json ->
        Recipe(json.text("name"), json.number("servings"), json.objects("lines").mapNotNull { line ->
            RecipeLine(line.optString("text"), CoreFood.item(line.optJSONObject("item") ?: return@mapNotNull null), line.optDouble("grams"),
                       line.optBoolean("assumed"), line.optString("word"), line.objects("alternatives").map(CoreFood::item))
        }, json.texts("unmatched"), json.texts("withoutAmount"))
    }

    /** Keeps the checked recipe as a pot. */
    fun saveRecipe(name: String, servings: Double, lines: List<Pair<CoreFood.Item, Double>>, cookedGrams: Double?): Boolean {
        val items = JSONArray()
        lines.forEach { (item, grams) -> items.put(JSONObject().put("item", item.json).put("grams", grams)) }
        val args = JSONObject().put("name", name).put("servings", servings).put("items", items)
        cookedGrams?.let { args.put("cookedGrams", it) }
        return call("food.recipeTextSave", args)?.has("pot") == true
    }

    /** The saved charts, after adding or removing one. A chart's id is also how it is stored. */
    fun charts(stored: String?, add: String? = null, remove: String? = null): Charts? {
        val args = JSONObject()
        stored?.let { args.put("stored", it) }; add?.let { args.put("add", it) }; remove?.let { args.put("remove", it) }
        val json = call("food.charts", args) ?: return null
        val spans = json.optJSONArray("spans") ?: JSONArray()
        return Charts(json.objects("charts").map { Chart(it.optString("id"), it.optString("nutrient"), it.text("beside"), it.optInt("days")) },
                      json.optString("stored"), json.texts("nutrients"), json.texts("measures"), (0 until spans.length()).map { spans.optInt(it) })
    }

    fun chart(id: String, today: String): ChartContent? =
        call("food.chart", JSONObject().put("chart", id).put("today", today))?.let { json ->
            fun points(key: String) = json.objects(key).map { CoreRead.Point(it.optString("day"), it.optDouble("value")) }
            ChartContent(json.optBoolean("weekly"), points("first"), points("second"), json.number("firstMean"), json.number("secondMean"),
                         json.optInt("incompleteDays"))
        }

    fun report(days: Int, today: String, sex: String, age: Int, weightKg: Double?, heightCm: Double?, energyKcal: Double?, targets: String?): Report? {
        val args = JSONObject().put("days", days).put("today", today).put("sex", sex).put("age", age)
        weightKg?.let { args.put("weightKg", it) }; heightCm?.let { args.put("heightCm", it) }
        energyKcal?.let { args.put("energyKcal", it) }; targets?.let { args.put("targets", it) }
        val json = call("food.report", args) ?: return null
        val energy = json.optJSONObject("energy")?.let { e ->
            Energy(e.optDouble("kcal"), e.optDouble("lowKcal"), e.optDouble("highKcal"),
                   listOf(Triple("protein_g", "proteinG", "proteinPercent"), Triple("carbs_g", "carbsG", "carbsPercent"),
                          Triple("fat_g", "fatG", "fatPercent")).mapNotNull { (key, grams, percent) -> e.number(grams)?.let { Triple(key, it, e.number(percent)) } })
        }
        val weight = json.optJSONObject("weight")?.let { Weight(it.optString("firstDay"), it.optDouble("firstKg"), it.optString("lastDay"), it.optDouble("lastKg")) }
        return Report(json.optString("from"), json.optString("to"), json.optInt("days"), json.optInt("loggedDays"), json.optInt("completeDays"),
                      energy, CoreFood.report(json.optJSONObject("nutrients")),
                      json.objects("foods").map { ReportFood(it.optString("name"), it.optInt("days"), it.optDouble("energyShare")) },
                      weight, json.optDouble("estimatedShare", 0.0))
    }
}
