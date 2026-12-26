package com.noop.core

import org.json.JSONObject

/** The Data page's permissions with what each is for, from the shared core (`pages.permissions`, `AppPermissions`). Blocking. */
object CorePermissions {
    class Row(val id: String, val title: String, val purpose: String)
    class Table(val heading: String, val note: String, val states: Map<String, String>, val rows: List<Row>)

    fun read(): Table? {
        val o = CoreMath.call("pages.permissions", JSONObject()) ?: return null
        val states = o.getJSONObject("states")
        val rows = o.getJSONArray("rows")
        return Table(o.getString("heading"), o.getString("note"), states.keys().asSequence().associateWith(states::getString),
                     (0 until rows.length()).map(rows::getJSONObject).map { Row(it.getString("id"), it.getString("title"), it.getString("purpose")) })
    }
}
