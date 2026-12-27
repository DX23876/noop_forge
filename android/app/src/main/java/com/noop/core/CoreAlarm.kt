package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): the strap alarm that follows the phone's own alarm, as the shared core decides it (`CoreAlarm` in
 * NoopCore over `PhoneAlarmFollow`, the resolver the iPhone calls). Kotlin reads the system's next alarm and the
 * stored settings; which time wins, what happens when the phone alarm is gone and how NOOP's own alarm is left out
 * are all answered by the core. Needs no store. Analysis migration required: no.
 */
object CoreAlarm {
    /** The strap alarm to arm: its instant in epoch seconds (null when nothing buzzes) and whether it is the phone's. */
    data class Plan(val fireEpochSec: Long?, val fromPhone: Boolean)

    /** `PhoneAlarmFollow.plan`; null when the core is not in this build. */
    fun plan(enabled: Boolean, followsPhone: Boolean, phoneAlarmEpochSec: Long?, scheduleEpochSec: Long?,
             nowSec: Long = System.currentTimeMillis() / 1000): Plan? {
        val args = JSONObject().put("enabled", enabled).put("followsPhone", followsPhone).put("now", nowSec)
        phoneAlarmEpochSec?.let { args.put("phoneAlarmEpoch", it) }
        scheduleEpochSec?.let { args.put("scheduleEpoch", it) }
        val o = CoreMath.call("alarm.follow.plan", args) ?: return null
        val fire = if (o.has("fireEpoch") && !o.isNull("fireEpoch")) o.optLong("fireEpoch") else null
        return Plan(fire, o.optString("source") == "phone")
    }

    /**
     * `PhoneAlarmFollow.remember`: the phone alarm to keep after the system named [systemNextEpochSec] as its next
     * alarm ([systemNextIsOwn] when that one is NOOP's own). Null when there is none to keep, or the core is absent
     * ([available] tells the two apart).
     */
    fun remember(systemNextEpochSec: Long?, systemNextIsOwn: Boolean, rememberedSec: Long?,
                 nowSec: Long = System.currentTimeMillis() / 1000): Long? {
        val args = JSONObject().put("systemNextIsOwn", systemNextIsOwn).put("now", nowSec)
        systemNextEpochSec?.let { args.put("systemNextEpoch", it) }
        rememberedSec?.let { args.put("remembered", it) }
        val o = CoreMath.call("alarm.follow.remember", args) ?: return null
        return if (o.has("epoch") && !o.isNull("epoch")) o.optLong("epoch") else null
    }

    /** One wake schedule out of the two stored ones; [strapKeepsOwn] when both alarms are on with different times and
     *  nothing was changed. */
    data class Joined(val minutes: Int, val overrides: Map<Int, Int>, val strapOn: Boolean, val strapDays: Set<Int>,
                      val strapFollowsPhone: Boolean, val buzzWithPhone: Boolean, val strapKeepsOwn: Boolean)

    /** `SharedWakeTimes.joined`; null when the core is not in this build. */
    fun joined(phoneMinutes: Int, phoneOverrides: Map<Int, Int>, phoneOn: Boolean, phoneSet: Boolean, phoneDays: Set<Int>,
               strapMinutes: Int, strapOverrides: Map<Int, Int>, strapOn: Boolean, strapSet: Boolean, strapDays: Set<Int>,
               strapFollowsPhone: Boolean, buzzWithPhone: Boolean): Joined? {
        fun own(times: Map<Int, Int>) = JSONObject().apply { times.forEach { (day, minute) -> put(day.toString(), minute) } }
        val o = CoreMath.call("alarm.schedule.joined", JSONObject()
            .put("phoneMinutes", phoneMinutes).put("phoneOverrides", own(phoneOverrides)).put("phoneOn", phoneOn)
            .put("phoneSet", phoneSet).put("phoneDays", JSONArray(phoneDays.toList()))
            .put("strapMinutes", strapMinutes).put("strapOverrides", own(strapOverrides)).put("strapOn", strapOn)
            .put("strapSet", strapSet).put("strapDays", JSONArray(strapDays.toList()))
            .put("strapFollowsPhone", strapFollowsPhone).put("buzzWithPhone", buzzWithPhone)) ?: return null
        val times = o.optJSONObject("times") ?: return null
        val overrides = times.optJSONObject("overrides") ?: JSONObject()
        val days = o.optJSONArray("strapDays") ?: JSONArray()
        return Joined(times.getInt("minutes"),
                      overrides.keys().asSequence().associate { it.toInt() to overrides.getInt(it) },
                      o.optBoolean("strapOn"), (0 until days.length()).mapTo(HashSet()) { days.getInt(it) },
                      o.optBoolean("strapFollowsPhone"), o.optBoolean("buzzWithPhone"), o.optBoolean("strapKeepsOwn"))
    }

    /** Whether the core answers at all. */
    val available: Boolean get() = CoreMath.enabled()
}
