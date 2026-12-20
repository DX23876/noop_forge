package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

/**
 * The day chart's day-scale band sleep_state buckets (0 wake / 1 still / 2 asleep / 3 up) show a state the
 * strap reported, never the mean of the codes. Synthetic rows: in the three mixtures below the
 * rounded mean is a state that was never reported.
 * Swift twin: `BandSleepStateBucketsTests`.
 */
class BandSleepStateBucketsTest {
    private val wake = 0; private val still = 1; private val asleep = 2; private val up = 3

    private fun rows(start: Long, counts: List<Pair<Int, Int>>): List<Pair<Long, Int>> {
        val out = mutableListOf<Pair<Long, Int>>()
        for ((state, n) in counts) repeat(n) { out.add((start + out.size) to state) }
        return out
    }

    @Test fun aWakeAndUpBucketNeverShowsStillOrAsleep() {
        val cases = listOf(
            listOf(wake to 134, up to 68) to wake,
            listOf(wake to 65, up to 235) to up,
            listOf(wake to 132, up to 168) to up,
        )
        for ((counts, expected) in cases) {
            val out = dominantBandStateBuckets(rows(1_800_000_000L, counts), 300L)
            assertEquals("$counts", listOf(expected), out.map { it.second })
        }
    }

    @Test fun everyBucketShowsAStateReportedInIt() {
        val rng = Random(7)
        repeat(500) {
            val present = listOf(wake, still, asleep, up).shuffled(rng).take(rng.nextInt(1, 5))
            val samples = rows(1_800_000_000L, present.map { it to rng.nextInt(1, 121) })
            for ((ts, state) in dominantBandStateBuckets(samples, 300L)) {
                val reported = samples.filter { it.first / 300 * 300 == ts }.map { it.second }.toSet()
                assertTrue("$present -> $ts $state", state in reported)
            }
        }
    }

    @Test fun aTieGoesToTheStateReportedLast() {
        assertEquals(listOf(wake), dominantBandStateBuckets(rows(1_800_000_000L, listOf(asleep to 150, wake to 150)), 300L).map { it.second })
        assertEquals(listOf(asleep), dominantBandStateBuckets(rows(1_800_000_000L, listOf(wake to 150, asleep to 150)), 300L).map { it.second })
    }

    @Test fun singleStateBucketsGapsAndOrderAreKept() {
        val start = 1_800_000_000L
        val samples = rows(start, listOf(asleep to 300)) + rows(start + 1_200, listOf(still to 300))
        val out = dominantBandStateBuckets(samples.reversed(), 300L)
        assertEquals(listOf(start, start + 1_200), out.map { it.first })
        assertEquals(listOf(asleep, still), out.map { it.second })
        assertTrue(dominantBandStateBuckets(emptyList(), 300L).isEmpty())
    }
}
