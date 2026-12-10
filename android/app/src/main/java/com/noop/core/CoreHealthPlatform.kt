package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * A watch read through Health Connect (NOOP without a strap): its single heart-rate readings, HRV, respiratory
 * rate, skin temperature and nights go to the shared core, which stores them under "health-connect-watch" with
 * the same mapping the Apple Watch uses (`HealthPlatformIngest`). Collecting is all that happens here; nothing is
 * decided.
 */
class CoreHealthPlatform {
    private val hr = JSONArray()
    private val hrv = JSONArray()
    private val resp = JSONArray()
    private val sleep = JSONArray()
    private val skinTemp = JSONArray()

    fun heartRate(epochSecond: Long, bpm: Long) { hr.put(JSONArray().put(epochSecond).put(bpm)) }
    /** Health Connect's HRV is RMSSD (kind 1). */
    fun hrvRmssd(epochSecond: Long, ms: Double) { hrv.put(JSONArray().put(epochSecond).put(ms).put(1)) }
    fun respiratoryRate(epochSecond: Long, rate: Double) { resp.put(JSONArray().put(epochSecond).put(rate)) }
    /**
     * One skin-temperature record as Health Connect stores it: its span, its baseline in °C when the writer gave
     * one (null otherwise), its measurement location constant and its deltas as (epoch second, °C change). The
     * core decides what the record means (`HealthStreamMapping.skinTemperatureSpans`); a missing baseline is
     * passed as missing, never as zero. A value org.json cannot hold (NaN, infinite) is left out rather than thrown.
     */
    fun skinTemperature(start: Long, end: Long, baselineC: Double?, location: Int, deltas: List<Pair<Long, Double>>) {
        val points = JSONArray()
        for ((ts, delta) in deltas) if (delta.isFinite()) points.put(JSONArray().put(ts).put(delta))
        val record = JSONObject().put("start", start).put("end", end).put("location", location).put("deltas", points)
        if (baselineC != null && baselineC.isFinite()) record.put("baseline", baselineC)
        skinTemp.put(record)
    }

    fun sleepStage(start: Long, end: Long, stage: String, source: String) {
        sleep.put(JSONObject().put("start", start).put("end", end).put("stage", stage).put("source", source))
    }

    val isEmpty: Boolean get() = hr.length() == 0 && sleep.length() == 0

    /** Hands the readings over; the number of heart-rate readings and nights stored, or null without a core. */
    fun store(windowStart: Long, windowEnd: Long): Pair<Int, Int>? {
        if (!SwiftCore.available || isEmpty) return null
        val input = JSONObject().put("hr", hr).put("hrv", hrv).put("resp", resp).put("sleep", sleep)
            .put("skinTempDeltas", skinTemp)
            .put("windowStart", windowStart).put("windowEnd", windowEnd)
        val args = JSONObject().put("deviceId", DEVICE_ID).put("input", input)
        val answer = SwiftCore.call("healthPlatform.ingest", args.toString()) ?: return null
        val json = runCatching { JSONObject(answer) }.getOrNull() ?: return null
        if (json.has("error")) return null
        return json.optInt("heartRate") to json.optInt("nights")
    }

    companion object {
        /** `HealthPlatformDevice.healthConnectWatch` in the core. */
        const val DEVICE_ID = "health-connect-watch"
        /**
         * Setup ended with the watch chosen (`HealthPlatformIngest.chooseInSetup`): the watch is registered and made
         * the device where it may, before any import. True when it is the active device afterwards. Blocking.
         */
        fun chooseInSetup(): Boolean {
            if (!SwiftCore.available) return false
            val answer = SwiftCore.call("healthPlatform.chooseInSetup", JSONObject().put("deviceId", DEVICE_ID).toString())
                ?: return false
            return runCatching { JSONObject(answer).optBoolean("active") }.getOrDefault(false)
        }

        /** Whether [activeId], the registry's active device, is the Health Connect watch. */
        fun isActive(activeId: String?): Boolean = activeId == DEVICE_ID
        /** The rows NOOP computes from that watch's readings. */
        const val COMPUTED_ID = "$DEVICE_ID-noop"
    }
}
