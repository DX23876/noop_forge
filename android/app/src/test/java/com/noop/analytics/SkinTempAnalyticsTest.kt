package com.noop.analytics

import com.noop.data.HrSample
import com.noop.data.SkinTempSample
import com.noop.protocol.DeviceFamily
import com.noop.protocol.Whoop4SkinTemp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Unit tests for the WHOOP 5.0/MG skin-temperature pipeline added in AnalyticsEngine/IntelligenceEngine.
 *
 * Two parts, mirroring the codebase's "test the building block" convention (see BaselineSeedingTest):
 *  1. [AnalyticsEngine.wornNightlySkinTempC] — the new wear-gated nightly-mean logic (the part that
 *     turns raw skin_temp_raw@73 samples into a trustworthy per-night value).
 *  2. The seed→deviation flow over [Baselines.foldHistory]/[Baselines.deviation] with the standard
 *     `skin_temp` config — pinning the honest cold-start gate (<4 nights ⇒ no skinTempDevC) and that a
 *     real elevation surfaces as a positive deviation once seeded. All values APPROXIMATE.
 *
 * Skin-temp raw is u16 centi-°C (°C = raw/100); worn nightly values seen on real hardware were ~33–35 °C,
 * off-wrist/charging ~22–27 °C — which is exactly the contamination the wear-gate excludes.
 */
class SkinTempAnalyticsTest {

    private val dev = "my-whoop"

    private fun session(start: Long, durSec: Long) = DetectedSleep(
        start = start, end = start + durSec, efficiency = 0.9,
        stages = emptyList(), restingHR = 50, avgHRV = 60.0,
    )

    private fun hr(ts: Long, bpm: Int = 55) = HrSample(deviceId = dev, ts = ts, bpm = bpm)
    private fun skin(ts: Long, rawCentiC: Int) = SkinTempSample(deviceId = dev, ts = ts, raw = rawCentiC)

    // ── wornNightlySkinTempC ────────────────────────────────────────────────

    @Test
    fun meanOverWornInBedSamples() {
        val start = 1_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 3400) } // 34.00 °C
        val mean = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps)
        assertEquals(34.0, mean!!, 1e-9)
    }

    @Test
    fun excludesSamplesWithoutConcurrentWornHr() {
        // The strap streams HR only on-wrist; skin-temp samples with no concurrent worn BPM are dropped.
        val start = 2_000_000L
        val sess = listOf(session(start, 600))
        val temps = (0 until 600).map { skin(start + it, 3400) }
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, emptyList(), temps))
    }

    @Test
    fun excludesDaytimeSamplesOutsideTheSleepSession() {
        // Daytime samples are in worn range (36 °C) AND have worn HR, but fall OUTSIDE the in-bed
        // session window, so only the in-bed 34 °C samples count. Isolates the session-window gate.
        val night = 3_000_000L
        val sess = listOf(session(night, 600))
        val inBedHr = (0 until 600).map { hr(night + it) }
        val inBedTemp = (0 until 600).map { skin(night + it, 3400) }
        val day = night + 10_000
        val dayHr = (0 until 600).map { hr(day + it) }
        val dayTemp = (0 until 600).map { skin(day + it, 3600) } // 36 °C, worn-range, but daytime
        val mean = AnalyticsEngine.wornNightlySkinTempC(sess, inBedHr + dayHr, inBedTemp + dayTemp)
        assertEquals(34.0, mean!!, 1e-9)
    }

    @Test
    fun excludesOnChargerAmbientEvenInBed() {
        // Mid-night on charger: HR still has stray worn-range values but skin temp drifts to ambient
        // (~22 °C) — which passes the strap's looser 20–45 decode gate but is below the worn floor.
        val start = 4_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 2200) } // 22 °C ambient
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps))
    }

    @Test
    fun belowMinSamplesIsNull() {
        val start = 5_000_000L
        val sess = listOf(session(start, 100))
        val hrs = (0 until 100).map { hr(start + it) }
        val temps = (0 until 100).map { skin(start + it, 3400) } // only 100 < MIN_SKIN_TEMP_SAMPLES
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps))
    }

    @Test
    fun emptyInputsAreNull() {
        assertNull(AnalyticsEngine.wornNightlySkinTempC(emptyList(), emptyList(), emptyList()))
    }

    // ── worn-gate timestamp tolerance (#1467) ───────────────────────────────
    //
    // Ground truth: an Oura ring's HR and skin-temp channels are independently clocked (dense HR,
    // ~1/min skin-temp), so an exact-second "worn" match only ever caught ~40-55% of real worn
    // samples — 7 straight real nights landed just under MIN_SKIN_TEMP_SAMPLES_INLINE despite hundreds
    // of raw skin-temp samples and thousands of valid HR samples each night. wornToleranceSec lets a
    // caller widen the match to "some valid HR within N seconds"; default 0 keeps the exact-match
    // behavior above byte-identical. These four tests space skin-temp samples 60 s apart with exactly
    // ONE HR sample per skin-temp sample (not a dense per-second stream), so an intentional offset
    // creates a REAL gap rather than incidentally overlapping a neighboring sample's own HR window.

    @Test
    fun defaultToleranceIsExactMatchByteIdentical() {
        // HR sits exactly 3 s off every skin-temp sample — a real gap, not co-sampled. Tolerance 0
        // (the default, and every pre-#1467 caller) must NOT rescue these.
        val start = 6_000_000L
        val n = 400
        val sess = listOf(session(start, n * 60L))
        val temps = (0 until n).map { skin(start + it * 60L, 3400) }
        val hrs = (0 until n).map { hr(start + it * 60L + 3) }
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps))
    }

    @Test
    fun nonZeroToleranceRescuesNearbyHr() {
        // Same 3 s-offset HR as above, but wornToleranceSec = 5 covers the gap — every sample kept.
        val start = 6_100_000L
        val n = 400
        val sess = listOf(session(start, n * 60L))
        val temps = (0 until n).map { skin(start + it * 60L, 3400) }
        val hrs = (0 until n).map { hr(start + it * 60L + 3) }
        val mean = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, wornToleranceSec = 5)
        assertEquals(34.0, mean!!, 1e-9)
    }

    @Test
    fun toleranceStillExcludesHrBeyondTheWindow() {
        // HR offset +30 s is outside a 5 s tolerance — still null, tolerance isn't unlimited.
        val start = 6_200_000L
        val n = 400
        val sess = listOf(session(start, n * 60L))
        val temps = (0 until n).map { skin(start + it * 60L, 3400) }
        val hrs = (0 until n).map { hr(start + it * 60L + 30) }
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, wornToleranceSec = 5))
    }

    @Test
    fun toleranceIsSymmetric() {
        // A skin-temp sample with its nearest valid HR BEFORE it (not after) is rescued the same way.
        val start = 6_300_000L
        val n = 400
        val sess = listOf(session(start, n * 60L))
        val temps = (0 until n).map { skin(start + it * 60L, 3400) }
        val hrs = (0 until n).map { hr(start + it * 60L - 2) }
        val mean = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, wornToleranceSec = 5)
        assertEquals(34.0, mean!!, 1e-9)
    }

    @Test
    fun toleranceReproducesTheGroundTruthedOuraNightShape() {
        // A shape modeled on the real 08-13/14 night: 644 skin-temp samples every ~60 s, valid HR
        // covering only ~46% of the window at unpredictable offsets (not exact seconds) — exact match
        // kept 296 (< 300 floor, null); a 5 s tolerance kept 634 (well past it). Model a sparse HR
        // stream (one sample per skin-temp sample) offset +1 s, which exact-match entirely misses but
        // any >=1 s tolerance entirely recovers.
        val start = 6_400_000L
        val n = 500
        val sess = listOf(session(start, n * 60L))
        val temps = (0 until n).map { skin(start + it * 60L, 3400) }
        val hrs = (0 until n).map { hr(start + it * 60L + 1) }
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps))
        val mean = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, wornToleranceSec = 5)
        assertEquals(34.0, mean!!, 1e-9)
    }

    @Test
    fun funnelToleranceMovesSamplesFromNotWornToKept() {
        // The funnel's bucket accounting must still sum to totalSamples, and the rescued samples move
        // specifically from droppedNotWorn into kept — not from any other bucket.
        val start = 6_500_000L
        val n = 400
        val sess = listOf(session(start, n * 60L))
        val temps = (0 until n).map { skin(start + it * 60L, 3400) }
        val hrs = (0 until n).map { hr(start + it * 60L + 3) }
        val exact = AnalyticsEngine.skinTempFunnel(sess, hrs, temps)
        assertEquals(n, exact.droppedNotWorn)
        assertEquals(0, exact.kept)
        val tolerant = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, wornToleranceSec = 5)
        assertEquals(0, tolerant.droppedNotWorn)
        assertEquals(n, tolerant.kept)
        assertEquals(exact.totalSamples, tolerant.totalSamples)
    }

    // ── skin-temp funnel diagnostic (#752) ──────────────────────────────────

    /** The kept-path: the funnel's mean is identical to [AnalyticsEngine.wornNightlySkinTempC], and the
     *  drop buckets + kept sum to the total (every sample accounted for once). Mirrors Swift
     *  testFunnelKeptPathMatchesMeanAndAccountsForEverySample. */
    @Test
    fun funnelKeptPathMatchesMeanAndAccountsForEverySample() {
        val start = 6_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 3400) } // 34 °C, all worn + in-window
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps)
        assertEquals(600, f.totalSamples)
        assertEquals(600, f.kept)
        assertEquals(f.totalSamples, f.droppedNotWorn + f.droppedOutOfWindow + f.droppedOutOfRange + f.kept)
        assertEquals(34.0, f.mean!!, 1e-9)
        assertFalse(f.isAbsent)
        assertEquals(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps), f.mean)
    }

    /** 4.0-style "skin temp absent": samples exist but NONE are worn → all loss to droppedNotWorn, mean
     *  absent. Mirrors Swift testFunnelAllNotWornExplainsAbsence. */
    @Test
    fun funnelAllNotWornExplainsAbsence() {
        val start = 7_000_000L
        val sess = listOf(session(start, 600))
        val temps = (0 until 600).map { skin(start + it, 3400) }
        val f = AnalyticsEngine.skinTempFunnel(sess, emptyList(), temps)
        assertEquals(600, f.totalSamples)
        assertEquals(600, f.droppedNotWorn)
        assertEquals(0, f.kept)
        assertTrue(f.isAbsent)
        assertTrue("the summary names the dominant gate: ${f.summary}", f.summary.contains("notWorn=600"))
    }

    /** Worn + in-window samples that drift to ambient (~22 °C) fail the worn-range gate → droppedOutOfRange.
     *  Mirrors Swift testFunnelOutOfRangeIsAttributedToRangeGate. */
    @Test
    fun funnelOutOfRangeIsAttributedToRangeGate() {
        val start = 8_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 2200) } // 22 °C ambient
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps)
        assertEquals(600, f.droppedOutOfRange)
        assertEquals(0, f.droppedNotWorn)
        assertEquals(0, f.kept)
        assertTrue(f.isAbsent)
    }

    /** Worn samples outside every in-bed span → droppedOutOfWindow; with NO session, every sample is out of
     *  window (legacy early-return parity). Mirrors Swift testFunnelOutOfWindowAndNoSession. */
    @Test
    fun funnelOutOfWindowAndNoSession() {
        val start = 9_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + 100_000 + it) }
        val temps = (0 until 600).map { skin(start + 100_000 + it, 3400) }
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps)
        assertEquals(600, f.droppedOutOfWindow)
        assertEquals(0, f.kept)
        assertTrue(f.isAbsent)
        val none = AnalyticsEngine.skinTempFunnel(emptyList(), hrs, temps)
        assertEquals(600, none.droppedOutOfWindow)
        assertTrue(none.isAbsent)
    }

    /** Below the min-samples floor: every sample kept but the mean is still absent (last gate); kept reports
     *  the survivor count. Mirrors Swift testFunnelBelowMinSamplesKeepsButMeanAbsent. */
    @Test
    fun funnelBelowMinSamplesKeepsButMeanAbsent() {
        val start = 10_000_000L
        val sess = listOf(session(start, 100))
        val hrs = (0 until 100).map { hr(start + it) }
        val temps = (0 until 100).map { skin(start + it, 3400) } // 100 < MIN_SKIN_TEMP_SAMPLES
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps)
        assertEquals(100, f.kept)
        assertTrue(f.minSamples > 100)
        assertTrue("kept < minSamples → no trusted mean", f.isAbsent)
    }

    // ── device-family-aware conversion (#938) ───────────────────────────────

    /** A WHOOP 4.0 worn night of `@76` decidegrees (~33.8 °C) produces a mean under WHOOP4 (raw/10) and none
     *  under the 5/MG centidegree scale (3.38 °C). Mirrors Swift testWhoop4WornNightProducesMeanUnderFamilyAwareScale. */
    @Test
    fun whoop4WornNightProducesMeanUnderFamilyAwareScale() {
        val start = 11_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 338) } // decidegrees for a 4.0
        assertNull(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, DeviceFamily.WHOOP5))
        assertEquals(33.8, AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, DeviceFamily.WHOOP4)!!, 1e-9)
    }

    /** A 5/MG worn night is identical whether family is defaulted or passed explicitly. Mirrors Swift
     *  testWhoop5NightUnchangedByFamilyParameter. */
    @Test
    fun whoop5NightUnchangedByFamilyParameter() {
        val start = 12_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 3400) } // 34 °C centidegrees
        val defaulted = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps)!!
        val explicit = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, DeviceFamily.WHOOP5)!!
        assertEquals(34.0, defaulted, 1e-9)
        assertEquals(defaulted, explicit, 0.0)
    }

    /** Mirrors Swift testFunnelFamilyAwareAttribution. */
    @Test
    fun funnelFamilyAwareAttribution() {
        val start = 13_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 338) }
        val w5 = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP5)
        assertEquals(600, w5.droppedOutOfRange)
        assertTrue(w5.isAbsent)
        val w4 = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP4)
        assertEquals(600, w4.kept)
        assertFalse(w4.isAbsent)
    }

    // ── samples banked under the old @72 mapping ────────────────────────────

    /** Old `@72` counts lie above the `@76` band: a night made only of them has no mean, whatever anchor is
     *  passed. Mirrors Swift testOldFrame72NightHasNoMean. */
    @Test
    fun oldFrame72NightHasNoMean() {
        val start = 20_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        for (raws in listOf(listOf(826, 840, 859), listOf(1250, 1290, 1329))) {
            val temps = (0 until 600).map { skin(start + it, raws[it % raws.size]) }
            for (anchor in listOf(null, 826.0, 1290.0)) {
                val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP4, anchor)
                assertEquals(600, f.droppedOutOfRange)
                assertEquals(0, f.kept)
                assertNull(f.mean)
            }
        }
    }

    /** Mirrors Swift testMixedOldAndNewNightAveragesOnlyFrame76. */
    @Test
    fun mixedOldAndNewNightAveragesOnlyFrame76() {
        val start = 21_000_000L
        val sess = listOf(session(start, 1200))
        val hrs = (0 until 1200).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 1290) } + (600 until 1200).map { skin(start + it, 338) }
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP4)
        assertEquals(600, f.droppedOutOfRange)
        assertEquals(600, f.kept)
        assertEquals(33.8, f.mean!!, 1e-9)
    }

    // ── anchor no longer moves a 4.0 night ──────────────────────────────────

    /** Mirrors Swift testWhoop4NightsDifferByTheRegisterDifference. */
    @Test
    fun whoop4NightsDifferByTheRegisterDifference() {
        fun nightMean(startTs: Long, raw: Int, anchor: Double?): Double {
            val sess = listOf(session(startTs, 600))
            val hrs = (0 until 600).map { hr(startTs + it) }
            val temps = (0 until 600).map { skin(startTs + it, raw) }
            return AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, DeviceFamily.WHOOP4, anchor)!!
        }
        for (anchor in listOf(null, 330.0, 1290.0)) {
            val n1 = nightMean(22_000_000L, 335, anchor)
            val n2 = nightMean(23_000_000L, 345, anchor)
            assertEquals(33.5, n1, 1e-9)
            assertEquals(1.0, n2 - n1, 1e-9)
        }
    }

    /** WHOOP5 is unchanged by the anchor parameter: a centidegree night is byte-identical with or without one.
     *  Mirrors Swift testWhoop5IgnoresAnchor. */
    @Test
    fun whoop5IgnoresAnchor() {
        val start = 24_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 3400) } // 34 °C centidegrees
        val noAnchor = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, DeviceFamily.WHOOP5, null)!!
        val withAnchor = AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps, DeviceFamily.WHOOP5, 1290.0)!!
        assertEquals(34.0, noAnchor, 1e-9)
        assertEquals(noAnchor, withAnchor, 1e-12)
    }

    /** Mirrors Swift testWhoop4OutOfBandCountAsOutOfRange. */
    @Test
    fun whoop4OutOfBandCountAsOutOfRangeAndBucketsSum() {
        val start = 25_000_000L
        val sess = listOf(session(start, 900))
        val hrs = (0 until 900).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 338) } +
            (600 until 750).map { skin(start + it, 150) } +
            (750 until 900).map { skin(start + it, 2047) }
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP4)
        assertEquals(900, f.totalSamples)
        assertEquals(300, f.droppedOutOfRange)
        assertEquals(600, f.kept)
        assertEquals(f.totalSamples, f.droppedNotWorn + f.droppedOutOfWindow + f.droppedOutOfRange + f.kept)
    }

    // ── seed → deviation (skin_temp baseline) ───────────────────────────────

    private val skinCfg = Baselines.metricCfg.getValue("skin_temp")

    @Test
    fun coldStart_belowSeed_baselineNotUsable() {
        // 3 nightly means (< minNightsSeed = 4): still CALIBRATING → skinTempDevC stays null.
        val nights: List<Double?> = listOf(33.5, 33.6, 33.4)
        assertFalse(Baselines.foldHistory(nights, skinCfg).usable)
    }

    @Test
    fun atSeed_usable_elevationShowsPositiveDeviation() {
        // 4 baseline nights ~33.5 °C; a +0.8 °C night surfaces as a clearly positive deviation —
        // the signal IllnessWatch reads as its skin-temp flag (fires at ≥ +0.6 °C).
        val nights: List<Double?> = listOf(33.5, 33.4, 33.6, 33.5)
        val base = Baselines.foldHistory(nights, skinCfg)
        assertTrue("4 valid nights must seed a usable skin-temp baseline", base.usable)
        val dev = Baselines.deviation(34.3, base).delta
        assertTrue("a +0.8 °C night must read as a clear positive deviation, was $dev", dev > 0.5)
    }

    /** #skin-diag: WHOOP 4.0 raw-band + resolved-anchor visibility. The funnel still reports the raw band and
     *  which anchor resolved; the anchor no longer changes the mapped median (raw/10). Mirrors the Swift twin. */
    @Test
    fun funnelSurfacesRawBandAndResolvedAnchorWhoop4() {
        val start = 10_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 338) }

        val g = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP4)
        assertEquals(338, g.rawMin)
        assertEquals(338, g.rawMedian)
        assertEquals(338, g.rawMax)
        assertEquals(600, g.inBandCount)
        assertEquals(Whoop4SkinTemp.ANCHOR_RAW, g.resolvedAnchorRaw!!, 1e-9)
        assertEquals(33.8, g.medianMappedC!!, 1e-9)
        assertEquals(600, g.kept)
        assertFalse(g.isAbsent)
        assertTrue("summary carries the raw line: ${g.summary}",
            g.summary.contains("skin-temp-raw: raw[min=338 p50=338 max=338]"))

        val d = AnalyticsEngine.skinTempFunnel(sess, hrs, temps, DeviceFamily.WHOOP4, 1290.0)
        assertEquals(1290.0, d.resolvedAnchorRaw!!, 1e-9)
        assertEquals(33.8, d.medianMappedC!!, 1e-9)
        assertEquals(600, d.kept)
        assertEquals(g.mean!!, d.mean!!, 0.0)
    }

    /** #skin-diag: the new observation fields never perturb the gate/mean — a kept-path night's mean stays
     *  byte-identical to [AnalyticsEngine.wornNightlySkinTempC], and 5/MG carries no anchor. */
    @Test
    fun funnelRawBandFieldsDoNotChangeMean() {
        val start = 11_000_000L
        val sess = listOf(session(start, 600))
        val hrs = (0 until 600).map { hr(start + it) }
        val temps = (0 until 600).map { skin(start + it, 3400) }
        val f = AnalyticsEngine.skinTempFunnel(sess, hrs, temps) // WHOOP5 default
        assertEquals(AnalyticsEngine.wornNightlySkinTempC(sess, hrs, temps), f.mean)
        assertNull("5/MG centidegree path has no anchor", f.resolvedAnchorRaw)
        assertEquals(3400, f.rawMedian)
    }
}
