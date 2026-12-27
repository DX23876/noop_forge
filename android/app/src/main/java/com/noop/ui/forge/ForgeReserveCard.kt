package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import com.noop.core.CoreReserve
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreTrainingReports
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.data.WorkoutRow
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import org.json.JSONObject

/**
 * What was left in the tank over a ride with a power meter (`CoreReserve.ride`, iOS `ReserveRideCard`). Nothing at all without
 * measured power; with power but too few hard rides it says what is missing.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ReserveRideCard(row: WorkoutRow) {
    val context = LocalContext.current
    var read by remember(row.startTs, row.sport) { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(row.startTs, row.sport) { read = CoreReserve.ride(context, CoreWorkoutKey(row.deviceId, row.startTs, row.sport)).json }
    val r = read ?: return
    val refusal = r.str("refusal")
    if (refusal == "noPower") return
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(r.optString("title"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            if (refusal != null) { ForgeQuietText(r.optString("text")); return@Column }
            val course = r.optJSONObject("course") ?: return@Column
            Text(StudioText.t("Lowest point: %@", r.optString("lowestText")), style = Forge.type.body, color = Forge.colors.text)
            val curve = remember(r) { curve(course) }
            if (curve.size > 1) ReportChart(curve, Forge.colors.trainingAccent, r.optString("title"), null, heading = false, date = { time(it.startTs) }) {
                NumberFormat.getPercentInstance().format(it)
            }
            r.optJSONArray("efforts").objects().forEach { e ->
                Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text(time(e.optJSONObject("effort")?.optLong("startTs") ?: 0), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    ForgeQuietText(e.optString("text"))
                }
            }
            r.str("tooLowText")?.let { ForgeQuietText(it) }
            r.str("explainText")?.let { ReportNote(it) }
            r.str("aboutText")?.let { ReportNote(it) }
        }
    }
}

/** A value a second is more than a phone's width: the lowest of each step stays, so no dip is lost. */
private fun curve(course: JSONObject): List<CoreTrainingReports.Point> {
    val left = course.optJSONArray("left") ?: return emptyList()
    val first = course.optLong("firstTs")
    val step = maxOf(1, left.length() / 240)
    return (0 until left.length() step step).map { i ->
        CoreTrainingReports.Point("", first + i, (i until minOf(i + step, left.length())).minOf { left.optDouble(it) })
    }
}

private fun time(ts: Long): String = Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT))
