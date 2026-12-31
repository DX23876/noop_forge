package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import com.noop.ui.Palette
import com.noop.ui.ProfileStore
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import kotlinx.coroutines.delay

/** How often the Effort so far is read again, about as often as the strap hands its samples over. */
private const val EFFORT_EVERY_MS = 30_000L
/** Longer than this between two stored samples is a gap in the line, not a connection. */
private const val TRACE_GAP_S = 120L

/**
 * The heart rate of a running strength session (iOS `ForgeLoggerHeartCard`): the live figure in its zone's colour, the
 * Effort so far and the session's line. Nothing at all while no strap has given a reading. It reads the live figure
 * itself, so a new beat redraws this part and never the sets.
 */
@Composable
internal fun LoggerHeart(heartRate: () -> Int?) {
    val context = LocalContext.current
    var bpm by remember { mutableStateOf<Int?>(null) }
    var stored by remember { mutableStateOf<CoreTraining.DraftHeart?>(null) }
    var opened by remember { mutableStateOf(false) }
    val zones = remember { ProfileStore.from(context).hrZoneSet }
    LaunchedEffect(Unit) { while (true) { bpm = heartRate()?.takeIf { it > 0 }; delay(1_000) } }
    LaunchedEffect(Unit) {
        val maxHR = ProfileStore.from(context).hrMax.toDouble()
        while (true) { stored = core(context) { CoreTraining.draftHeart(maxHR) }; delay(EFFORT_EVERY_MS) }
    }
    val trace = stored?.trace.orEmpty()
    if (bpm == null && trace.isEmpty()) return
    val zone = bpm?.let { zones.zoneNumber(it.toDouble()) } ?: 0
    val tint = if (zone >= 1) Palette.hrZoneColor(zone) else Palette.effortColor
    val source = StudioText.t("Forge band")
    Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = StudioText.t("Shows heart rate full screen")) { opened = true }
               .semantics(mergeDescendants = true) {}.padding(bottom = ForgeMetrics.space3),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                // "Live" only with a reading to show for it.
                Text(if (bpm == null) source else StudioText.t("%@ · live", source), style = Forge.type.caption,
                     color = Forge.colors.textSecondary, maxLines = 1)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(bpm?.toString() ?: "—", modifier = Modifier.alignByBaseline(), color = tint,
                         style = Forge.type.title1.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"))
                    Text("bpm", modifier = Modifier.alignByBaseline(), style = Forge.type.footnote, color = tint)
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(StudioText.t("Effort so far"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                Text(stored?.strain?.let { UnitFormatter.effortDisplay(it, UnitPrefs.effortScale(context)) } ?: "—",
                     style = Forge.type.title2.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"),
                     color = Palette.effortColor)
            }
        }
        if (trace.size > 1) HeartLine(trace, Palette.effortColor)
    }
    if (opened) HeartSheet(bpm, zone, tint, stored?.strain, source) { opened = false }
}

/** The session's heart rate as one thin line; a gap in the stored samples stays a gap. */
@Composable
private fun HeartLine(trace: List<Pair<Long, Int>>, color: Color) {
    val low = trace.minOf { it.second } - 4f
    val high = trace.maxOf { it.second } + 4f
    val start = trace.first().first
    val span = (trace.last().first - start).coerceAtLeast(1)
    Canvas(Modifier.fillMaxWidth().height(44.dp).clearAndSetSemantics {}) {
        val path = Path()
        var before: Long? = null
        trace.forEach { (ts, beats) ->
            val x = size.width * (ts - start) / span
            val y = size.height * (1f - (beats - low) / (high - low))
            if (before?.let { ts - it <= TRACE_GAP_S } == true) path.lineTo(x, y) else path.moveTo(x, y)
            before = ts
        }
        drawPath(path, color, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** The same figures large, with the zone in words and on the five-zone rail (iOS `StrengthLiveHeartRateDetail`). */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun HeartSheet(bpm: Int?, zone: Int, tint: Color, strain: Double?, source: String, onDismiss: () -> Unit) {
    val context = LocalContext.current
    ForgeBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space5),
               horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(StudioText.t("Heart rate"), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                Text(bpm?.toString() ?: "—", color = tint,
                     style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.hero, fontFeatureSettings = "tnum"))
                Text(zoneTitle(zone), style = Forge.type.subhead, color = tint)
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(StudioText.t("Effort so far"), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                Text(strain?.let { UnitFormatter.effortDisplay(it, UnitPrefs.effortScale(context)) } ?: "—",
                     style = Forge.type.title1.copy(fontFeatureSettings = "tnum"), color = Forge.colors.text)
            }
            Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                (1..5).forEach { z ->
                    val on = z == zone
                    val color = Palette.hrZoneColor(z)
                    Box(Modifier.weight(1f).height(34.dp).background(if (on) color else color.copy(alpha = 0.18f), RoundedCornerShape(ForgeMetrics.innerRadius)),
                        contentAlignment = Alignment.Center) {
                        Text(StudioText.t("Z%lld", z), style = Forge.type.caption, color = if (on) Forge.colors.canvas else Forge.colors.textTertiary)
                    }
                }
            }
            Text(source, style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
    }
}

private fun zoneTitle(zone: Int): String {
    val name = when (zone) {
        1 -> "Recovery"
        2 -> "Fat burn"
        3 -> "Aerobic"
        4 -> "Threshold"
        5 -> "Maximum"
        else -> return StudioText.t("Below Zone 1")
    }
    return StudioText.t("Zone %lld · %@", zone, StudioText.t(name))
}
