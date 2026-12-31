package com.noop.core

import android.content.Context
import com.noop.ui.NoopPrefs
import com.noop.ui.UnitPrefs
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): "All metrics" from the shared core (`CoreMetricExplorer`): the catalogue by category under the search
 * and both filters, with each measure's latest reading and what stands behind it. Blocking; call off the main thread.
 */
object CoreMetricExplorer {
    data class Filter(val id: String, val label: String)
    data class Row(val key: String, val source: String, val title: String, val unit: String, val decimals: Int,
                   val higherIsBetter: Boolean?, val sources: String, val latest: String?, val day: String?,
                   val basis: String?, val hasData: Boolean, val category: String)
    data class Category(val id: String, val name: String, val rows: List<Row>)
    data class Page(val categories: List<Category>, val filters: List<Filter>, val withDataLabel: String)

    fun page(context: Context, query: String, source: String, withData: Boolean): Page? {
        if (!SwiftCore.available) return null
        val sunday = NoopPrefs.of(context).getString("training.weekStartsOn", null) == "sunday"
        val args = JSONObject().put("query", query).put("source", source).put("withData", withData)
            .put("system", UnitPrefs.system(context).raw).put("temperature", UnitPrefs.temperature(context).raw)
            .put("effortScale", UnitPrefs.effortScale(context).raw).put("firstWeekday", if (sunday) 1 else 2)
        return parse(SwiftCore.call("metric.explorer", args.toString()) ?: return null)
    }

    /** Every stored day of one entry, ascending. */
    fun series(key: String, source: String): List<Pair<String, Double>> = runCatching {
        val raw = SwiftCore.call("metric.explorerSeries", JSONObject().put("key", key).put("source", source).toString())
            ?: return emptyList()
        JSONArray(raw).objects().map { it.getString("day") to it.getDouble("value") }
    }.getOrDefault(emptyList())

    internal fun parse(json: String): Page? = runCatching {
        val o = JSONObject(json)
        if (o.has("error")) return null
        fun JSONObject.text(name: String) = if (isNull(name)) null else getString(name)
        Page(
            categories = o.getJSONArray("categories").objects().map { c ->
                val id = c.getString("id")
                Category(id, c.getString("name"), c.getJSONArray("rows").objects().map { r ->
                    Row(r.getString("key"), r.getString("source"), r.getString("title"), r.getString("unit"),
                        r.getInt("decimals"), if (r.isNull("higherIsBetter")) null else r.getBoolean("higherIsBetter"),
                        r.getString("sources"), r.text("latest"), r.text("day"), r.text("basis"), r.getBoolean("hasData"), id)
                })
            },
            filters = o.getJSONArray("filters").objects().map { Filter(it.getString("id"), it.getString("label")) },
            withDataLabel = o.getString("withDataLabel"),
        )
    }.getOrNull()

    private fun JSONArray.objects(): List<JSONObject> = (0 until length()).map { getJSONObject(it) }
}
