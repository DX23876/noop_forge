package com.noop.core

import org.json.JSONObject

/**
 * Where the imported WHOOP scores end and the ones calculated here begin (`trends.importEnd`, the Swift
 * `ImportedHistoryEnd`). Blocking; call off the main thread.
 */
object CoreImportedHistoryEnd {
    /** The first calculated day (`yyyy-MM-dd`) by series ("recovery", "strain", "rest"); empty when no line is due. */
    fun read(): Map<String, String> {
        if (!SwiftCore.available) return emptyMap()
        val o = SwiftCore.call("trends.importEnd", "{}")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return emptyMap()
        return listOf("recovery", "strain", "rest").mapNotNull { key ->
            o.optString(key).takeIf { it.isNotEmpty() }?.let { key to it }
        }.toMap()
    }
}
