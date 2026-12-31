package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import com.noop.ui.forge.studio.smoothArea
import com.noop.ui.forge.studio.smoothLine
import org.json.JSONObject
import kotlin.math.abs

/*
 * How a way goes: its heights, and every section with its pace. The iPhone's `WayPaceCard`, `WaySectionsPage` and `WayProfileView`.
 * The core works it all out (`wayplan.look`); here it is only drawn.
 * Analysis migration required: no.
 */

/** The core's `RoutePacing` with its words. */
internal class WayPacing(json: JSONObject, val meters: Double) {
    class Point(val x: Float, val y: Float, val level: Int)
    class Section(val kind: String, val startM: Double, val endM: Double, val changeM: Double, val slope: String?, val walk: String?,
                  val secondsPerKm: Double?, val metersPerSecond: Double?, val endS: Double?)

    val seconds = json.dbl("seconds")
    val reliefM = json.dbl("reliefM")
    val points = json.optJSONArray("points").objects().map { Point(it.optDouble("x", 0.0).toFloat(), it.optDouble("y", 0.0).toFloat(), it.optInt("level")) }
    val sections = json.optJSONArray("sections").objects().mapNotNull { s ->
        val own = s.optJSONObject("section") ?: return@mapNotNull null
        Section(s.optString("kindText"), own.optDouble("startM", 0.0), own.optDouble("endM", 0.0), own.optDouble("changeM", 0.0), s.str("slopeText"), s.str("walkText"),
                s.dbl("secondsPerKm"), s.dbl("metersPerSecond"), own.dbl("endS"))
    }
    val title: String = json.optString("titleText")
    val all: String = json.optString("allText")
    val steepness: String = json.optString("steepnessText")
    val note: String = json.optString("noteText")
    private val climbs = json.str("climbsText")

    fun summary(units: UnitSystem): String = listOfNotNull(climbs,
        reliefM?.let { StudioText.t("The highest place lies %@ above the lowest.", UnitFormatter.elevationFromMeters(it, units)) }).joinToString(" ")
}

@Composable
internal fun WayPaceCard(pacing: WayPacing, family: String?, title: String) {
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    if (pacing.reliefM == null) { ForgeQuietText(pacing.note); return }
    var opens by rememberSaveable { mutableStateOf(false) }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(pacing.title, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            WayProfile(pacing, pacing.summary(units), units)
            Text(pacing.summary(units), style = Forge.type.body, color = Forge.colors.text)
            Text(pacing.steepness, style = Forge.type.caption, color = Forge.colors.textSecondary)
            if (pacing.sections.size > 1) Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { opens = true }, verticalAlignment = Alignment.CenterVertically) {
                Text(pacing.all, Modifier.weight(1f), style = Forge.type.headline, color = Forge.colors.text)
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textSecondary)
            }
        }
    }
    if (opens) ForgeOverlayPage({ opens = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) { WaySectionsPage(pacing, family, title, units) { opens = false } }
    }
}

/** Every section of a way in order: what it is, how long and how steep, the pace for it and when it ends. */
@Composable
private fun WaySectionsPage(pacing: WayPacing, family: String?, title: String, units: UnitSystem, onBack: () -> Unit) = ForgePlainPage(pacing.all, onBack) {
    ForgeQuietText(pacing.note)
    WayProfile(pacing, StudioText.t("Height profile of %@", title), units)
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        pacing.sections.forEachIndexed { i, s ->
            if (i > 0) HubDivider(ForgeMetrics.space4)
            SectionRow(s, family, units)
        }
    }
}

/** Two columns; at large type the second goes under the first. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SectionRow(s: WayPacing.Section, family: String?, units: UnitSystem) {
    val quiet = Forge.colors.textSecondary
    FlowRow(Modifier.fillMaxWidth().heightIn(min = 56.dp).semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
            horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Column {
            Text(s.kind, style = Forge.type.headline, color = Forge.colors.text)
            Text(StudioText.t("%@ to %@", UnitFormatter.distanceFromMeters(s.startM, units), UnitFormatter.distanceFromMeters(s.endM, units)), style = Forge.type.subhead, color = quiet)
            s.slope?.let { Text(listOf(UnitFormatter.elevationFromMeters(abs(s.changeM), units), it).joinToString(", "), style = Forge.type.subhead, color = quiet) }
            s.walk?.let { Text(it, style = Forge.type.subhead, color = quiet) }
        }
        Column(horizontalAlignment = Alignment.End) {
            val pace = if (family == "cycling") UnitFormatter.speedFromKilometersPerHour(s.metersPerSecond?.times(3.6), units) else s.secondsPerKm?.let { UnitFormatter.paceFromSecPerKm(it, units) }
            pace?.let { Text(it, style = Forge.type.headline, color = Forge.colors.text) }
            s.endS?.let { Text(StudioText.t("After %@", durationWords(it / 60)), style = Forge.type.subhead, color = quiet) }
        }
    }
}

/** The core's `WayAfter` with its words: a workout's way against even effort. */
internal class WayReview(json: JSONObject) {
    class Section(val kind: String, val startM: Double, val endM: Double, val changeM: Double, val slope: String?, val time: String, val difference: String?)

    val follow: String = json.optString("follow")
    val title: String = json.optString("title")
    val family: String = json.optString("family")
    val again: String = json.optString("againText")
    val head: String = json.optString("titleText")
    val all: String = json.optString("allText")
    val method: String = json.optString("methodText")
    val sum = json.str("sumText")
    val findings: List<String> = json.optJSONArray("findingTexts").strings()
    val sections = json.optJSONArray("sections").objects().map {
        Section(it.optString("kindText"), it.optDouble("startM", 0.0), it.optDouble("endM", 0.0), it.optDouble("changeM", 0.0), it.str("slopeText"), it.optString("timeText"), it.str("differenceText"))
    }
}

/** How a workout's way went: the whole against even effort, what stands out, and behind one tap every section. Nothing on a way without hills. */
@Composable
internal fun WayAfterCard(review: WayReview) {
    if (review.sections.size < 2) return
    var opens by rememberSaveable { mutableStateOf(false) }
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(review.head, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            review.findings.forEach { Text(it, style = Forge.type.body, color = Forge.colors.text) }
            review.sum?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { opens = true }, verticalAlignment = Alignment.CenterVertically) {
                Text(review.all, Modifier.weight(1f), style = Forge.type.headline, color = Forge.colors.text)
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textSecondary)
            }
        }
    }
    if (opens) ForgeOverlayPage({ opens = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            ForgePlainPage(review.head, { opens = false }) {
                if (review.sum != null) ForgeQuietText(review.method)
                ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                    review.sections.forEachIndexed { i, s ->
                        if (i > 0) HubDivider(ForgeMetrics.space4)
                        ReviewRow(s, units)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ReviewRow(s: WayReview.Section, units: UnitSystem) {
    val quiet = Forge.colors.textSecondary
    FlowRow(Modifier.fillMaxWidth().heightIn(min = 56.dp).semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
            horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Column {
            Text(s.kind, style = Forge.type.headline, color = Forge.colors.text)
            Text(StudioText.t("%@ to %@", UnitFormatter.distanceFromMeters(s.startM, units), UnitFormatter.distanceFromMeters(s.endM, units)), style = Forge.type.subhead, color = quiet)
            s.slope?.let { Text(listOf(UnitFormatter.elevationFromMeters(abs(s.changeM), units), it).joinToString(", "), style = Forge.type.subhead, color = quiet) }
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(s.time, style = Forge.type.headline, color = Forge.colors.text)
            s.difference?.let { Text(it, style = Forge.type.subhead, color = quiet) }
        }
    }
}

/** The steeper it goes up, the stronger the colour under the line; flat and downhill stay neutral. */
@Composable
private fun WayProfile(pacing: WayPacing, spoken: String, units: UnitSystem) {
    val accent = Forge.colors.trainingAccent
    val data = Forge.colors.textSecondary
    val ink = Forge.colors.text
    Column(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Canvas(Modifier.fillMaxWidth().height(130.dp)) {
            val places = pacing.points.map { Offset(it.x * size.width, size.height * (1 - it.y * 0.9f) - 2.dp.toPx()) }
            val area = smoothArea(places, size.height)
            drawPath(area, data.copy(alpha = 0.16f))
            // Neighbours of one level as one piece, so that no seams show between them.
            var from = 0
            for (i in 1 until pacing.points.size) {
                val level = pacing.points[from].level
                if (pacing.points[i].level == level && i < pacing.points.lastIndex) continue
                if (level > 0) clipRect(left = places[from].x, right = maxOf(places[i].x, places[from].x + 2.dp.toPx())) {
                    drawPath(area, accent.copy(alpha = WAY_STEEP[level.coerceIn(0, 3)]))
                }
                from = i
            }
            drawPath(smoothLine(places), ink, style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round))
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            listOf(0.0, pacing.meters / 2, pacing.meters).forEach { Text(UnitFormatter.distanceFromMeters(it, units), style = Forge.type.caption, color = data) }
        }
    }
}

private val WAY_STEEP = floatArrayOf(0f, 0.3f, 0.6f, 0.95f)
