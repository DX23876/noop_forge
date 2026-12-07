package com.noop.protocol

import java.util.Locale
import kotlin.math.sqrt

/**
 * One offload's worth of the WHOOP 4.0 v24 record-tail candidates (#2945), summarised for the strap log.
 * Instrumentation only; the line format is shared with Swift `Whoop4TailProbe` so logs from both platforms read
 * the same. Fed record by record in [extractHistoricalStreams], merged per session in the Backfiller.
 */
class Whoop4TailProbe {
    var records = 0; private set
    var confidenceLow = 0; private set
    var confidenceMid = 0; private set
    var confidenceTop = 0; private set
    private var ssdAll = 0.0
    private var pairsAll = 0
    private var ssdTop = 0.0
    private var pairsTop = 0
    private var lastRR: Int? = null
    private var lastRRTop = false
    var counterFirst: Long? = null; private set
    var counterLast: Long? = null; private set
    var counterDrops = 0; private set
    private var firstTs: Long? = null
    private var lastTs: Long? = null
    var spo2Values = 0; private set
    private var spo2Sum = 0
    var spo2Min: Int? = null; private set
    var spo2Max: Int? = null; private set
    var spo2Windows = 0; private set
    private var firstSpo2Ts: Long? = null
    private var lastSpo2Ts: Long? = null

    fun add(ts: Long, confidence: Int?, rr: List<Int>, spo2Candidate: Int?, counter: Long?) {
        records++
        if (firstTs == null) firstTs = ts
        lastTs = ts
        val top = confidence != null && confidence >= TOP_CONFIDENCE
        if (confidence != null) {
            when {
                confidence >= TOP_CONFIDENCE -> confidenceTop++
                confidence < LOW_CONFIDENCE -> confidenceLow++
                else -> confidenceMid++
            }
        }
        for (interval in rr) {
            if (interval <= 0) continue
            lastRR?.let { prev ->
                val d = (interval - prev).toDouble()
                ssdAll += d * d; pairsAll++
                if (top && lastRRTop) { ssdTop += d * d; pairsTop++ }
            }
            lastRR = interval
            lastRRTop = top
        }
        if (spo2Candidate != null && spo2Candidate in 70..100) {
            val prev = lastSpo2Ts
            if (prev == null || ts - prev > WINDOW_GAP_SECONDS) spo2Windows++
            if (firstSpo2Ts == null) firstSpo2Ts = ts
            lastSpo2Ts = ts
            spo2Values++; spo2Sum += spo2Candidate
            spo2Min = minOf(spo2Min ?: spo2Candidate, spo2Candidate)
            spo2Max = maxOf(spo2Max ?: spo2Candidate, spo2Candidate)
        }
        if (counter != null) {
            if (counterFirst == null) counterFirst = counter
            counterLast?.let { if (counter < it) counterDrops++ }
            counterLast = counter
        }
    }

    /** Fold a later batch of the same session in; mirrors Swift `Whoop4TailProbe.merge`. */
    fun merge(other: Whoop4TailProbe) {
        if (other.records == 0) return
        records += other.records
        confidenceLow += other.confidenceLow; confidenceMid += other.confidenceMid; confidenceTop += other.confidenceTop
        ssdAll += other.ssdAll; pairsAll += other.pairsAll
        ssdTop += other.ssdTop; pairsTop += other.pairsTop
        lastRR = other.lastRR; lastRRTop = other.lastRRTop
        if (firstTs == null) firstTs = other.firstTs
        lastTs = other.lastTs ?: lastTs
        other.counterFirst?.let { b ->
            counterLast?.let { if (b < it) counterDrops++ }
            if (counterFirst == null) counterFirst = b
        }
        counterDrops += other.counterDrops
        counterLast = other.counterLast ?: counterLast
        if (other.spo2Values > 0) {
            var windows = other.spo2Windows
            val mine = lastSpo2Ts
            val theirs = other.firstSpo2Ts
            if (mine != null && theirs != null && theirs - mine <= WINDOW_GAP_SECONDS) windows--
            spo2Windows += windows
            spo2Values += other.spo2Values; spo2Sum += other.spo2Sum
            spo2Min = listOfNotNull(spo2Min, other.spo2Min).minOrNull()
            spo2Max = listOfNotNull(spo2Max, other.spo2Max).maxOrNull()
            if (firstSpo2Ts == null) firstSpo2Ts = other.firstSpo2Ts
            lastSpo2Ts = other.lastSpo2Ts
        }
    }

    val rmssdAll: Double? get() = if (pairsAll > 0) sqrt(ssdAll / pairsAll) else null
    val rmssdTop: Double? get() = if (pairsTop > 0) sqrt(ssdTop / pairsTop) else null

    /** The strap-log line, or null when the session held no v24 record. Same text as Swift. */
    fun logLine(): String? {
        if (records == 0) return null
        fun pct(n: Int) = String.format(Locale.ROOT, "%.1f", n * 100.0 / records)
        fun ms(v: Double?) = v?.let { String.format(Locale.ROOT, "%.1f", it) } ?: "-"
        val parts = mutableListOf(
            "WHOOP 4.0 tail probe (#2945): records=$records",
            "conf<$LOW_CONFIDENCE=${pct(confidenceLow)}% mid=${pct(confidenceMid)}% top=${pct(confidenceTop)}%",
            "rmssd all=${ms(rmssdAll)} ms ($pairsAll pairs) top-only=${ms(rmssdTop)} ms ($pairsTop pairs)",
        )
        val a = counterFirst
        val b = counterLast
        if (a != null && b != null) {
            val hours = if (firstTs != null && lastTs != null) (lastTs!! - firstTs!!) / 3600.0 else 0.0
            parts.add("counter $a->$b (+${b - a} over ${String.format(Locale.ROOT, "%.1f", hours)} h, drops=$counterDrops)")
        } else {
            parts.add("counter -")
        }
        val lo = spo2Min
        val hi = spo2Max
        if (spo2Values > 0 && lo != null && hi != null) {
            val mean = String.format(Locale.ROOT, "%.1f", spo2Sum.toDouble() / spo2Values)
            parts.add("spo2 candidate windows=$spo2Windows values=$spo2Values mean=$mean range=$lo-$hi")
        } else {
            parts.add("spo2 candidate none")
        }
        return parts.joinToString(" · ")
    }

    companion object {
        const val TOP_CONFIDENCE = 255
        const val LOW_CONFIDENCE = 150
        const val WINDOW_GAP_SECONDS = 120L
    }
}
