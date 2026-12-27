package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.CoreYear
import com.noop.ui.legibleText

/*
 * The drawings of the year in sport (iOS `YearSportDrawings`): a photo with room for words on its left, bars and a curve over the
 * months, the days as squares, a list. The shares come from the core; nothing is worked out here.
 * Analysis migration required: no. Presentation only.
 */

/** The colours a drawing takes: the theme's on a page, light ink on a picture that is always dark. */
internal class YearInk(val text: Color, val quiet: Color, val line: Color, val empty: Color, val strong: Color, val soft: Color, val word: Color)

@Composable
internal fun yearInk(): YearInk = Forge.colors.run {
    YearInk(text, textSecondary, divider, systemFill, trainingAccent, textTertiary.copy(alpha = 0.45f), trainingAccent.legibleText())
}

@Composable
internal fun yearPictureInk(): YearInk = Forge.colors.run {
    YearInk(onDark, onDarkSecondary, onDark.copy(alpha = 0.2f), onDark.copy(alpha = 0.16f), trainingAccent, onDark.copy(alpha = 0.35f), onDark)
}

/** A photo whose subject stands on the right, filling whatever room its words take; dark from the left, or [fromBelow] on a tall one. */
@Composable
internal fun YearPhoto(name: String, modifier: Modifier = Modifier, fromBelow: Boolean = false, content: @Composable BoxScope.() -> Unit = {}) {
    val picture = ForgeMessagePictures.remember(name)
    val stops = arrayOf(0f to Color.Black.copy(alpha = 0.82f), 0.45f to Color.Black.copy(alpha = 0.55f), 1f to Color.Black.copy(alpha = 0.08f)) // theme-ok: the shade under white words on a photo
    Box(modifier.clipToBounds().background(Color.Black)) { // theme-ok: the shade under white words on a photo
        picture?.let {
            Image(it, contentDescription = null, contentScale = ContentScale.Crop, alignment = Alignment.CenterEnd, modifier = Modifier.matchParentSize())
        }
        Box(Modifier.matchParentSize().background(
            if (fromBelow) Brush.verticalGradient(*stops.map { (1f - it.first) to it.second }.reversed().toTypedArray()) else Brush.horizontalGradient(*stops)))
        content()
    }
}

/** The drawing of one card; of a list the first [limit] rows. */
@Composable
internal fun YearDrawing(card: CoreYear.Card, ink: YearInk, limit: Int = 5, height: Dp = 140.dp) {
    card.chart?.let { YearChart(it, ink, height, card.spoken) }
    if (card.grid.isNotEmpty()) YearGrid(card.grid, ink, card.spoken ?: card.value.orEmpty())
    if (card.rows.isNotEmpty()) YearRows(card.rows.take(limit), ink)
}

@Composable
private fun YearChart(chart: CoreYear.Chart, ink: YearInk, height: Dp, spoken: String?) {
    Row(Modifier.fillMaxWidth().clearAndSetSemantics { spoken?.let { contentDescription = it } }, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Canvas(Modifier.fillMaxWidth().height(height)) {
                val marks = (chart.axis.size - 1).coerceAtLeast(1)
                for (i in chart.axis.indices) {
                    val y = size.height * i / marks
                    drawLine(ink.line, Offset(0f, y), Offset(size.width, y), 0.5.dp.toPx())
                }
                val step = size.width / chart.bars.size.coerceAtLeast(1)
                if (chart.kind == "curve") {
                    // Month after month where both are known; a month without data breaks the line instead of being guessed.
                    val points = chart.bars.mapIndexed { i, bar -> bar.share?.let { Offset(step * (i + 0.5f), size.height * (1 - it.toFloat())) } }
                    val line = Path()
                    points.forEachIndexed { i, p ->
                        if (p != null) if (i > 0 && points[i - 1] != null) line.lineTo(p.x, p.y) else line.moveTo(p.x, p.y)
                    }
                    drawPath(line, ink.strong, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                    points.filterNotNull().forEach { drawCircle(ink.strong, 3.5.dp.toPx(), it) }
                } else {
                    val wide = (step - (if (chart.bars.size > 12) 2.dp else 5.dp).toPx()).coerceAtMost(24.dp.toPx())
                    chart.bars.forEachIndexed { i, bar ->
                        val share = bar.share?.toFloat() ?: 0f
                        if (share <= 0f) return@forEachIndexed
                        val tall = maxOf(3.dp.toPx(), size.height * share)
                        drawRoundRect(if (bar.strong) ink.strong else ink.soft, Offset(step * (i + 0.5f) - wide / 2, size.height - tall),
                                      Size(wide, tall), CornerRadius(3.dp.toPx()))
                    }
                }
            }
            Row(Modifier.fillMaxWidth()) {
                chart.bars.forEach { bar ->
                    // An hour stands under every sixth bar only, so it may reach over its neighbours.
                    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                        Text(bar.label, style = Forge.type.caption, color = ink.quiet, maxLines = 1, softWrap = false,
                             overflow = androidx.compose.ui.text.style.TextOverflow.Visible)
                    }
                }
            }
        }
        Column(Modifier.height(height), verticalArrangement = Arrangement.SpaceBetween, horizontalAlignment = Alignment.End) {
            chart.axis.forEach { Text(it, style = Forge.type.captionNumber, color = ink.quiet, maxLines = 1) }
        }
    }
}

/** Every day, or every week, as a square: filled with training, faint without, only outlined where nothing is known. */
@Composable
private fun YearGrid(lines: List<CoreYear.Line>, ink: YearInk, spoken: String) {
    val columns = lines.maxOf { it.cells.length }.coerceAtLeast(1)
    val lead = if (lines.any { it.label.isNotEmpty() }) 2 else 0
    val measurer = rememberTextMeasurer()
    Canvas(Modifier.fillMaxWidth().aspectRatio((columns + lead).toFloat() / lines.size).semantics { contentDescription = spoken }) {
        val step = size.width / (columns + lead)
        val side = step * 0.8f
        lines.forEachIndexed { row, line ->
            val y = row * step
            if (lead > 0) {
                val label = measurer.measure(line.label, TextStyle(color = ink.quiet, fontSize = (step * 0.95f).toSp(), fontWeight = FontWeight.Medium)) // theme-ok: sized by the drawn squares
                drawText(label, topLeft = Offset(0f, y + side / 2 - label.size.height / 2f))
            }
            line.cells.forEachIndexed { column, cell ->
                val at = Offset((column + lead) * step, y)
                val round = CornerRadius(side * 0.25f)
                when (cell) {
                    '1' -> drawRoundRect(ink.strong, at, Size(side, side), round)
                    '0' -> drawRoundRect(ink.empty, at, Size(side, side), round)
                    else -> drawRoundRect(ink.line, at, Size(side, side), round, style = Stroke(0.5.dp.toPx()))
                }
            }
        }
    }
}

@Composable
private fun YearRows(rows: List<CoreYear.Row>, ink: YearInk) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        rows.forEach { row ->
            Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(row.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = ink.text)
                        row.detail?.let { Text(it, style = Forge.type.footnote, color = ink.quiet) }
                        row.mark?.let { Text(it, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = ink.word) }
                    }
                    row.value?.let { Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = ink.text) }
                }
                row.share?.let { ForgeShareBar(it, ink.strong, 4.dp) }
            }
        }
    }
}
