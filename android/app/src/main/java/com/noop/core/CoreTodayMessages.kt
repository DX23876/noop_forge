package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Today's one message card from the shared core (`CoreTodayMessages` in NoopCore over `TodayMessages` and
 * `MessageStack`), the same order, times, words and pictures the iPhone's card has. Kotlin hands in what the phone
 * found and keeps the message list and the card's state; every rule is the core's. Pure (no database); call it off the
 * main thread all the same. Analysis migration required: no.
 */
object CoreTodayMessages {
    /** The preference the card's state is kept under (`MessageStack.stateKey`), the same as the iPhone's. */
    const val STATE_KEY = "today.messages"

    /** One card, ready to draw (`TodayMessages.Card`); [raw] is what goes back when it is read. */
    data class Card(
        val id: String, val kind: String, val title: String, val body: String,
        /** "charge", "effort", "rest", "coach", "strap" or "none". */
        val speaker: String,
        val warning: Boolean, val picture: String?, val page: String?, val action: String?, val actionTitle: String?,
        val time: String,
        /** "2 more", null for the last one. */
        val more: String?,
        /** What a screen reader reads first: "Message 1 of 3". */
        val position: String,
        val opens: Boolean,
        /** Its id in the list of messages, when it stands there. */
        val inbox: String?,
        /** Every word is shown, however long: a warning, and what a tap does not open anywhere. */
        val full: Boolean,
        val topic: String?,
        /** The figure says it where one was chosen (`MessageKinds.figureSays`). */
        val spoken: Boolean,
        val raw: String,
    )

    /** The words the card needs beside a message (`TodayMessages.Words`). */
    data class Words(val warning: String, val done: String, val next: String, val open: String, val undo: String,
                     val lessOften: String, val turnOff: String, val moved: String)

    data class Settled(val inbox: String, val state: String, val cards: List<Card>, val words: Words)

    private fun call(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        val json = SwiftCore.call(op, args.toString()) ?: return null
        return runCatching { JSONObject(json) }.getOrNull()?.takeIf { !it.has("error") }
    }

    /**
     * The cards to show now. [found] is what the phone has to say (`CoreTodayMessages.Found` in the core). [holding] is
     * the card the wearer is looking at: it stays in front, unless nobody touched it for a moment ([quiet]); with [reading], a
     * screen reader that may be at it, only a warning comes before it. [sex] is only what the wearer entered themselves,
     * null otherwise, and [pictures] the names of the pictures the app carries. While the parts of today are not read
     * yet (`readFor`) there are no cards and nothing changes.
     */
    fun settle(found: JSONObject, inbox: String?, state: String?, holding: String?, bedtimeMinute: Int?, wakeMinute: Int?, region: String?,
               sex: String?, pictures: Collection<String>, quiet: Boolean = false, reading: Boolean = false): Settled? {
        val args = JSONObject().put("now", System.currentTimeMillis() / 1000.0).put("inbox", inbox ?: "")
            .put("state", state ?: "").put("found", found).put("pictures", JSONArray(pictures))
            .put("quiet", quiet).put("reading", reading)
        holding?.let { args.put("holding", it) }
        bedtimeMinute?.let { args.put("bedtimeMinute", it) }
        wakeMinute?.let { args.put("wakeMinute", it) }
        region?.takeIf { it.isNotEmpty() }?.let { args.put("region", it) }
        sex?.let { args.put("sex", it) }
        return call("messages.today", args)?.let(::settled)
    }

    internal fun settled(o: JSONObject): Settled? = runCatching {
        val a = o.getJSONArray("cards")
        val w = o.getJSONObject("words")
        Settled(o.getString("inbox"), o.getString("state"), (0 until a.length()).map { card(a.getJSONObject(it)) },
                Words(w.getString("warning"), w.getString("done"), w.getString("next"), w.getString("open"), w.getString("undo"),
                      w.getString("lessOften"), w.getString("turnOff"), w.getString("moved")))
    }.getOrNull()

    private fun card(o: JSONObject): Card {
        fun opt(k: String) = if (o.isNull(k)) null else o.optString(k).ifEmpty { null }
        return Card(o.getString("id"), o.getString("kind"), o.optString("title"), o.optString("body"), o.optString("speaker"),
                    o.optBoolean("warning"), opt("picture"), opt("page"), opt("action"), opt("actionTitle"), o.optString("time"),
                    opt("more"), o.optString("position"), o.optBoolean("opens"), opt("inbox"), o.optBoolean("full"), opt("topic"), o.optBoolean("spoken"),
                    o.toString())
    }

    /** Put away or opened: the message list and the card's state as they are to be kept. */
    fun read(card: Card, inbox: String?, state: String?): Pair<String, String>? = mark("messages.todayRead", card, inbox, state)

    /** "Undo" after a swipe. */
    fun unread(card: Card, inbox: String?, state: String?): Pair<String, String>? = mark("messages.todayUnread", card, inbox, state)

    /**
     * What the strap and the body say, for the messages about them (`AppMessageFacts` in the core). A reading counts only
     * while the strap is connected, and "worn" only with a pulse behind it; null says "not known" and changes nothing.
     */
    fun facts(live: com.noop.ble.LiveState?, hoursLeft: Double? = null, illness: Boolean? = null,
              pulse: Boolean = live?.heartRate != null): JSONObject = JSONObject().apply {
        if (live != null) {
            put("connected", live.connected)
            if (live.connected) {
                live.batteryPct?.let { put("battery", Math.round(it).toInt()) }
                live.charging?.let { put("charging", it) }
                if (pulse) put("worn", live.worn)
            }
        }
        hoursLeft?.let { put("hoursLeft", it) }
        illness?.let { put("illness", it) }
    }

    /** Asks the messages about [facts] while Today is closed: the list, and the kinds that no longer hold. */
    fun ask(facts: JSONObject, inbox: String?): Pair<String, List<String>>? {
        val o = call("messages.todayFacts", JSONObject().put("now", System.currentTimeMillis() / 1000.0).put("inbox", inbox ?: "")
            .put("facts", facts)) ?: return null
        val a = o.optJSONArray("ended") ?: JSONArray()
        return o.optString("inbox") to (0 until a.length()).map { a.getString(it) }
    }

    /** "Wake time is right" was answered: its message leaves the list. */
    fun wakeConfirmed(inbox: String?): String? =
        call("messages.todayWake", JSONObject().put("inbox", inbox ?: "").put("state", ""))?.optString("inbox")

    private fun mark(op: String, card: Card, inbox: String?, state: String?): Pair<String, String>? {
        val o = call(op, JSONObject().put("now", System.currentTimeMillis() / 1000.0).put("inbox", inbox ?: "")
            .put("state", state ?: "").put("card", JSONObject(card.raw))) ?: return null
        return o.optString("inbox") to o.optString("state")
    }

    /** The names of every picture a message may stand with (`MessagePictures`), to look for among the app's own. */
    fun pictureNames(): List<String> {
        val a = call("messages.todayPictures", JSONObject())?.optJSONArray("names") ?: return emptyList()
        return (0 until a.length()).map { a.getString(it) }
    }
}
