package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** The sober counter (`sober.*`; core-round-b.md, 1). Refusals: `noticeDue` until `noticeConfirmed` is true. */
object CoreSober {
    suspend fun choices(context: Context): CoreAnswer = CoreAsk.ask(context, "sober.choices")
    suspend fun state(context: Context): CoreAnswer = CoreAsk.ask(context, "sober.state")

    /** [entry]: `kind`, `customName`, `goal`, `since`, `moneyPerWeek`, `currency`, `minutesPerWeek`, `usualPerWeek`, `limitPerWeek`, `noticeConfirmed`. */
    suspend fun start(context: Context, entry: JSONObject): CoreAnswer = CoreAsk.ask(context, "sober.start", entry)
    suspend fun detail(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "sober.detail", args("id" to id))
    suspend fun relapse(context: Context, id: String, at: Long? = null, trigger: String? = null, note: String? = null): CoreAnswer =
        CoreAsk.ask(context, "sober.relapse", args("id" to id, "at" to at, "trigger" to trigger, "note" to note))
    suspend fun undoRelapse(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "sober.undoRelapse", args("id" to id))
    suspend fun pause(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "sober.pause", args("id" to id))
    suspend fun end(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "sober.end", args("id" to id))
    suspend fun resume(context: Context, id: String, stayedWithout: Boolean, noticeConfirmed: Boolean): CoreAnswer =
        CoreAsk.ask(context, "sober.resume", args("id" to id, "stayedWithout" to stayedWithout, "noticeConfirmed" to noticeConfirmed))
    suspend fun setSince(context: Context, id: String, since: Long): CoreAnswer = CoreAsk.ask(context, "sober.setSince", args("id" to id, "since" to since))

    /** [change] holds only what changes; `JSONObject.NULL` clears a value. */
    suspend fun edit(context: Context, id: String, change: JSONObject): CoreAnswer = CoreAsk.ask(context, "sober.edit", change.put("id", id))

    /** [strength] 1 to 5; [entryId] changes one that is there. */
    suspend fun urge(context: Context, id: String, strength: Int, entryId: String? = null, at: Long? = null, trigger: String? = null,
                     helped: String? = null, note: String? = null): CoreAnswer =
        CoreAsk.ask(context, "sober.urge", args("id" to id, "entryId" to entryId, "at" to at, "strength" to strength, "trigger" to trigger, "helped" to helped, "note" to note))
    suspend fun use(context: Context, id: String, amount: Double, at: Long? = null, note: String? = null): CoreAnswer =
        CoreAsk.ask(context, "sober.use", args("id" to id, "at" to at, "amount" to amount, "note" to note))
    suspend fun removeEntry(context: Context, id: String, entryId: String): CoreAnswer = CoreAsk.ask(context, "sober.removeEntry", args("id" to id, "entryId" to entryId))
    suspend fun delete(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "sober.delete", args("id" to id))

    /** The card on Today: `title` only with the lock on, `rows` (`id`, `name`, `figure`) and one `note` while there is no figure. */
    suspend fun tile(context: Context, privacyLock: Boolean): CoreAnswer = CoreAsk.ask(context, "sober.tile", args("privacyLock" to privacyLock))

    /** The only words for a message, a widget and the lock screen. Blocking: a worker or a receiver's own thread asks it. */
    fun outside(context: Context, id: String, milestone: String? = null, privacyLock: Boolean): CoreAnswer =
        CoreAsk.now(context, "sober.outside", args("id" to id, "milestone" to milestone, "privacyLock" to privacyLock))
}
