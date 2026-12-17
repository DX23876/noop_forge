package com.noop.notif

import org.json.JSONObject

/**
 * The conversation ledger for notifications (plan "lebendig", 2026-12-17), as the iPhone's `ConversationLedger.Book`:
 * one voice outside the app per moment, none once the app spoke inside. The rules are the core's; this only asks.
 * Call off the main thread.
 */
internal object ConversationGate {
    /** Records and returns whether [id] may go out as a notification now. */
    fun ask(id: String, kind: String, topic: String, moment: String, sort: String = "glance"): Boolean =
        call("conversation.ask", id, kind, topic, moment, sort)

    /** Whether [id] would be let through, without recording it. */
    fun peek(id: String, kind: String, topic: String, moment: String, sort: String = "glance"): Boolean =
        call("conversation.peek", id, kind, topic, moment, sort)

    private fun call(op: String, id: String, kind: String, topic: String, moment: String, sort: String): Boolean {
        if (!com.noop.core.SwiftCore.available) return true
        val args = JSONObject().put("id", id).put("kind", kind).put("topic", topic).put("moment", moment)
            .put("channel", "push").put("priority", 1).put("sort", sort)
            .put("today", java.time.LocalDate.now().toString())
        val json = com.noop.core.SwiftCore.call(op, args.toString()) ?: return true
        return runCatching { JSONObject(json).optBoolean("speak", true) }.getOrDefault(true)
    }
}
