package com.noop.ui.forge

import android.content.res.Configuration
import android.content.res.Resources
import androidx.compose.ui.graphics.Color
import com.noop.ui.AppearanceMode
import com.noop.ui.AppearancePrefs

// Analysis migration required: no. Drawing colours of the Lumen and Forge Today set.

/**
 * The Today set's own colours, the one place its literal colours live, once for Lumen and once for Forge (iOS
 * `LumenPalette`, same values).
 *
 * Text, surfaces, the accent and the Charge, Effort and Rest colours come from the theme ([Forge.colors]). What stays
 * literal is the set's drawing: each measure's colour, the three stress steps, the heart-rate zones, the day curve's line
 * and the breathing orb's glass. A theme picks one by the set it names (`Theme.widgetSet`): Lumen's colours are made for
 * its dark canvas alone, Forge's glow from steel over amber to orange and carry a darker tone for the light appearance.
 * Lumen's are copied with attribution (ATTRIBUTION.md, "NOOP Forge: work adopted from other people").
 */
internal object LumenPalette {
    private val now: LumenTones get() = when {
        !forgeSetOffered() -> LumenTones.lumen
        forgeSetDark() -> LumenTones.forgeDark
        else -> LumenTones.forgeLight
    }

    val heart get() = now.heart
    val effort get() = now.effort
    val steps get() = now.steps
    val calories get() = now.calories
    val stress get() = now.stress
    val bedtime get() = now.bedtime
    val debt get() = now.debt
    val workout get() = now.workout
    val weight get() = now.weight
    val cycle get() = now.cycle
    val breathe get() = now.breathe
    val charge get() = now.charge
    val sleep get() = now.sleep
    val food get() = now.food
    val foodOver get() = now.foodOver
    val rhythm get() = now.rhythm
    val stressSteps get() = now.stressSteps
    val stressLow get() = now.stressLow
    val stressMedium get() = now.stressMedium
    val stressHigh get() = now.stressHigh
    val faint get() = now.faint
    val chevronDim get() = now.chevronDim
    val inkSoft get() = now.inkSoft
    val copy get() = now.copy
    val muted get() = now.muted
    val nightLight get() = now.nightLight
    val activeEnergy get() = now.activeEnergy
    val red get() = now.red
    val stroke get() = now.stroke
    val zones get() = now.zones
    val dayLine get() = now.dayLine
    val dayArea get() = now.dayArea
    val orbBall get() = now.orbBall
    val orbRim get() = now.orbRim
    val orbDeep get() = now.orbDeep
    val orbLabel get() = now.orbLabel
    /** Pure white for the orb's glass and the light on it: the same under every theme the set is drawn in. */
    val white = Color.White // theme-ok: glass, the set's own drawing
}

/** Light or dark for the drawing code, which cannot ask the composition ([forgeDark] with the same answer). */
private fun forgeSetDark(): Boolean = when (AppearancePrefs.mode) {
    AppearanceMode.LIGHT -> false
    AppearanceMode.DARK -> true
    AppearanceMode.SYSTEM ->
        Resources.getSystem().configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
}

/** One look's worth of the set's colours. */
internal class LumenTones(
    // Measures: a tile's symbol, its ring and a figure that asks for something.
    val heart: Color,
    val effort: Color,
    val steps: Color,
    val calories: Color,
    val stress: Color,
    val bedtime: Color,
    val debt: Color,
    val workout: Color,
    val weight: Color,
    val cycle: Color,
    val breathe: Color,
    val charge: Color,
    val sleep: Color,
    val food: Color,
    val foodOver: Color,
    val rhythm: Color,
    /** The three stress steps on a tile: low, medium, high. */
    val stressSteps: List<Color>,
    // Stress steps on cards.
    val stressLow: Color,
    val stressMedium: Color,
    val stressHigh: Color,
    // Ink beyond the theme's three text tones.
    /** The set's quiet grey for labels and axis words. */
    val faint: Color,
    /** A chevron that sits back from the text. */
    val chevronDim: Color,
    /** A softer ink for a one-line card. */
    val inkSoft: Color,
    /** Running copy under a title. */
    val copy: Color,
    /** A muted grey for a reading that is not live. */
    val muted: Color,
    /** The lighter night tone, for a moon over the sleep band. */
    val nightLight: Color,
    /** Active energy's part of the day. */
    val activeEnergy: Color,
    /** The heart card's live dot. */
    val red: Color,
    /** Hairlines, grid lines and empty tracks, drawn faint over a card. */
    val stroke: Color,
    // Heart-rate zones: below zone 1, then zones 1 to 5. By day the same hues, dark enough for a white card.
    val zones: List<Color>,
    // The day curve, top to bottom.
    val dayLine: List<Color>,
    val dayArea: Color,
    // The breathing orb.
    val orbBall: List<Color>,
    /** The ring around the orb. */
    val orbRim: Color,
    val orbDeep: Color,
    val orbLabel: Color,
) {
    companion object {
        val lumen = LumenTones(
            heart = Color(0xFFFF8A98), // theme-ok: the set's own drawing colour
            effort = Color(0xFFA8F0F2), // theme-ok: the set's own drawing colour
            steps = Color(0xFFD4F27A), // theme-ok: the set's own drawing colour
            calories = Color(0xFFFFB56E), // theme-ok: the set's own drawing colour
            stress = Color(0xFF7FE6D6), // theme-ok: the set's own drawing colour
            bedtime = Color(0xFFB7C0FF), // theme-ok: the set's own drawing colour
            debt = Color(0xFFD2B3FF), // theme-ok: the set's own drawing colour
            workout = Color(0xFF8FE39B), // theme-ok: the set's own drawing colour
            weight = Color(0xFF8FDCEB), // theme-ok: the set's own drawing colour
            cycle = Color(0xFFFFA3CC), // theme-ok: the set's own drawing colour
            breathe = Color(0xFF9BE7FF), // theme-ok: the set's own drawing colour
            charge = Color(0xFFA6F0B8), // theme-ok: the set's own drawing colour
            sleep = Color(0xFFA9C8F5), // theme-ok: the set's own drawing colour
            food = Color(0xFF9FF0C4), // theme-ok: the set's own drawing colour
            foodOver = Color(0xFFFFD08A), // theme-ok: the set's own drawing colour
            rhythm = Color(0xFFFFC9A8), // theme-ok: the set's own drawing colour
            stressSteps = listOf(Color(0xFF8FC2FF), Color(0xFF8FE8B8), Color(0xFFFFC48A)), // theme-ok: the set's own drawing colour
            stressLow = Color(0xFF5B9BE0), // theme-ok: the set's own drawing colour
            stressMedium = Color(0xFF5FCF9A), // theme-ok: the set's own drawing colour
            stressHigh = Color(0xFFF2A65C), // theme-ok: the set's own drawing colour
            faint = Color(0xFF7F8A85), // theme-ok: the set's own drawing colour
            chevronDim = Color(0xFF57605C), // theme-ok: the set's own drawing colour
            inkSoft = Color(0xFFC6CEC9), // theme-ok: the set's own drawing colour
            copy = Color(0xFFABB3AE), // theme-ok: the set's own drawing colour
            muted = Color(0xFF6C7570), // theme-ok: the set's own drawing colour
            nightLight = Color(0xFF9AA7E0), // theme-ok: the set's own drawing colour
            activeEnergy = Color(0xFF9FE2FB), // theme-ok: the set's own drawing colour
            red = Color(0xFFF0605D), // theme-ok: the set's own drawing colour
            stroke = Color(0xFFFFFFFF), // theme-ok: the set's own drawing colour
            zones = listOf(Color(0xFF7C8C96), Color(0xFF4FB8E8), Color(0xFF6FCFB4), Color(0xFFD2F04A), Color(0xFFF2B45C), Color(0xFFEF7A5A)), // theme-ok: the set's own drawing colour
            dayLine = listOf(Color(0xFFF29A5C), Color(0xFFC8B27A), Color(0xFF6FCFB4), Color(0xFF5FB8A8)), // theme-ok: the set's own drawing colour
            dayArea = Color(0xFF6FCFB4), // theme-ok: the set's own drawing colour
            orbBall = listOf(Color(0xFF9FE2FB), Color(0xFF2FB2F0), Color(0xFF0A5F92)), // theme-ok: the set's own drawing colour
            orbRim = Color(0xFF9FE2FB), // theme-ok: the set's own drawing colour
            orbDeep = Color(0xFF042A42), // theme-ok: the set's own drawing colour
            orbLabel = Color(0xFFF6FDFF)) // theme-ok: the set's own drawing colour

        val forgeLight = LumenTones(
            heart = Color(0xFFC8382A), // theme-ok: the set's own drawing colour
            effort = Color(0xFFF04800), // theme-ok: the set's own drawing colour
            steps = Color(0xFF9A6400), // theme-ok: the set's own drawing colour
            calories = Color(0xFFC2520A), // theme-ok: the set's own drawing colour
            stress = Color(0xFF85592F), // theme-ok: the set's own drawing colour
            bedtime = Color(0xFF56657A), // theme-ok: the set's own drawing colour
            debt = Color(0xFF646E8A), // theme-ok: the set's own drawing colour
            workout = Color(0xFFC43B00), // theme-ok: the set's own drawing colour
            weight = Color(0xFF7A6350), // theme-ok: the set's own drawing colour
            cycle = Color(0xFFB03A4E), // theme-ok: the set's own drawing colour
            breathe = Color(0xFF4E6E82), // theme-ok: the set's own drawing colour
            charge = Color(0xFF9A6400), // theme-ok: the set's own drawing colour
            sleep = Color(0xFF4F6480), // theme-ok: the set's own drawing colour
            food = Color(0xFF806300), // theme-ok: the set's own drawing colour
            foodOver = Color(0xFFC2410C), // theme-ok: the set's own drawing colour
            rhythm = Color(0xFFA8561A), // theme-ok: the set's own drawing colour
            stressSteps = listOf(Color(0xFF55708A), Color(0xFF9A6400), Color(0xFFD24000)), // theme-ok: the set's own drawing colour
            stressLow = Color(0xFF5D7890), // theme-ok: the set's own drawing colour
            stressMedium = Color(0xFFB27300), // theme-ok: the set's own drawing colour
            stressHigh = Color(0xFFE04400), // theme-ok: the set's own drawing colour
            faint = Color(0xFF75675B), // theme-ok: the set's own drawing colour
            chevronDim = Color(0xFFB8A99B), // theme-ok: the set's own drawing colour
            inkSoft = Color(0xFF4A3F37), // theme-ok: the set's own drawing colour
            copy = Color(0xFF5E5248), // theme-ok: the set's own drawing colour
            muted = Color(0xFF857769), // theme-ok: the set's own drawing colour
            nightLight = Color(0xFF6C7F99), // theme-ok: the set's own drawing colour
            activeEnergy = Color(0xFFE0661A), // theme-ok: the set's own drawing colour
            red = Color(0xFFD2331F), // theme-ok: the set's own drawing colour
            stroke = Color(0xFF3A2415), // theme-ok: the set's own drawing colour
            zones = listOf(Color(0xFF6B7A84), Color(0xFF1F86B8), Color(0xFF2A8F72), Color(0xFF7C8F00), Color(0xFFB87400), Color(0xFFC94A28)), // theme-ok: the set's own drawing colour
            dayLine = listOf(Color(0xFFFF4D00), Color(0xFFD9660F), Color(0xFFB8791A), Color(0xFF8A7A6C)), // theme-ok: the set's own drawing colour
            dayArea = Color(0xFFFF4D00), // theme-ok: the set's own drawing colour
            orbBall = listOf(Color(0xFFFFC9A0), Color(0xFFF04800), Color(0xFF8A2400)), // theme-ok: the set's own drawing colour
            orbRim = Color(0xFFFF4D00), // theme-ok: the set's own drawing colour
            orbDeep = Color(0xFF4A1503), // theme-ok: the set's own drawing colour
            orbLabel = Color(0xFF1C0A00)) // theme-ok: the set's own drawing colour

        val forgeDark = LumenTones(
            heart = Color(0xFFFF8268), // theme-ok: the set's own drawing colour
            effort = Color(0xFFFF5A14), // theme-ok: the set's own drawing colour
            steps = Color(0xFFFFC56B), // theme-ok: the set's own drawing colour
            calories = Color(0xFFFF9A4D), // theme-ok: the set's own drawing colour
            stress = Color(0xFFE8BC92), // theme-ok: the set's own drawing colour
            bedtime = Color(0xFFB4C2D6), // theme-ok: the set's own drawing colour
            debt = Color(0xFFA9B4CC), // theme-ok: the set's own drawing colour
            workout = Color(0xFFFF7A40), // theme-ok: the set's own drawing colour
            weight = Color(0xFFD9C7B2), // theme-ok: the set's own drawing colour
            cycle = Color(0xFFFF9BB3), // theme-ok: the set's own drawing colour
            breathe = Color(0xFFA9CBDD), // theme-ok: the set's own drawing colour
            charge = Color(0xFFFFD08A), // theme-ok: the set's own drawing colour
            sleep = Color(0xFFAFC1DA), // theme-ok: the set's own drawing colour
            food = Color(0xFFF0CF7A), // theme-ok: the set's own drawing colour
            foodOver = Color(0xFFFF8A5C), // theme-ok: the set's own drawing colour
            rhythm = Color(0xFFFFB98A), // theme-ok: the set's own drawing colour
            stressSteps = listOf(Color(0xFF9FBAD2), Color(0xFFFFC56B), Color(0xFFFF6A2E)), // theme-ok: the set's own drawing colour
            stressLow = Color(0xFF7FA3C4), // theme-ok: the set's own drawing colour
            stressMedium = Color(0xFFF2B04A), // theme-ok: the set's own drawing colour
            stressHigh = Color(0xFFFF5A14), // theme-ok: the set's own drawing colour
            faint = Color(0xFF94887E), // theme-ok: the set's own drawing colour
            chevronDim = Color(0xFF62564D), // theme-ok: the set's own drawing colour
            inkSoft = Color(0xFFD3C9C1), // theme-ok: the set's own drawing colour
            copy = Color(0xFFB8ADA4), // theme-ok: the set's own drawing colour
            muted = Color(0xFF7D7268), // theme-ok: the set's own drawing colour
            nightLight = Color(0xFF9FB0C8), // theme-ok: the set's own drawing colour
            activeEnergy = Color(0xFFFFB070), // theme-ok: the set's own drawing colour
            red = Color(0xFFFF5A45), // theme-ok: the set's own drawing colour
            stroke = Color(0xFFFFE4D0), // theme-ok: the set's own drawing colour
            zones = listOf(Color(0xFF7C8C96), Color(0xFF4FB8E8), Color(0xFF6FCFB4), Color(0xFFD2F04A), Color(0xFFF2B45C), Color(0xFFEF7A5A)), // theme-ok: the set's own drawing colour
            dayLine = listOf(Color(0xFFFF4D00), Color(0xFFFF9A3D), Color(0xFFFFC870), Color(0xFFD9CFC6)), // theme-ok: the set's own drawing colour
            dayArea = Color(0xFFFF6A2E), // theme-ok: the set's own drawing colour
            orbBall = listOf(Color(0xFFFFC9A0), Color(0xFFF04800), Color(0xFF6E1C00)), // theme-ok: the set's own drawing colour
            orbRim = Color(0xFFFF8A54), // theme-ok: the set's own drawing colour
            orbDeep = Color(0xFF3A0F02), // theme-ok: the set's own drawing colour
            orbLabel = Color(0xFF1C0A00)) // theme-ok: the set's own drawing colour
    }
}
