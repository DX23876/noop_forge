package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.StrokeCap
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
 * week as a calendar, each day with a strength and a cardio band over the zone of the wearer's usual day, the planned
 * session's mark ahead, and the "enough?" ring. The week is the core's (`training.week`), the words too.
 */
@Composable
internal fun ForgeLoadCalendar(revision: Int) {
    val context = LocalContext.current
    var offset by remember { mutableIntStateOf(0) }
    val week by produceState<CoreTrainingWeekReader.Week?>(null, offset, revision) {
        value = withContext(Dispatchers.IO) { CoreTrainingWeekReader.read(context, offset) }
    }
    val colors = Forge.colors
    val strength = LaneColors.strength.resolve()
    val cardio = LaneColors.cardio.resolve()
    ForgeCard(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            val w = week
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(w?.texts?.title ?: "", style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.text, modifier = Modifier.weight(1f))
                IconButton(onClick = { offset-- }) {
                    Icon(Icons.Rounded.ChevronLeft, contentDescription = w?.texts?.previous, tint = colors.textSecondary)
                }
                IconButton(enabled = offset < 1, onClick = { offset++ }) {
                    Icon(Icons.Rounded.ChevronRight, contentDescription = w?.texts?.next, tint = colors.textSecondary)
                }
            }
            if (w == null) return@Column
            Row(Modifier.fillMaxWidth().height(110.dp), horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.Bottom) {
                val sMax = maxOf(1.0, (w.days.mapNotNull { it.strength } + listOfNotNull(w.strengthHigh?.times(1.4))).maxOrNull() ?: 1.0)
                val cMax = maxOf(1.0, (w.days.mapNotNull { it.cardio } + listOfNotNull(w.cardioHigh?.times(1.4))).maxOrNull() ?: 1.0)
                w.days.forEach { d ->
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Row(Modifier.height(84.dp), verticalAlignment = Alignment.Bottom,
                            horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            Bar(d.strength, sMax, w.strengthLow, w.strengthHigh, strength, colors.inset)
                            Bar(d.cardio, cMax, w.cardioLow, w.cardioHigh, cardio, colors.inset)
                        }
                        Spacer(Modifier.height(6.dp))
                        Text(LocalDate.parse(d.day).dayOfWeek.getDisplayName(TextStyle.SHORT, java.util.Locale.getDefault()),
                             style = Forge.type.footnote.copy(fontWeight = if (d.isToday) FontWeight.Bold else FontWeight.Normal),
                             color = if (d.isToday) colors.text else colors.textSecondary)
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Legend(strength, w.texts.strength); Legend(cardio, w.texts.cardio); Legend(colors.inset, w.texts.usual)
            }
            w.enough?.let { e ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val charge = colors.charge
                    val track = colors.inset
                    Canvas(Modifier.size(34.dp)) {
                        val stroke = Stroke(width = 5.dp.toPx(), cap = StrokeCap.Round)
                        drawArc(track, 0f, 360f, false, style = stroke)
                        drawArc(charge, -90f, (360f * e.fraction).toFloat(), false, style = stroke)
                    }
                    Spacer(Modifier.width(ForgeMetrics.space3))
                    Column {
                        Text(e.line, style = Forge.type.body, color = colors.text)
                        Text(e.source, style = Forge.type.footnote, color = colors.textSecondary)
                    }
                }
            }
            w.learning.forEach { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
        }
    }
}

@Composable
private fun Bar(load: Double?, max: Double, low: Double?, high: Double?, tint: Color, empty: Color) {
    Canvas(Modifier.width(8.dp).height(84.dp)) {
        val h = size.height
        if (low != null && high != null) {
            val top = h - (high / max * h).toFloat()
            val zone = ((high - low) / max * h).toFloat()
            drawRoundRect(tint.copy(alpha = 0.16f), topLeft = Offset(0f, top), size = Size(size.width, zone),
                          cornerRadius = CornerRadius(3.dp.toPx()))
        }
        val bar = if (load == null) 2.dp.toPx() else maxOf(2.dp.toPx(), (minOf(load / max, 1.0) * h).toFloat())
        drawRoundRect(if (load == null) empty else tint, topLeft = Offset(0f, h - bar), size = Size(size.width, bar),
                      cornerRadius = CornerRadius(3.dp.toPx()))
    }
}

@Composable
private fun Legend(tint: Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp)) { Canvas(Modifier.size(8.dp)) { drawCircle(tint) } }
        Spacer(Modifier.width(4.dp))
        Text(label, style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}
