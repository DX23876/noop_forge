package com.noop.ui.forge

import androidx.compose.ui.graphics.Color
import com.noop.ui.ChartStyleRamp
import kotlin.math.roundToInt

/**
 * The chart style's data colours with the ones a theme brings laid over them, key by key, as iOS's `StrandPalette`
 * asks `ThemePalette.active` first and the chart style second. The older pages read these through `Palette`; without
 * this they kept green, purple and blue under every theme.
 */
internal fun ChartStyleRamp.wearing(theme: Theme, dark: Boolean): ChartStyleRamp {
    val p = theme.palette
    val stages = theme.sleepStages?.colors
    if (p == null && stages == null) return this
    fun argb(c: ForgeColor): Long = if (dark) c.dark else c.light
    fun own(c: ForgeColor?, or: Color): Color = c?.let { Color(argb(it)) } ?: or
    // iOS `ThemePalette.activeTone`: a deeper and a brighter tone of the line, for the two-stop gradients.
    fun deeper(c: ForgeColor?, or: Color): Color = c?.let { Color(mixed(argb(it), 0x00, 0.22)) } ?: or
    fun brighter(c: ForgeColor?, or: Color): Color = c?.let { Color(mixed(argb(it), 0xFF, 0.28)) } ?: or
    return copy(
        chargeBands = listOf(p?.chargeDepleted, p?.chargeLow, p?.chargeModerate, p?.chargePrimed, p?.chargePeak)
            .mapIndexed { i, band -> own(band, chargeBands[i]) },
        sleepAwake = own(stages?.awake, sleepAwake), sleepLight = own(stages?.light, sleepLight),
        sleepDeep = own(stages?.deep, sleepDeep), sleepREM = own(stages?.rem, sleepREM),
        metricCyan = own(p?.metricCyan, metricCyan), metricPurple = own(p?.metricPurple, metricPurple),
        metricAmber = own(p?.metricAmber, metricAmber), metricRose = own(p?.metricRose, metricRose),
        chargeColor = own(p?.chargeLine, chargeColor), chargeDeep = deeper(p?.chargeLine, chargeDeep),
        chargeBright = brighter(p?.chargeLine, chargeBright),
        effortColor = own(p?.effortLine, effortColor), effortDeep = deeper(p?.effortLine, effortDeep),
        effortBright = brighter(p?.effortLine, effortBright),
        restColor = own(p?.restLine, restColor), restDeep = deeper(p?.restLine, restDeep),
        restBright = brighter(p?.restLine, restBright), restGlow = own(p?.restLine, restGlow),
        statusPositive = own(p?.status?.good, statusPositive),
    )
}

/** [argb] moved by [amount] towards the grey level [toward], channel by channel; its alpha stays. */
private fun mixed(argb: Long, toward: Int, amount: Double): Long {
    fun channel(shift: Int): Long {
        val from = ((argb shr shift) and 0xFF).toInt()
        return (from + (toward - from) * amount).roundToInt().toLong() shl shift
    }
    return (argb and 0xFF000000L) or channel(16) or channel(8) or channel(0)
}

/** The last ramp made, since every colour read asks for it: a new one only for another style, theme or appearance. */
internal object ThemedRamp {
    @Volatile private var last: Triple<ChartStyleRamp, Theme, ChartStyleRamp>? = null

    /** A good verdict's colour outside a composable (iOS `ThemePalette.good(or:)`): the theme's, else [or]. */
    fun good(dark: Boolean, or: Color): Color =
        ForgeColorProfile.current.theme.palette?.status?.good?.takeIf { ForgeDesign.preview }
            ?.let { Color(if (dark) it.dark else it.light) } ?: or

    /** Training's colour outside a composable: the theme's, else the design's orange. */
    fun training(dark: Boolean): Color = (ForgeColorProfile.current.theme.palette?.areas?.training?.accent
        ?: ForgeTokens.StrandPalette.forgeTrainingAccent).let { Color(if (dark) it.dark else it.light) }

    fun of(base: ChartStyleRamp, dark: Boolean): ChartStyleRamp {
        if (!ForgeDesign.preview) return base
        val theme = ForgeColorProfile.current.theme
        // The base differs per style and appearance, so its identity names both.
        last?.let { (from, worn, made) -> if (from === base && worn === theme) return made }
        return base.wearing(theme, dark).also { last = Triple(base, theme, it) }
    }
}
