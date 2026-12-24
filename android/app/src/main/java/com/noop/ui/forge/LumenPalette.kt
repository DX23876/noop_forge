package com.noop.ui.forge

import androidx.compose.ui.graphics.Color

// Analysis migration required: no. Drawing colours of the Lumen Today set.

/**
 * The Lumen widget set's own colours, the one place its literal colours live (iOS `LumenPalette`).
 *
 * Text, surfaces, the accent and the Charge, Effort and Rest colours come from the theme ([Forge.colors]). What stays
 * literal is the set's drawing: each tile's gradient icon, the three stress steps, the heart-rate zones, the day
 * curve's line and the breathing orb's glass. They are part of the widgets' look, not of a theme, and appear only while
 * a theme offering the set is chosen. Copied with attribution (ATTRIBUTION.md, "NOOP Forge: work adopted from other
 * people").
 */
internal object LumenPalette {
    /** A gradient icon's top and bottom colour. */
    data class Tint(val top: Color, val bottom: Color)

    private fun c(argb: Long) = Color(argb)
    private fun tint(top: Long, bottom: Long) = Tint(c(top), c(bottom))

    // Tile icons.
    val heart = tint(0xFFFF8A98, 0xFFD93A55) // theme-ok: the set's own drawing colour
    val effort = tint(0xFFA8F0F2, 0xFF1FA6B8) // theme-ok: the set's own drawing colour
    val steps = tint(0xFFD4F27A, 0xFF7AA81E) // theme-ok: the set's own drawing colour
    val calories = tint(0xFFFFB56E, 0xFFE0622A) // theme-ok: the set's own drawing colour
    val stress = tint(0xFF7FE6D6, 0xFF1F9C8F) // theme-ok: the set's own drawing colour
    val bedtime = tint(0xFFB7C0FF, 0xFF5B52E0) // theme-ok: the set's own drawing colour
    val debt = tint(0xFFD2B3FF, 0xFF7B4FD6) // theme-ok: the set's own drawing colour
    val workout = tint(0xFF8FE39B, 0xFF2F9A47) // theme-ok: the set's own drawing colour
    val weight = tint(0xFF8FDCEB, 0xFF2A8FB0) // theme-ok: the set's own drawing colour
    val cycle = tint(0xFFFFA3CC, 0xFFD2468C) // theme-ok: the set's own drawing colour
    val breathe = tint(0xFF9BE7FF, 0xFF1E9BD7) // theme-ok: the set's own drawing colour
    val charge = tint(0xFFA6F0B8, 0xFF2FA85A) // theme-ok: the set's own drawing colour
    val sleep = tint(0xFFA9C8F5, 0xFF3F78C9) // theme-ok: the set's own drawing colour
    val food = tint(0xFF9FF0C4, 0xFF23A866) // theme-ok: the set's own drawing colour
    val foodOver = tint(0xFFFFD08A, 0xFFD98A1E) // theme-ok: the set's own drawing colour
    val rhythm = tint(0xFFFFC9A8, 0xFFD9743A) // theme-ok: the set's own drawing colour

    /** The three stress steps as a tile icon: low, medium, high. */
    val stressSteps = listOf(tint(0xFF8FC2FF, 0xFF2F6FD6), tint(0xFF8FE8B8, 0xFF2E9E6A), // theme-ok: the set's own drawing colour
                             tint(0xFFFFC48A, 0xFFD9781A)) // theme-ok: the set's own drawing colour

    // Stress steps on cards.
    val stressLow = c(0xFF5B9BE0) // theme-ok: the set's own drawing colour
    val stressMedium = c(0xFF5FCF9A) // theme-ok: the set's own drawing colour
    val stressHigh = c(0xFFF2A65C) // theme-ok: the set's own drawing colour

    // Ink beyond the theme's three text tones.
    /** The set's quiet grey for labels and axis words. */
    val faint = c(0xFF7F8A85) // theme-ok: the set's own drawing colour
    /** A chevron that sits back from the text. */
    val chevronDim = c(0xFF57605C) // theme-ok: the set's own drawing colour
    /** A softer ink for a one-line card. */
    val inkSoft = c(0xFFC6CEC9) // theme-ok: the set's own drawing colour
    /** Running copy under a title. */
    val copy = c(0xFFABB3AE) // theme-ok: the set's own drawing colour
    /** The lighter night tone, for a moon over the sleep band. */
    val nightLight = c(0xFF9AA7E0) // theme-ok: the set's own drawing colour
    /** The light blue of active energy and the orb's highlight. */
    val blueLight = c(0xFF9FE2FB) // theme-ok: the set's own drawing colour
    /** The heart card's live dot. */
    val red = c(0xFFF0605D) // theme-ok: the set's own drawing colour
    /** Pure white for gloss, strokes and the tile glyph: the same under every theme the set is drawn in. */
    val white = Color.White // theme-ok: gloss and glyph white, the set's own drawing
    /** The shadow under a tile glyph. */
    val black = Color.Black // theme-ok: glyph shadow, the set's own drawing

    /** Heart-rate zones: below zone 1, then zones 1 to 5. */
    val zones = listOf(c(0xFF7C8C96), c(0xFF4FB8E8), c(0xFF6FCFB4), // theme-ok: the set's own drawing colour
                       c(0xFFD2F04A), c(0xFFF2B45C), c(0xFFEF7A5A)) // theme-ok: the set's own drawing colour

    /** The day curve's line, top to bottom, and its area. */
    val dayLine = listOf(c(0xFFF29A5C), c(0xFFC8B27A), c(0xFF6FCFB4), c(0xFF5FB8A8)) // theme-ok: the set's own drawing colour
    val dayArea = c(0xFF6FCFB4) // theme-ok: the set's own drawing colour

    // The breathing orb.
    val orbBall = listOf(c(0xFF9FE2FB), c(0xFF2FB2F0), c(0xFF0A5F92)) // theme-ok: the set's own drawing colour
    val orbShadow = c(0xFF0B6FA8) // theme-ok: the set's own drawing colour
    val orbDeep = c(0xFF042A42) // theme-ok: the set's own drawing colour
    val orbLabel = c(0xFFF6FDFF) // theme-ok: the set's own drawing colour
}
