package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.mutableStateOf
import com.noop.R
import com.noop.core.CoreMomentum
import com.noop.core.CoreRead
import com.noop.core.SwiftCore
import com.noop.ui.NoopPrefs
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876), Forge parity 2026-11: the data's notices on the new design's Today, as Apple's `ForgeNotices`: the
 * Momentum signals worth an entry, each through the week-long cooldown of its topic. The cooldown itself is the shared
 * `TimelineFeed.admit` in the core (`timeline.admit`), so both apps admit the same notices; the log lives under
 * Apple's key and stays opaque here. Analysis migration required: no.
 */
internal object TodayNotices {
    const val LOG_KEY = "forge.timeline.noticeLog"
    const val LESS_OFTEN_KEY = "forge.timeline.lessOften"
    const val MUTED_KEY = "forge.timeline.mutedTopics"

    data class Notice(val key: String, val at: Long, val topic: String, val tone: String, val headline: String,
                      val detail: String, val destination: String?, val actionTitle: String?)

    /** The Momentum kinds that become notices, by topic (`ForgeNotices.topic`); the rest are said elsewhere. */
    fun topic(kind: String): String? = when (kind) {
        "healthAlert", "hrvTrend" -> "bodySignals"
        "strapBattery", "caughtUp" -> "device"
        "restDayNeeded", "planDeviation" -> "load"
        "sleepCatchUp" -> "sleep"
        "milestone", "weightMilestone", "streak", "weeklyTrainingGoal" -> "goals"
        else -> null
    }

    /** Momentum's tone as the severity the cooldown compares: a step up in tone is "clearly worse". */
    fun severity(tone: String): Double = when (tone) {
        "positive" -> 1.0
        "caution" -> 3.0
        "critical" -> 4.0
        else -> 2.0
    }

    /** A reached milestone or a streak is its own news each time, and so is a strap catching up on missed nights. */
    fun isEvent(kind: String): Boolean =
        kind == "milestone" || kind == "weightMilestone" || kind == "streak" || kind == "caughtUp"

    fun key(m: CoreMomentum.Message): String = if (topic(m.kind) == "goals") "${m.kind}|${m.headline}" else m.kind

    private fun list(context: Context, key: String): Set<String> =
        (NoopPrefs.of(context).getString(key, "") ?: "").split(",").filter { it.isNotEmpty() }.toSet()

    /** Adds [topic] to the kinds the wearer hears less of, or nothing of any more. */
    fun add(context: Context, topic: String, key: String) {
        NoopPrefs.of(context).edit().putString(key, (list(context, key) + topic).sorted().joinToString(",")).apply()
    }

    /** The admitted notices for [day], each at the moment it first appeared; the log is written back. Blocking. */
    fun notices(context: Context, momentum: List<CoreMomentum.Message>, day: String, nowSec: Long): List<Notice> {
        if (!SwiftCore.available) return emptyList()
        val byKey = LinkedHashMap<String, Notice>()
        val candidates = JSONArray()
        val muted = list(context, MUTED_KEY)
        for (m in momentum) {
            val topic = topic(m.kind) ?: continue
            val k = key(m)
            if (byKey.containsKey(k) || topic in muted) continue
            candidates.put(JSONObject().put("key", k).put("topic", topic).put("severity", severity(m.tone)).put("isEvent", isEvent(m.kind)))
            byKey[k] = Notice(k, nowSec, topic, m.tone, m.headline,
                              listOfNotNull(m.detail, m.actionLine).filter { it.isNotEmpty() }.joinToString(" "),
                              m.destination, m.actionTitle)
        }
        val prefs = NoopPrefs.of(context)
        val args = JSONObject().put("candidates", candidates).put("log", prefs.getString(LOG_KEY, "[]") ?: "[]")
            .put("day", day).put("now", nowSec.toDouble()).put("lessOften", JSONArray(list(context, LESS_OFTEN_KEY).toList()))
        val out = SwiftCore.call("timeline.admit", args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return emptyList()
        out.optString("log").takeIf { it.isNotEmpty() && it != prefs.getString(LOG_KEY, null) }?.let {
            prefs.edit().putString(LOG_KEY, it).apply()
        }
        val admitted = out.optJSONArray("admitted") ?: return emptyList()
        return (0 until admitted.length()).mapNotNull { i ->
            val a = admitted.getJSONObject(i)
            byKey[a.getString("key")]?.copy(at = a.optDouble("at", nowSec.toDouble()).toLong())
        }
    }
}

/** What the Momentum engine and the weight goal have for Today's message card, read once per pass. */
internal object TodayHints {
    /** The coach note that explains the advice on the card, so the timeline leaves it out. */
    val coachHintId = kotlinx.coroutines.flow.MutableStateFlow<String?>(null)

    /** Whether the last [load] let a notice speak: the timeline then calls no day calm (iOS `Snapshot.hasNotice`). */
    val hasNotice = kotlinx.coroutines.flow.MutableStateFlow(false)

    /** The Momentum kinds of the last [load], for the evening report's bedtime line (iOS reads `.sleepCatchUp`). */
    val momentumKinds = kotlinx.coroutines.flow.MutableStateFlow<Set<String>>(emptySet())

    /** The notices that may speak on [day] and whether a weight goal misses its weigh-in (Apple's `weighInDue`). Blocking. */
    suspend fun load(context: Context, live: CoreMomentum.Live, day: String): Pair<List<TodayNotices.Notice>, Boolean> {
        CoreRead.open(context)
        val dismissedWorkouts = dismissedTrainingWorkouts(context)
        val momentum = CoreMomentum.feed(context, dismissedWorkouts, live).orEmpty()
        momentumKinds.value = momentum.map { it.kind }.toSet()
        val notices = TodayNotices.notices(context, momentum, day, System.currentTimeMillis() / 1000)
        hasNotice.value = notices.isNotEmpty()
        val weightGoal = com.noop.core.CoreGoals.snapshot(context, dismissedWorkouts)?.longTerm.orEmpty()
            .any { it.kind == "weight" && (it.status == "active" || it.status == "paused") }
        val weighIn = weightGoal && run {
            val last = com.noop.core.CoreBody.snapshot(context, days = 30)?.weighIns?.maxOfOrNull { it.day }
            last == null || last < java.time.LocalDate.now().minusDays(7).toString()
        }
        return notices to weighIn
    }
}

/**
 * Momentum messages ticked off today with the card's check mark, kept with the day (iOS `MomentumDoneToday`). One state
 * for the process, so a tick also moves the Momentum tile: both read [open].
 */
internal object MomentumDoneToday {
    private const val KEY = "forge.today.momentumDone"
    private var raw: androidx.compose.runtime.MutableState<String>? = null

    fun state(context: android.content.Context): androidx.compose.runtime.MutableState<String> =
        raw ?: mutableStateOf(com.noop.ui.NoopPrefs.of(context).getString(KEY, "") ?: "").also { raw = it }

    private fun kinds(raw: String, day: String): List<String> =
        raw.split("\n", limit = 2).let { if (it.size == 2 && it[0] == day) it[1].split(",") else emptyList() }

    fun open(messages: List<com.noop.core.CoreMomentum.Message>, raw: String, day: String): List<com.noop.core.CoreMomentum.Message> {
        val done = kinds(raw, day)
        return messages.filter { it.kind !in done }
    }

    fun add(context: android.content.Context, kind: String, day: String) {
        val s = state(context)
        val next = day + "\n" + (kinds(s.value, day) + kind).joinToString(",")
        s.value = next
        com.noop.ui.NoopPrefs.of(context).edit().putString(KEY, next).apply()
    }
}

internal fun topicRes(kind: String): Int = when (kind) {
    "statusOverride", "backOnFeet" -> R.string.forge_mt_status
    "caughtUp" -> R.string.life_mt_strap
    "firstCharge" -> R.string.trends_charge
    "learnedNew" -> R.string.w2_learned_topic
    "calibrating" -> R.string.forge_mt_calibrating
    "planDeviation" -> R.string.forge_mt_plan
    "weeklyTrainingGoal" -> R.string.forge_mt_weekly_goal
    "milestone" -> R.string.forge_mt_goal
    "weightMilestone" -> R.string.forge_mt_weight
    "restDayNeeded" -> R.string.forge_mt_rest_day
    "recoveryRead" -> R.string.forge_charge
    "trainingSuggestion", "trainingAdvice", "trainingNote", "workoutMoment" -> R.string.forge_mt_training
    "morningTalk" -> R.string.forge_mt_morning
    "experimentReminder" -> R.string.forge_mt_experiment
    "stepGoal", "stepsBelowUsual" -> R.string.forge_mt_steps
    "sleepCatchUp", "bedtimeTarget" -> R.string.forge_mt_sleep
    "streak" -> R.string.forge_mt_streak
    "hrvTrend" -> R.string.forge_mt_hrv
    "healthAlert" -> R.string.forge_mt_alert
    "strapBattery" -> R.string.forge_mt_battery
    "cyclePhase" -> R.string.forge_mt_cycle
    else -> R.string.forge_mt_goals
}
