package com.noop.ui

import androidx.compose.ui.graphics.Color
import com.noop.ui.forge.ForgeColorProfile
import com.noop.ui.forge.forgeColors
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Words in an accent or state colour read in light: at least 4.5:1 on every surface of every theme and on a wash of
 * the same colour there. The twin of `LegibleTextTests` in StrandDesign.
 */
class LegibleTextTest {
    private val tints = listOf(0xFF007AFF, 0xFFF05A00, 0xFF30B0C7, 0xFF34C759, 0xFFFF3B30, 0xFFFFCC00, 0xFFFF9500,
                               0xFFFF8A1F, 0xFFD42A1C, 0xFFAF52DE, 0xFFFFFFFF).map { Color(it) }
    private val washes = listOf(0f, 0.12f, 0.14f, 0.18f, 0.22f)

    @Test fun everyTintReadsOnItsOwnWashOnEverySurfaceOfEveryTheme() {
        for (profile in ForgeColorProfile.entries) {
            val colors = forgeColors(dark = false, newDesign = true, profile = profile)
            val ground = LegibleText.ground(colors)
            for (tint in tints + listOf(colors.accent, colors.charge, colors.effort, colors.rest, colors.trainingAccent)) {
                for (wash in washes) {
                    val words = LegibleText.readable(tint, ground, wash)
                    // Lumen is dark in both appearances; a theme like it is held to its darkest surface only.
                    val surfaces = listOf(colors.canvas, colors.surface, colors.surfaceTop, colors.inset)
                        .filter { it == ground || LegibleText.contrast(it, Color.Black) > 7 }
                    for (surface in surfaces) {
                        val ratio = LegibleText.contrast(words, LegibleText.blended(tint, surface, wash))
                        assertTrue("$profile $tint on $surface washed $wash: $ratio", ratio >= LegibleText.MINIMUM_CONTRAST - 0.01)
                    }
                }
            }
        }
    }

    @Test fun thePlainColourDidNotReadThere() {
        for (hex in listOf(0xFF007AFF, 0xFFF05A00, 0xFF30B0C7, 0xFFFFCC00)) {
            assertTrue(LegibleText.contrast(Color(hex), LegibleText.blended(Color(hex), Color.White, 0.18f)) < 3.5)
        }
    }

    @Test fun aColourThatReadsIsLeftAlone() {
        val navy = Color(0xFF1A1A66)
        assertEquals(navy, LegibleText.readable(navy, Color.White, 0.18f))
    }

    @Test fun wordsReadOnTheSolidFillsOfEveryTheme() {
        for (profile in ForgeColorProfile.entries) for (dark in listOf(false, true)) {
            val colors = forgeColors(dark = dark, newDesign = true, profile = profile)
            for ((ink, fill) in listOf(colors.onAccent to colors.accentFill, colors.onTrainingAccent to colors.trainingFill)) {
                val ratio = LegibleText.contrast(ink, fill)
                assertTrue("$profile dark $dark $ink on $fill: $ratio", ratio >= LegibleText.MINIMUM_CONTRAST - 0.01)
            }
            for (tint in tints) {
                val ink = LegibleText.ink(colors.onAccent, tint, dark)
                val ratio = LegibleText.contrast(ink, LegibleText.fill(tint, ink))
                assertTrue("$profile dark $dark $ink on $tint: $ratio", ratio >= LegibleText.MINIMUM_CONTRAST - 0.01)
            }
        }
    }

    /** The same numbers as Swift's `testTheSolidFillsOfBlueAndOrange`. */
    @Test fun theSolidFillsMatchTheIPhones() {
        for ((tint, want) in mapOf(0xFF007AFF to 0xFF0070EB, 0xFF0A84FF to 0xFF0974E0, 0xFFF05A00 to 0xFFCA4C00)) {
            val fill = LegibleText.fill(Color(tint), Color.White)
            assertEquals(Color(want).red, fill.red, 0.006f)
            assertEquals(Color(want).green, fill.green, 0.006f)
            assertEquals(Color(want).blue, fill.blue, 0.006f)
        }
        val orange = Color(0xFFFF7A00)
        assertEquals(orange, LegibleText.fill(orange, Color.Black))
        assertEquals(Color.Black, LegibleText.ink(Color.White, orange, dark = true))
        assertEquals(Color.White, LegibleText.ink(Color.White, Color(0xFF0A84FF), dark = true))
    }

    /** The same steps as Swift: both ends land on the same colour for the same ground. */
    @Test fun theInkMatchesTheIPhones() {
        val ground = Color(0xFFE9E9EE)
        for ((tint, ink) in mapOf(0xFF007AFF to 0xFF0058B8, 0xFFF05A00 to 0xFF9E3B00, 0xFF30B0C7 to 0xFF1C6673)) {
            val words = LegibleText.readable(Color(tint), ground, 0.18f)
            val want = Color(ink)
            assertEquals(want.red, words.red, 0.006f)
            assertEquals(want.green, words.green, 0.006f)
            assertEquals(want.blue, words.blue, 0.006f)
        }
    }
}
