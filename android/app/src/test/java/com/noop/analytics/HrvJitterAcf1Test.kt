package com.noop.analytics

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/** [HrvAnalyzer.successiveDiffAcf1], twin of Swift `HrvJitterAcf1Tests`. */
class HrvJitterAcf1Test {
    private var state = 0L
    private fun noise(): Double {
        state = state * 6364136223846793005L + 1442695040888963407L
        return (state ushr 11).toDouble() / (1L shl 53).toDouble() * 2 - 1
    }

    private fun acf(nn: List<Double>) = HrvAnalyzer.successiveDiffAcf1(nn, nn.indices.map { it > 0 })

    @Test fun slowTachogramIsNearOne() {
        val nn = (0 until 600).map { 1000 + 40 * sin(2 * PI * it / 60) }
        assertTrue(acf(nn)!! > 0.98)
    }

    @Test fun breathingLineGivesCosTwoPiF() {
        for (f in listOf(0.25, 1.0 / 3.0, 0.2)) {
            val nn = (0 until 3000).map { 1000 + 50 * cos(2 * PI * f * it) }
            assertEquals(cos(2 * PI * f), acf(nn)!!, 0.01)
        }
    }

    @Test fun whiteIntervalNoiseIsMinusOneHalf() {
        state = 7
        val nn = (0 until 20_000).map { 1000 + 40 * noise() }
        assertEquals(-0.5, acf(nn)!!, 0.02)
    }

    @Test fun whiteBeatTimeNoiseIsMinusTwoThirds() {
        state = 11
        val times = (0 until 20_001).map { it * 1000.0 + 40 * noise() }
        val nn = (1 until times.size).map { times[it] - times[it - 1] }
        assertEquals(-2.0 / 3.0, acf(nn)!!, 0.02)
    }

    /** A lag-1 pair needs three adjacent beats: a gap removes one difference and the two pairs that use it. */
    @Test fun gapBreaksDifferencesAndPairs() {
        state = 3
        val nn = (0 until 80).map { 900 + 60 * noise() }
        val contiguous = nn.indices.map { it > 0 && it != 40 }
        val diffs = HashMap<Int, Double>()
        for (i in 1 until nn.size) if (contiguous[i]) diffs[i] = nn[i] - nn[i - 1]
        val matched = (1 until nn.size).mapNotNull { i ->
            val a = diffs[i] ?: return@mapNotNull null
            val b = diffs[i - 1] ?: return@mapNotNull null
            a to b
        }
        assertEquals(78, diffs.size)
        assertEquals(76, matched.size)
        val curMean = matched.sumOf { it.first } / matched.size
        val prevMean = matched.sumOf { it.second } / matched.size
        var lag = 0.0
        var cur = 0.0
        var prev = 0.0
        for ((a, b) in matched) {
            lag += (a - curMean) * (b - prevMean)
            cur += (a - curMean) * (a - curMean)
            prev += (b - prevMean) * (b - prevMean)
        }
        assertEquals(lag / sqrt(cur * prev), HrvAnalyzer.successiveDiffAcf1(nn, contiguous)!!, 1e-12)
    }

    /** Regression: 30 differences but 1 lag-1 pair returned −15 in the first version. */
    @Test fun fragmentedSeriesIsNilBelowMinPairsAndBoundedAbove() {
        val nn = mutableListOf(1000.0, 900.0, 1000.0)
        val contiguous = mutableListOf(false, true, true)
        for (k in 0 until 28) {
            nn += listOf(1000.0, if (k % 2 == 0) 1001.0 else 999.0)
            contiguous += listOf(false, true)
        }
        assertEquals(30, contiguous.count { it })
        assertNull(HrvAnalyzer.successiveDiffAcf1(nn, contiguous))

        state = 19
        for (keep in listOf(0.5, 0.6, 0.75, 0.9)) {
            repeat(50) {
                val series = (0 until 400).map { 900 + 150 * noise() }
                val flags = (0 until 400).map { i -> i > 0 && (noise() + 1) / 2 < keep }
                HrvAnalyzer.successiveDiffAcf1(series, flags)?.let {
                    assertTrue(it >= -1 - 1e-12 && it <= 1 + 1e-12)
                }
            }
        }
    }

    /** Regression: a shared mean over all differences turned 30 anticorrelated pairs from −1 into +0.98. */
    @Test fun isolatedDifferencesDoNotMoveTheCorrelation() {
        val nn = mutableListOf<Double>()
        val contiguous = mutableListOf<Boolean>()
        for (k in 0 until 30) {
            val a = 10.0 + k
            nn += listOf(1000.0, 1000.0 + a, 1000.0)
            contiguous += listOf(false, true, true)
        }
        assertEquals(-1.0, HrvAnalyzer.successiveDiffAcf1(nn, contiguous)!!, 1e-12)
        repeat(30) {
            nn += listOf(1000.0, 1100.0)
            contiguous += listOf(false, true)
        }
        assertEquals(-1.0, HrvAnalyzer.successiveDiffAcf1(nn, contiguous)!!, 1e-12)
    }

    @Test fun nilWhenTooFewPairsOrNoSpread() {
        val short = (0 until HrvAnalyzer.MIN_ACF1_PAIRS + 1).map { 1000 + (it % 3) * 10.0 }
        assertNull(acf(short))
        assertNotNull(acf(short + 1010.0))
        assertNull(acf(List(100) { 1000.0 }))
        assertNull(acf(emptyList()))
        val alternating = (0 until 100).map { 1000.0 + (it % 2) * 10 }
        assertNull(HrvAnalyzer.successiveDiffAcf1(alternating, alternating.indices.map { it % 2 == 1 }))
    }
}
