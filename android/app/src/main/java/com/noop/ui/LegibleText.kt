package com.noop.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import com.noop.ui.forge.Forge
import com.noop.ui.forge.ForgeColors
import com.noop.ui.forge.ForgeDesign

/**
 * Accent and state colours are chosen to read as fills, rings and dots. As words on a light card the brighter ones
 * (yellow, orange, teal) fall well below a readable contrast, and further below it on a pale wash of themselves, where
 * a tinted button or a chip writes its label. Words and symbols in such a colour go through [legibleText] or
 * [legibleOnWash]: darkened in light only, as little as reaches 4.5:1 on the darkest surface of the theme on screen.
 * In dark both return the colour unchanged. The twin of `LegibleText` in StrandDesign.
 */
object LegibleText {
    const val MINIMUM_CONTRAST = 4.5

    fun contrast(a: Color, b: Color): Double {
        val l1 = a.luminance().toDouble()
        val l2 = b.luminance().toDouble()
        return (maxOf(l1, l2) + 0.05) / (minOf(l1, l2) + 0.05)
    }

    /** [color] laid over [ground] at [opacity], as a wash is drawn. */
    fun blended(color: Color, ground: Color, opacity: Float): Color = Color(
        red = color.red * opacity + ground.red * (1 - opacity),
        green = color.green * opacity + ground.green * (1 - opacity),
        blue = color.blue * opacity + ground.blue * (1 - opacity),
    )

    /**
     * [color] moved in 2 % steps until it reads on [ground] washed with the original colour at [wash] (0 for none):
     * towards black, or towards white on a ground too dark for black. A colour that already reads comes back as it was.
     */
    fun readable(color: Color, ground: Color, wash: Float = 0f): Color {
        val solid = color.copy(alpha = 1f)
        val behind = blended(solid, ground, wash)
        val end = if (contrast(Color.Black, behind) >= contrast(Color.White, behind)) Color.Black else Color.White
        var words = solid
        var step = 0
        while (contrast(words, behind) < MINIMUM_CONTRAST && step < 50) {
            step += 1
            words = blended(end, solid, step / 50f)
        }
        return if (step == 0) color else words.copy(alpha = color.alpha)
    }

    fun darkest(surfaces: List<Color>): Color = surfaces.minBy { it.luminance() }

    /** The darkest surface a Forge palette puts words on. */
    fun ground(colors: ForgeColors): Color = darkest(listOf(colors.canvas, colors.surface, colors.surfaceTop, colors.inset))
}

@Composable
private fun lightGround(): Color? {
    if (!Palette.isLight) return null
    if (!ForgeDesign.preview) return LegibleText.darkest(listOf(Palette.surfaceBase, Palette.surfaceRaised, Palette.surfaceInset))
    val colors = Forge.colors
    return if (colors.dark) null else LegibleText.ground(colors)
}

/** This colour as words on a card or the page: darkened in light until it reads, unchanged in dark. */
@Composable
fun Color.legibleText(): Color = lightGround()?.let { LegibleText.readable(this, it) } ?: this

/** This colour as words on a wash of itself at [opacity]: darkened in light until it reads there, unchanged in dark. */
@Composable
fun Color.legibleOnWash(opacity: Float): Color = lightGround()?.let { LegibleText.readable(this, it, opacity) } ?: this
