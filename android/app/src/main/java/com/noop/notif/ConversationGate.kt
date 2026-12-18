package com.noop.notif

import org.json.JSONObject

/**
 * The conversation ledger for notifications (plan "lebendig", 2026-12-17), as the iPhone's `ConversationLedger.Book`
 * and `VoiceGate`: every notification the app posts by itself is a voice (`NotificationVoice` in the core, decision 3
 * of the app-wide review), so the dial "How much should Forge say?" governs all of them. The rules are the core's;
 * this only asks. Call off the main thread.
 *
 * Not voices, and never asked: the smart alarm, the rest timer, live workout warnings, the strap connection, an
 * import's progress and the running fasting timer the wearer started (`NotificationExemption`).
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

    /**
     * The core's answer for one notification of a voice: whether it may go out, and how loud its stage is ([sound]
     * false for information; [importance] the channel importance a sender creates its channel with).
     */
    data class Answer(val speak: Boolean, val sound: Boolean, val importance: Int, val silence: String?)

    /** Without the core: speak, as before the ledger, at the ordinary loudness. */
    private val fallback = Answer(speak = true, sound = true, importance = 3, silence = null)

    /**
     * Asks for one notification of [voice] (a `NotificationVoice` raw value, e.g. "journal"). [mode] `ask` records it
     * when it may speak, `peek` only answers, `plan` answers for a notification planned for [fireAtSeconds], `profile`
     * only returns the loudness. [priority] keeps an app message's own priority (0 info .. 3 urgent).
     */
    fun voice(voice: String, id: String, mode: String = "ask", momentKey: String? = null, moment: String? = null,
              priority: Int? = null, fireAtSeconds: Long? = null, message: String? = null): Answer {
        if (!com.noop.core.SwiftCore.available) return fallback
        val args = JSONObject().put("voice", voice).put("id", id).put("mode", mode)
            .put("today", java.time.LocalDate.now().toString())
        message?.let { args.put("message", it) }
        momentKey?.let { args.put("momentKey", it) }
        moment?.let { args.put("moment", it) }
        priority?.let { args.put("priority", it) }
        fireAtSeconds?.let {
            args.put("fireAt", it)
            args.put("fireDay", java.time.Instant.ofEpochSecond(it).atZone(java.time.ZoneId.systemDefault())
                .toLocalDate().toString())
        }
        val json = com.noop.core.SwiftCore.call("conversation.voice", args.toString()) ?: return fallback
        return runCatching {
            val o = JSONObject(json)
            Answer(o.optBoolean("speak", true), o.optBoolean("sound", true), o.optInt("importance", 3),
                   if (o.has("silence") && !o.isNull("silence")) o.optString("silence") else null)
        }.getOrDefault(fallback)
    }

    /** Notes the wearer's reaction to a saying [id]: `answered`, `acted`, `seen` or `putAway` (which rests a topic). */
    fun mark(id: String, what: String, answer: String = what) {
        if (!com.noop.core.SwiftCore.available) return
        runCatching {
            com.noop.core.SwiftCore.call("conversation.mark", JSONObject().put("id", id).put("what", what)
                .put("answer", answer).toString())
        }
    }

    /** One answer button of the workout rating notification (`NotificationVoice.ratingAnswers`). */
    data class RatingAnswer(val key: String, val rpe: Int)

    /** The grouped answers of the workout rating, from the core; empty without it. */
    fun ratingAnswers(): List<RatingAnswer> {
        if (!com.noop.core.SwiftCore.available) return emptyList()
        val json = com.noop.core.SwiftCore.call("conversation.ratingAnswers", "{}") ?: return emptyList()
        return runCatching {
            val rows = org.json.JSONArray(json)
            (0 until rows.length()).map { rows.getJSONObject(it).let { o -> RatingAnswer(o.getString("key"), o.getInt("rpe")) } }
        }.getOrDefault(emptyList())
    }

    /** One message from the app's one list ([kind] e.g. "battery-low"): its voice and priority are the core's. */
    fun message(kind: String, id: String, fireAtSeconds: Long? = null): Answer =
        voice("", id, message = kind, fireAtSeconds = fireAtSeconds)

    /** The channel importance a sender of [voice] creates its channel with (its stage, from the core). */
    fun importance(voice: String): Int = voice(voice, "$voice.profile", mode = "profile").importance

    /**
     * The morning voices the wearer switched on, as the iPhone's `VoiceGate.morningOwner` gathers them: the coach's
     * morning letter, its brief, its check-in and the morning advice. Call off the main thread.
     */
    fun morningVoicesOn(context: android.content.Context): Set<String> {
        val app = context.applicationContext
        val coach = com.noop.ui.NoopPrefs.coachEnabled(app)
        return buildSet {
            if (coach && runCatching { com.noop.core.CoreCoach.settings()?.morningLetter }.getOrNull() == true) {
                add("morning-letter")
            }
            if (coach && com.noop.ui.CoachBriefSettings.from(app).enabled) add("coach-brief")
            if (coach && com.noop.ui.CoachReminders.checkIn(app).enabled) add("coach-checkin")
            if (com.noop.ui.NoopPrefs.of(app).getBoolean(com.noop.core.TrainingGuidancePrefs.MORNING_ADVICE, false)) {
                add("morningAdvice")
            }
        }
    }

    /** Whether [voice] may say the morning: no switched-on morning voice before it holds it. */
    fun holdsTheMorning(context: android.content.Context, voice: String): Boolean =
        morningOwner(voice, morningVoicesOn(context) + voice) == null

    /**
     * The switched-on morning voice that holds the morning over [voice], null when [voice] may say it
     * (`NotificationVoice.morningOwner`). [enabled] are the morning voices switched on.
     */
    fun morningOwner(voice: String, enabled: Collection<String>): String? {
        if (!com.noop.core.SwiftCore.available) return null
        val args = JSONObject().put("voice", voice).put("enabled", org.json.JSONArray(enabled.toList()))
        val json = com.noop.core.SwiftCore.call("conversation.morningOwner", args.toString()) ?: return null
        return runCatching { JSONObject(json).let { if (it.isNull("owner")) null else it.optString("owner") } }
            .getOrNull()?.takeIf { it.isNotEmpty() }
    }
}

/**
 * The stage's loudness on one notification: information without a sound, and the pre-Android-8 priority of the
 * importance the stage maps to. Android 8 and later take the importance from the sender's channel.
 */
internal fun androidx.core.app.NotificationCompat.Builder.stage(
    a: ConversationGate.Answer,
): androidx.core.app.NotificationCompat.Builder =
    setSilent(!a.sound).setPriority(when (a.importance) {
        2 -> androidx.core.app.NotificationCompat.PRIORITY_LOW
        4 -> androidx.core.app.NotificationCompat.PRIORITY_HIGH
        else -> androidx.core.app.NotificationCompat.PRIORITY_DEFAULT
    })
