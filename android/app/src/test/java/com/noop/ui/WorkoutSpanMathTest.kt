package com.noop.ui

import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Test

/** The cases of the iPhone's `WorkoutSpanPickerTests`, in minutes from an hour's start. */
class WorkoutSpanMathTest {
    private val base = 1_800_000_000L
    private fun t(minutes: Double) = base + (minutes * 60).toLong()
    private fun t(minutes: Int) = base + minutes * 60L
    private val view = t(0)..t(240)
    private fun drag(mode: SpanDrag, at: Long, now: Long = t(240)) = WorkoutSpanMath.apply(mode, at, t(20), t(80), view, now)

    @Test fun anEdgeSnapsToTheMinuteAndNeverCrossesTheOther() {
        assertEquals(t(30) to t(80), drag(SpanDrag.Start, t(30.4)))
        assertEquals(t(79) to t(80), drag(SpanDrag.Start, t(95)))
        assertEquals(t(20) to t(200), drag(SpanDrag.End, t(239), now = t(200)))
    }

    @Test fun theWholeSpanMovesAndStopsAtTheEdgeOfThePicture() {
        assertEquals(t(0) to t(60), drag(SpanDrag.Move(10 * 60, 60 * 60), t(5)))
        assertEquals(t(40) to t(100), drag(SpanDrag.Move(10 * 60, 60 * 60), t(50)))
    }

    @Test fun drawingBackwardsIsASpanToo() {
        assertEquals(t(90) to t(120), drag(SpanDrag.Create(t(120)), t(90)))
        assertEquals(t(100) to t(101), drag(SpanDrag.Create(t(100)), t(100)))
    }

    @Test fun thePictureShowsWhatCameBeforeAndEndsNow() {
        val v = WorkoutSpanMath.focus(t(100), t(130), t(150))
        assertEquals(t(150), v.last)
        assertEquals(2 * 3600L, v.last - v.first)
        val day = WorkoutSpanMath.day(base, base + 60, ZoneOffset.UTC)
        assertEquals(0L, day.first % 86_400)
        assertEquals(base + 60, day.last)
    }
}
