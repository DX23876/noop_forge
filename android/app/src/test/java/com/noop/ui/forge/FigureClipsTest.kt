package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The clips' description and the way they carry the figure (iOS `FigureClips`, `Tools/figure_clips.py`). */
class FigureClipsTest {
    private val book = """{"pixelsPerPoint": 2, "framesPerSecond": 24, "clips": [
        {"name": "walkL", "frames": 2, "width": 200, "height": 340, "anchor": 120, "floor": 330, "way": [0, -10, -30]},
        {"name": "halt", "frames": 1, "width": 160, "height": 344, "anchor": 80, "floor": 336, "way": [0, -4]}]}"""

    @Test fun aClipCarriesTheFigureBetweenItsFrames() {
        val walk = FigureClips.parse(book, null, null)!!.clips(listOf("walkL")).single()
        assertEquals(0f, walk.moved(-1f), 0f)
        assertEquals(-5f, walk.moved(0.5f), 0.001f)
        assertEquals(-20f, walk.moved(1.5f), 0.001f)
        assertEquals(-30f, walk.moved(9f), 0f)
    }

    @Test fun whoArrivesEndsWhereTheyStand() {
        val clips = FigureClips.parse(book, null, null)!!
        val way = clips.clips(listOf("walkL", "halt", "speak"))
        // A gesture the figure does not have is left out; the way itself is there.
        assertEquals(listOf("walkL", "halt"), way.map { it.name })
        assertEquals(34f, FigureRun(clips, way, arrives = true).start, 0.001f)
        assertEquals(0f, FigureRun(clips, way, arrives = false).start, 0f)
        assertTrue(clips.has(listOf("walkL", "halt")))
        assertFalse(clips.has(listOf("start", "walkR")))
        assertFalse(clips.has(emptyList()))
    }

    @Test fun theStageHoldsEveryClipAroundTheFigure() {
        val stage = FigureClips.parse(book, null, null)!!.stage
        assertEquals(120f, stage.width, 0.001f)
        assertEquals(173f, stage.height, 0.001f)
        assertEquals(5f, stage.below, 0.001f)
    }

    @Test fun aBrokenDescriptionIsNoFigureWithClips() {
        assertNull(FigureClips.parse("{}", null, null))
        assertNull(FigureClips.parse("""{"pixelsPerPoint": 2, "framesPerSecond": 24, "clips": []}""", null, null))
    }
}
