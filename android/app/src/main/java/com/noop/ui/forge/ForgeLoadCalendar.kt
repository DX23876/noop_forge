package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTrainingWeekReader
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.TextStyle

/**
 * Fork (DX23876), Training Load plan §9.3 Paket 1: "Training load at a glance", as iOS's `ForgeLoadCalendar`: the
 * week as a calendar, each day with a strength and a cardio bar measured against that lane's own usual day, so one
 * dashed line marks "your usual day" for both; a week with nothing logged says so in a sentence instead of empty bars
 * (design critique 2026-11-30). "Enough?" is the card under this one. The drawing and the words are the core's
 * (`training.week`, `LoadCalendarLayout`).
 */
@Composable
internal fun ForgeLoadCalendar(revision: Int) {
    val context = LocalContext.current
    var offset by remember { mutableIntStateOf(0) }
    val week by produceState<CoreTrainingWeekReader.Week?>(null, offset, revision) {
        value = withContext(Dispatchers.IO) { CoreTrainingWeekReader.read(context, offset) }
    }
    val colors = Forge.colors
    val strength = TrainingLane.Strength.color
    val cardio = TrainingLane.Cardio.color
    val accent = ForgeTokens.StrandPalette.forgeTrainingAccent.resolve()
    ForgeCard(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            val w = week
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(w?.texts?.title ?: "", style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.text, modifier = Modifier.weight(1f))
                IconButton(onClick = { offset-- }) {
                    Icon(Icons.Rounded.ChevronLeft, contentDescription = w?.texts?.previous, tint = accent)
                }
                IconButton(enabled = offset < 1, onClick = { offset++ }) {
                    Icon(Icons.Rounded.ChevronRight, contentDescription = w?.texts?.next,
                         tint = if (offset < 1) accent else colors.textTertiary)
                }
            }
            if (w == null) return@Column
            val empty = w.empty
            if (empty != null) {
                Text(empty, style = Forge.type.body, color = colors.textSecondary)
            } else {
                Box(Modifier.fillMaxWidth()) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp),
                        verticalAlignment = Alignment.Bottom) {
                        w.days.zip(w.drawn).forEach { (d, drawn) ->
                            Column(Modifier.weight(1f).clearAndSetSemantics { contentDescription = drawn.spoken },
                                   horizontalAlignment = Alignment.CenterHorizontally) {
                                Row(Modifier.height(CHART), verticalAlignment = Alignment.Bottom,
                                    horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Bar(drawn.strength, strength, colors.inset)
                                    Bar(drawn.cardio, cardio, colors.inset)
                                }
                                Spacer(Modifier.height(6.dp))
                                Text(LocalDate.parse(d.day).dayOfWeek.getDisplayName(TextStyle.SHORT, java.util.Locale.getDefault()),
                                     style = Forge.type.footnote.copy(fontWeight = if (d.isToday) FontWeight.Bold else FontWeight.Normal),
                                     color = if (d.isToday) colors.text else colors.textSecondary)
                            }
                        }
                    }
                    w.usualLine?.let { line ->
                        val ink = colors.textSecondary
                        Canvas(Modifier.fillMaxWidth().height(CHART)) {
                            val y = size.height * (1f - line.toFloat())
                            drawLine(ink, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx(),
                                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
                    Legend(w.texts.strength) { drawRoundRect(strength, cornerRadius = CornerRadius(2.dp.toPx())) }
                    Legend(w.texts.cardio) { drawRoundRect(cardio, cornerRadius = CornerRadius(2.dp.toPx())) }
                    if (w.usualLine != null) {
                        val ink = colors.textSecondary
                        Legend(w.texts.usual, width = 14.dp) {
                            drawLine(ink, Offset(0f, size.height / 2), Offset(size.width, size.height / 2),
                                     strokeWidth = 1.dp.toPx(),
                                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                        }
                    }
                }
            }
            w.learning.forEach { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
        }
    }
}

/** The chart's height, as iOS's `chartHeight`. */
private val CHART = 104.dp

@Composable
private fun Bar(share: Double?, tint: Color, empty: Color) {
    Canvas(Modifier.width(12.dp).height(CHART)) {
        val h = size.height
        val bar = if (share == null) 3.dp.toPx() else maxOf(3.dp.toPx(), (minOf(share, 1.0) * h).toFloat())
        val r = 4.dp.toPx()
        val path = androidx.compose.ui.graphics.Path().apply {
            addRoundRect(androidx.compose.ui.geometry.RoundRect(0f, h - bar, size.width, h,
                topLeftCornerRadius = CornerRadius(r), topRightCornerRadius = CornerRadius(r)))
        }
        drawPath(path, if (share == null) empty else tint)
    }
}

@Composable
private fun Legend(label: String, width: androidx.compose.ui.unit.Dp = 10.dp,
                   mark: androidx.compose.ui.graphics.drawscope.DrawScope.() -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Canvas(Modifier.width(width).height(10.dp), onDraw = mark)
        Spacer(Modifier.width(6.dp))
        Text(label, style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}
