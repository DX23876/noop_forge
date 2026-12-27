package com.noop.ui

import com.noop.core.CoreFix
import org.junit.Assert.assertEquals
import org.junit.Test

/** The laps of a finished workout are counted again from its positions and taps, in the order in which they happened. */
class TrackReplayTest {
    private fun fix(ts: Double) = CoreFix(48.0, 11.0, ts, 5.0)
    private fun told(fixes: List<CoreFix>, marks: List<LiveExtras.Mark>) =
        LiveExtras.replay(fixes, marks).map { s -> s.mark?.let { "${it.what}@${it.ts.toInt()}" } ?: s.fixes.joinToString(",") { it.ts.toInt().toString() } }

    @Test fun aTapComesAfterThePositionsBeforeIt() {
        assertEquals(listOf("1,2", "tap@2", "3", "lane@4", "5"),
            told(listOf(1.0, 2.0, 3.0, 5.0).map(::fix), listOf(LiveExtras.Mark(2.0, "tap"), LiveExtras.Mark(4.0, "lane", 3))))
    }

    @Test fun tapsAloneCountIndoors() = assertEquals(listOf("tap@10", "undo@11"), told(emptyList(), listOf(LiveExtras.Mark(10.0, "tap"), LiveExtras.Mark(11.0, "undo"))))

    @Test fun withoutATapAllPositionsGoAtOnce() = assertEquals(listOf("1,2"), told(listOf(fix(1.0), fix(2.0)), emptyList()))
}
