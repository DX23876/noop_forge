package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CorePastWeather
import com.noop.core.CoreRouteRefresh
import com.noop.core.CoreRoutes
import com.noop.core.CoreRunning
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreTrainingReports
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.forge.studio.RacePageView
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** A page reads itself again at most this often while weather comes in; the rest comes the next time. */
internal const val WEATHER_PASSES = 6

/**
 * Speed and best times: getting fitter, what you could run, best times, stretches (`CoreRunning`, `CoreRoutes`). The iPhone's
 * `ForgeSpeedPage`. Reads what `CoreRouteRefresh` left behind; it is never started from here.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeSpeedPage(viewModel: AppViewModel, onBack: () -> Unit, @Suppress("UNUSED_PARAMETER") onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    var fitness by remember { mutableStateOf<JSONObject?>(null) }
    var outlook by remember { mutableStateOf<JSONObject?>(null) }
    var paces by remember { mutableStateOf<CoreTrainingReports.RunTimes?>(null) }
    var plan by remember { mutableStateOf<JSONObject?>(null) }
    val bests = remember { androidx.compose.runtime.mutableStateMapOf<String, JSONObject>() }
    val stretches = remember { androidx.compose.runtime.mutableStateMapOf<String, JSONObject>() }
    var failed by remember { mutableStateOf(false) }
    var asksWeather by remember { mutableStateOf(false) }
    var round by remember { mutableIntStateOf(0) }
    var boards by remember { mutableIntStateOf(0) }
    var family by rememberSaveable { mutableStateOf("running") }
    val reading by CoreRouteRefresh.progress.collectAsState()

    // The boards again after a stretch was named, and once the first reading of older workouts has ended.
    LaunchedEffect(round, boards, reading == null) {
        for (f in listOf("running", "cycling")) {
            CoreRoutes.best(context, f).json?.let { bests[f] = it } ?: run { failed = true }
            CoreRoutes.stretches(context, f).json?.let { stretches[f] = it } ?: run { failed = true }
        }
    }
    LaunchedEffect(round) {
        failed = false
        plan = withContext(Dispatchers.IO) { CoreStudio.load(context) }?.optJSONObject("active")
        paces = CoreRunning.paces(context)
        CoreRunning.outlook(context).json?.let { outlook = it } ?: run { failed = true }
        // Last, because it may wait for the weather of older runs.
        for (pass in 0 until WEATHER_PASSES) {
            val read = CoreRunning.fitness(context).json
            if (read == null) { failed = true; break }
            fitness = read
            if (!CorePastWeather.fetch(context, read.optJSONArray("needs"))) break
        }
    }

    ForgePlainPage(MoreDest.Speed.pageTitle(), onBack) {
        reading?.takeIf { it.of >= 10 }?.let { ForgeQuietText(StudioText.t("Reading your older workouts, %lld of %lld.", it.done, it.of)) }
        if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { round++ }) }
        if (fitness != null || !failed) FitnessCard(fitness) { asksWeather = true }
        if (outlook != null || !failed) OutlookSection(outlook, paces, plan)
        WaysChips(StudioText.t("Sport"), listOf("running" to StudioText.t("Running"), "cycling" to StudioText.t("Cycling")), family) { family = it }
        if (bests[family] != null || !failed) SpeedBests(bests[family], viewModel)
        if (stretches[family] != null || !failed) StretchesSection(stretches[family], viewModel) { boards++ }
    }
    if (asksWeather) WaysWindow({ asksWeather = false }) { PastWeatherConsentPage { yes -> asksWeather = false; if (yes) round++ } }
}

/** The page over whatever is open, a sheet too. */
@Composable
internal fun SpeedWindow(onDismiss: () -> Unit) = WaysWindow(onDismiss) { activityViewModel()?.let { vm -> ForgeSpeedPage(vm, onDismiss) {} } }

@Composable
internal fun SpeedHeading(text: String) =
    ForgeSectionLabel(text, style = Forge.type.title2, color = Forge.sceneInk.text, modifier = Modifier.padding(top = ForgeMetrics.space3).semantics { heading() })

/** "Are you getting fitter?": the answer in one sentence, the pace of each month at the same pulse, and what limits it. */
@Composable
private fun FitnessCard(f: JSONObject?, onAllow: () -> Unit) {
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            if (f == null) { ForgeStateLine(ForgeShown.Loading(3)); return@Column }
            Text(f.optString("title"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            val points = f.optJSONArray("points").objects()
            if (f.str("state") == "early") ForgeStateLine(ForgeShown.TooLittle(f.optString("text"), points.size, 3))
            else Text(f.optString("text"), style = Forge.type.body, color = Forge.colors.text)
            // Faster is up; the axis reads as pace.
            val curve = remember(f) {
                points.filter { it.optDouble("pace") > 0 }.map { p ->
                    val day = LocalDate.parse(p.optString("month") + "-15")
                    CoreTrainingReports.Point(day.toString(), day.atStartOfDay(ZoneId.systemDefault()).toEpochSecond(), 1_000 / p.optDouble("pace"))
                }
            }
            if (curve.size > 1) ReportChart(curve, Forge.colors.trainingAccent, f.optString("title"), null, heading = false, date = { monthName(it.day) }) {
                UnitFormatter.paceFromSecPerKm(1_000 / it, units)
            }
            listOf("what", "thin", "weatherText").forEach { key -> f.str(key)?.let { ReportNote(it) } }
            if (f.optBoolean("askWeather")) ForgeTextAction(StudioText.t("Add the weather"), onClick = onAllow)
            f.str("caveat")?.let { ReportNote(it) }
        }
    }
}

private fun monthName(day: String): String = LocalDate.parse(day).format(DateTimeFormatter.ofPattern("LLLL yyyy"))

/** "What you could run": a range for each distance, what it rests on, and the four pace zones. */
@Composable
private fun OutlookSection(o: JSONObject?, paces: CoreTrainingReports.RunTimes?, plan: JSONObject?) {
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    var race by remember { mutableStateOf<String?>(null) }
    SpeedHeading(StudioText.t("What you could run"))
    when (o?.str("state")) {
        null -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(4)) }
        "rows" -> {
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                o.optJSONArray("rows").objects().forEachIndexed { i, row ->
                    if (i > 0) HubDivider(ForgeMetrics.space4)
                    val goal = row.str("goalId")?.takeIf { plan != null }
                    OutlookRow(row, goal?.let { { race = it } })
                }
            }
            listOf("basis", "conditions").forEach { key -> o.str(key)?.let { ReportNote(it) } }
            paces?.let { PaceZonesCard(it, units) }
        }
        "nothing" -> if (paces != null) { RunTimesCard(paces); PaceZonesCard(paces, units) }
                     else ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Empty(o.optString("text"))) }
        // Training is stopped by the safety answers: the sentence and no paces to run at.
        else -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Empty(o.optString("text"))) }
    }
    val goal = race
    if (goal != null && plan != null) WaysWindow({ race = null }) { RacePageView(plan, goal, onClose = { race = null }) }
}

@Composable
private fun OutlookRow(row: JSONObject, onOpen: (() -> Unit)?) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).then(if (onOpen == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onOpen))
            .semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        val hasTime = row.has("valueS") && !row.isNull("valueS")
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(row.optString("name"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            if (!hasTime) ReportNote(row.optString("text"))
            if (onOpen != null) row.str("race")?.let { ReportNote(it) }
        }
        if (hasTime) Text(row.optString("text"), style = Forge.type.bodyNumber.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        if (onOpen != null) Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}
