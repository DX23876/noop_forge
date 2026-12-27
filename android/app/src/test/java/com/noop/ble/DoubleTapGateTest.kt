package com.noop.ble

import com.noop.ble.DoubleTapGate.Answer
import org.junit.Assert.assertEquals
import org.junit.Test

/** The iPhone's `FrameRouterDoubleTapDedupTests` on this phone: one tap acts once, and every further tap acts again. */
class DoubleTapGateTest {
    private val ts = 1_780_910_464L

    @Test fun twoTapsInARowAreTwo() {
        val gate = DoubleTapGate()
        assertEquals(Answer.Take, gate.answer(ts, 0))
        assertEquals(Answer.Take, gate.answer(ts + 3, 3_000))
    }

    @Test fun theSameEventComingBackIsNoSecondTap() {
        val gate = DoubleTapGate()
        assertEquals(Answer.Take, gate.answer(ts, 0))
        assertEquals(Answer.Replayed(ts), gate.answer(ts, 10_000))
        assertEquals(Answer.Replayed(ts), gate.answer(ts, 20_000))
    }

    /** Remembering the last one alone would take each of these again. */
    @Test fun twoTapsComingBackInTurnsStayTwo() {
        val gate = DoubleTapGate()
        gate.answer(ts, 0)
        gate.answer(ts + 5, 5_000)
        assertEquals(Answer.Replayed(ts), gate.answer(ts, 12_000))
        assertEquals(Answer.Replayed(ts + 5), gate.answer(ts + 5, 12_100))
        assertEquals(Answer.Replayed(ts), gate.answer(ts, 20_000))
    }

    @Test fun aTapWithoutATimeIsATap() {
        val gate = DoubleTapGate()
        assertEquals(Answer.Take, gate.answer(null, 0))
        assertEquals(Answer.Take, gate.answer(null, 5_000))
    }

    @Test fun aSecondTapWithinTheSameMomentIsLeftOut() {
        val gate = DoubleTapGate()
        assertEquals(Answer.Take, gate.answer(ts, 0))
        assertEquals(Answer.TooSoon(1_000), gate.answer(ts + 1, 1_000))
        // The pause runs from the last tap taken, not from the one left out.
        assertEquals(Answer.Take, gate.answer(ts + 2, 1_300))
    }

    @Test fun aStrapClockThatJumpsKeepsWorking() {
        val gate = DoubleTapGate()
        for (i in 0 until 200L) assertEquals(Answer.Take, gate.answer(ts + i * 2, i * 2_000))
        assertEquals(Answer.Take, gate.answer(ts - 90_000, 1_000_000))
        assertEquals(Answer.Replayed(ts - 90_000), gate.answer(ts - 90_000, 1_010_000))
    }
}
