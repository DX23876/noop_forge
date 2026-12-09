package com.noop.core

import org.json.JSONObject

/**
 * Fork (DX23876), messages page step A: the app's one message list, as the shared core keeps it (`CoreMessages` in
 * NoopCore over `AppMessageInbox` and `AppMessageText`, the types the iPhone's `UpdateStore` uses). Kotlin stores the
 * list's JSON and draws it; the words, the episode id, the lifetimes and the budget kind all come from the core.
 * Pure (no database), so a call is cheap. Analysis migration required: no.
 */
object CoreMessages {
    /** One row of the page. [priority] is "urgent", "important", "progress" or "info"; [destination] a route key. */
    data class Row(
        val id: String, val kind: String, val title: String, val body: String, val topic: String,
        val priority: String, val destination: String?, val read: Boolean, val updatedAt: Long,
        /** "new", "week" or "older" (`AppMessageGroup`), and whether the coach wrote it. */
        val group: String = "new", val coach: Boolean = false,
    )

    /** What adding a message answers: the new list, its id and words, and the budget kind for `notify.decide`. */
    data class Posted(val inbox: String, val id: String, val isNew: Boolean, val title: String, val body: String,
                      val notifyKind: String?, val topic: String = "")

    data class Listed(val inbox: String, val rows: List<Row>, val unread: Int)

    private fun call(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        val json = SwiftCore.call(op, args.toString()) ?: return null
        return runCatching { JSONObject(json) }.getOrNull()?.takeIf { !it.has("error") }
    }

    private fun nowSec() = System.currentTimeMillis() / 1000

    /**
     * Adds [kind] to [inbox], or refreshes today's message of that kind. The strap kinds take their words from the
     * core and [numbers] (`pct`, `hours`, `left`, `needed`, `ageSeconds`); other kinds pass [title] and [body].
     */
    fun post(inbox: String?, kind: String, numbers: Map<String, Number> = emptyMap(), id: String? = null,
             title: String? = null, body: String? = null, now: Long = nowSec()): Posted? {
        val a = JSONObject().put("inbox", inbox ?: "").put("kind", kind).put("now", now)
            .put("numbers", JSONObject().apply { numbers.forEach { (k, v) -> put(k, v.toDouble()) } })
        id?.let { a.put("id", it) }
        title?.let { a.put("title", it) }
        body?.let { a.put("body", it) }
        val o = call("messages.post", a) ?: return null
        return Posted(o.optString("inbox"), o.optString("id"), o.optBoolean("isNew"), o.optString("title"),
                      o.optString("body"), if (o.isNull("notifyKind")) null else o.optString("notifyKind"),
                      o.optString("topic"))
    }

    /** What the page shows, newest first, with the expired ones gone from the returned list. */
    fun list(inbox: String?, now: Long = nowSec()): Listed? {
        val o = call("messages.list", JSONObject().put("inbox", inbox ?: "").put("now", now)) ?: return null
        val arr = o.optJSONArray("messages")
        val rows = (0 until (arr?.length() ?: 0)).mapNotNull { i ->
            val r = arr?.optJSONObject(i) ?: return@mapNotNull null
            Row(r.optString("id"), r.optString("kind"), r.optString("title"), r.optString("body"), r.optString("topic"),
                r.optString("priority"), if (r.isNull("destination")) null else r.optString("destination"),
                r.optBoolean("read"), r.optLong("updatedAt"), r.optString("group", "new"), r.optBoolean("coach"))
        }
        return Listed(o.optString("inbox"), rows, o.optInt("unread"))
    }

    private fun mark(op: String, inbox: String?, extra: JSONObject.() -> Unit): String? =
        call(op, JSONObject().put("inbox", inbox ?: "").put("now", nowSec()).apply(extra))?.optString("inbox")

    fun read(inbox: String?, id: String): String? = mark("messages.read", inbox) { put("id", id) }
    fun readAll(inbox: String?): String? = mark("messages.readAll", inbox) {}
    fun dismiss(inbox: String?, id: String): String? = mark("messages.dismiss", inbox) { put("id", id) }
    fun remove(inbox: String?, kind: String): String? = mark("messages.remove", inbox) { put("kind", kind) }

    /** The page's topics (`AppMessageTopics.all`), each with a switch for its notifications. */
    val topics = listOf("strap", "sleep", "body", "activity", "goals", "data", "coach")

    /** The key a topic's switch is kept under, the same on both phones (`AppMessageTopics.offKey`). */
    fun topicOffKey(topic: String) = "messages.topicOff.$topic"
}
