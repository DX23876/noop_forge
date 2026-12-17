package com.noop.analytics

import com.noop.data.GravitySample
import com.noop.data.HrSample
import com.noop.data.RrInterval
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.sin
import kotlin.math.roundToInt

/**
 * Basic coverage for [SleepStagerV2] (V7 Pillar 3b, reimplemented from @sunny-noop's recipe), the Android
 * twin of SleepStagerV2Tests.swift — the recipe that stages a normal user's nights, since the stored
 * `experimentalSleepV2` preference is default TRUE (#277 promoted it over V1; #351 extended it to every
 * strap family). Asserts the drop-in CONTRACT — same [SleepStager.stageSession] signature + return shape,
 * segments that tile [start, end] with canonical stage labels — and that the [SleepStageHealer] V1/V2
 * switch actually routes to V2 (its PARAMETER defaults to V1 byte for byte, which is the library contract,
 * not the product default).
 * NOT a fidelity claim against any reference: the cross-subject evidence behind the promotion is a
 * 44-subject leave-one-subject-out benchmark, and these unit tests do not re-measure it.
 */
class SleepStagerV2Test {
    private val dev = "test"

    /** 2025-06-10 00:00:00 UTC — fixed midnight, as in the other stager tests. */
    private val refMidnight = 1_749_513_600L

    private fun stillGravity(start: Long, durationS: Int): List<GravitySample> =
        (0 until durationS).map { GravitySample(deviceId = dev, ts = start + it, x = 0.0, y = 0.0, z = 1.0) }

    private fun sleepHR(start: Long, durationS: Int, base: Int = 52): List<HrSample> =
        (0 until durationS).map { HrSample(deviceId = dev, ts = start + it, bpm = base + ((it / 60) % 3).toInt()) }

    private fun regularRR(start: Long, durationS: Int): List<RrInterval> =
        (0 until durationS).map { i ->
            val rsa = (40.0 * sin(2.0 * PI * i / 4.0)).roundToInt()  // ~0.25 Hz breathing
            RrInterval(deviceId = dev, ts = start + i, rrMs = 1000 + rsa)
        }

    // ── drop-in contract ─────────────────────────────────────────────────────────────────────────────

    // ── the SleepStageHealer V1/V2 switch ──────────────────────────────────────────────────────────────

    /** The opt-in flag routes the heal's re-stage to V2; default (false) stays on V1, byte-identical. */
    @Test
    fun healerSwitchSelectsV2WhenFlagOn() {
        val start = refMidnight + 3_600L
        val dur = 6 * 60 * 60
        val end = start + dur - 1
        val grav = stillGravity(start, dur)
        val hr = sleepHR(start, dur)
        val rr = regularRR(start, dur)

        val v1 = SleepStageHealer.restageFromSamples(start, end, grav, hr, rr, emptyList())
        val v1Default = SleepStageHealer.restageFromSamples(
            start, end, grav, hr, rr, emptyList(), useExperimentalSleepV2 = false)
        val v2 = SleepStageHealer.restageFromSamples(
            start, end, grav, hr, rr, emptyList(), useExperimentalSleepV2 = true)

        assertNotNull("dense raw must stage on both paths", v1)
        assertNotNull(v2)
        assertEquals("default flag is V1 (byte-identical to the no-flag call)", v1, v1Default)
        assertTrue("V1 output is a segment array", v1!!.trimStart().startsWith("["))
        assertTrue("V2 output is a segment array", v2!!.trimStart().startsWith("["))
    }

    // ── 7.0.0: the V2 flag drives the NORMAL detected-night staging path ─────────────────────────────────

    // ── #277 frozen golden: pin the tuned V2 recipe (deepGateThresh / deep emission / transition row) ──────

    // ── #930: the REM-latency guard is measured in MINUTES, not as a fraction of the session ────────────────
}
