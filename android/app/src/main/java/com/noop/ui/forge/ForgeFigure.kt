package com.noop.ui.forge

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import com.noop.core.StudioText
import kotlin.math.max
import kotlin.math.roundToInt

// Analysis migration required: no. How a figure and a length of time are written.

/**
 * A length of time in words, the same on every page: "45 min", "7 h", "7 h 21 min" (iOS `DurationText.words`, the same
 * catalogue texts). "7:21" ([TodayTimeline.hoursMinutes]) is only for the inside of a chart.
 */
internal fun durationWords(minutes: Int): String {
    val m = max(0, minutes)
    return when {
        m < 60 -> StudioText.t("%lld min", m)
        m % 60 == 0 -> StudioText.t("%lld h", m / 60)
        else -> StudioText.t("%lld h %lld min", m / 60, m % 60)
    }
}

internal fun durationWords(minutes: Double): String = if (minutes.isFinite()) durationWords(minutes.roundToInt()) else "–"

/** One part of a figure: its digits, or the unit behind them. */
internal data class FigureRun(val text: String, val isUnit: Boolean)

/** The twin of iOS `FigureRuns.split`: only a text that begins with a figure is split, a name stays one run. */
internal fun figureRuns(value: String): List<FigureRun> {
    val first = value.firstOrNull { !it.isWhitespace() }
    if (first == null || !(first.isDigit() || first in "+-−±<~≈") || value.none { it.isDigit() })
        return if (value.isEmpty()) emptyList() else listOf(FigureRun(value, false))
    val runs = mutableListOf<FigureRun>()
    val text = StringBuilder()
    val spaces = StringBuilder()
    var unit = false
    fun close() {
        if (text.isNotEmpty()) runs += FigureRun(text.toString(), unit)
        text.clear()
    }
    for (c in value) {
        if (c.isWhitespace()) { spaces.append(c); continue }
        if ((c.isLetter() || c == '%' || c == '°') && !unit) { close(); unit = true } else if (c.isDigit() && unit) { close(); unit = false }
        text.append(spaces).append(c)
        spaces.clear()
    }
    close()
    return runs
}

/** [value] with its units at the unit's size: half the figure, in [unitColor] (iOS `Text.figure`). */
internal fun figureText(value: String, style: TextStyle, unitColor: Color, scale: Float = 1f): AnnotatedString {
    val unit = forgeUnitStyle(style.fontSize * scale)
    return buildAnnotatedString {
        figureRuns(value).forEach { run ->
            if (run.isUnit) withStyle(unit.toSpanStyle().copy(color = unitColor)) { append(run.text) } else append(run.text)
        }
    }
}

/**
 * A figure with small units on one line, shrinking down to [minScale] before it is cut (iOS `Text.forgeFigure`).
 * [style] carries the figure's size; [unit] is written behind a value that does not bring its own.
 */
@Composable
internal fun ForgeFigureText(value: String, style: TextStyle, color: Color, modifier: Modifier = Modifier,
                             unit: String = "", minScale: Float = 0.7f, unitColor: Color = forgeUnitColor(Forge.colors.textSecondary)) {
    val text = if (unit.isEmpty()) value else "$value $unit"
    var scale by remember(text, style) { mutableFloatStateOf(1f) }
    Text(figureText(text, style, unitColor, scale),
         style = style.copy(fontSize = style.fontSize * scale), color = color, maxLines = 1, softWrap = false,
         modifier = modifier, onTextLayout = { if (it.hasVisualOverflow && scale > minScale) scale = maxOf(minScale, scale * 0.92f) })
}
