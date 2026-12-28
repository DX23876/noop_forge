package com.noop.ui.forge

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Lumen set's layout rules and its pure drawing helpers (iOS `ForgeTodayWidgets` rows, `LumenOrbCard`, `LumenDayCard`). */
class LumenSetTest {
    private fun tile(id: String, key: String = "tile.steps") = TodayWidget(id, TodayWidget.Kind.Lumen, key)
    private fun m(id: String) = TodayWidget(id, TodayWidget.Kind.Measure, "hrv")

    @Test fun piecesHaveTheirOneSize() {
        assertEquals(TodayWidget.Size.Small, tile("a").size)
        assertEquals(TodayWidget.Size.Wide, tile("b", "card.orb").size)
        // A key this build does not know is drawn nowhere, and holds no tile slot.
        assertEquals(TodayWidget.Size.Wide, tile("c", "tile.future").size)
        assertFalse(tile("a").resizable)
    }

    @Test fun forgeDrawsTheSamePiecesInItsOwnColours() {
        val forge = ThemeCatalog.forgeHeat
        assertEquals(FORGE_SET_ID, forge.widgetSet)
        // Every mark reads on the theme's card, by day and by night (3:1, as the theme's own lines), its words at 4.5:1.
        for ((tones, fill) in listOf(LumenTones.forgeLight to forge.colors.surface.light, LumenTones.forgeDark to forge.colors.surface.dark)) {
            val card = Color(fill)
            fun ratio(c: Color): Float {
                val a = c.luminance(); val b = card.luminance()
                return (maxOf(a, b) + 0.05f) / (minOf(a, b) + 0.05f)
            }
            val marks = listOf(tones.heart, tones.effort, tones.steps, tones.calories, tones.stress, tones.bedtime, tones.debt,
                               tones.workout, tones.weight, tones.cycle, tones.breathe, tones.charge, tones.sleep, tones.food,
                               tones.foodOver, tones.rhythm, tones.stressLow, tones.stressMedium, tones.stressHigh,
                               tones.activeEnergy, tones.red) + tones.stressSteps + tones.zones + tones.dayLine
            marks.forEachIndexed { i, c -> assertTrue("mark $i: ${ratio(c)}", ratio(c) >= 3f) }
            for (c in listOf(tones.copy, tones.inkSoft, tones.faint)) assertTrue("${ratio(c)}", ratio(c) >= 4.5f)
        }
    }

    @Test fun setTilesGoTwoToARowOfTheirOwn() {
        val rows = TodayWidgets.rows(listOf(m("a"), tile("b"), tile("c"), tile("d"), m("e"), m("f")), columns = 3)
        assertEquals(listOf(listOf("a"), listOf("b", "c"), listOf("d"), listOf("e", "f")), rows.map { r -> r.map { it.id } })
        assertEquals(2, TodayWidgets.rowColumns(tile("b"), 3))
        assertEquals(3, TodayWidgets.rowColumns(tile("o", "card.day"), 3))
    }

    @Test fun cycleTileOnlyWhileTracking() {
        assertTrue(LumenPiece.shows("tile.cycle", cycle = true))
        assertFalse(LumenPiece.shows("tile.cycle", cycle = false))
        assertTrue(LumenPiece.shows("card.orb", cycle = false))
        assertFalse(LumenPiece.shows("nope", cycle = true))
        assertEquals(27, LumenPiece.entries.size)
        assertEquals(15, LumenPiece.entries.count { it.isTile })
    }

    @Test fun movingStepsOverHiddenWidgets() {
        val list = listOf(m("a"), tile("hidden"), m("b"), m("c"))
        val shown = listOf("a", "b", "c")
        assertEquals(listOf("b", "hidden", "a", "c"), TodayWidgets.shift(list, "a", 1, shown).map { it.id })
        assertEquals(list, TodayWidgets.shift(list, "a", -1, shown))
        assertEquals(list, TodayWidgets.shift(list, "c", 1, shown))
    }

    @Test fun storedPiecesSurviveTheCodec() {
        val list = listOf(tile("a", "tile.heart"), tile("b", "card.orb"))
        assertEquals(list, TodayWidgets.decode(TodayWidgets.encode(list)))
    }

    @Test fun orbBreathesInHoldsOutHolds() {
        assertEquals(0.0, lumenOrbFill(0.0), 1e-9)
        assertEquals(0.5, lumenOrbFill(2.0), 1e-9)
        assertEquals(1.0, lumenOrbFill(6.0), 1e-9)
        assertEquals(0.5, lumenOrbFill(10.0), 1e-9)
        assertEquals(0.0, lumenOrbFill(14.0), 1e-9)
        assertEquals(listOf(0, 1, 2, 1), listOf(1.0, 5.0, 9.0, 13.0).map(::lumenOrbWord))
    }

    @Test fun dayDomainNeverInvertsAndSkipsNaN() {
        assertEquals(30.0 to 45.0, lumenDayDomain(listOf(10.0, Double.NaN)))
        assertEquals(45.0 to 125.0, lumenDayDomain(emptyList()))
        val (lo, hi) = lumenDayDomain(listOf(58.0, 61.0))
        assertTrue(hi - lo >= 15)
        assertEquals(5.0, lumenNiceStep(Double.NaN), 0.0)
        assertEquals(10.0, lumenNiceStep(7.0), 0.0)
    }
}
