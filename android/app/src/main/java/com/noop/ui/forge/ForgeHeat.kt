package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreHeat
import com.noop.core.CorePastWeather
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreTrainingReports
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.WorkoutEditing
import java.text.NumberFormat
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * How used to heat the wearer is, counted from their sessions and the weather (`CoreHeat`). The advice for now stands first, and
 * nothing here asks anybody to go out into the heat. The iPhone's `ForgeHeatPage`.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeHeatPage(@Suppress("UNUSED_PARAMETER") viewModel: AppViewModel, onBack: () -> Unit, @Suppress("UNUSED_PARAMETER") onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var read by remember { mutableStateOf<JSONObject?>(null) }
    var failed by remember { mutableStateOf(false) }
    var refused by remember { mutableStateOf(false) }
    var asksWeather by remember { mutableStateOf(false) }
    var round by remember { mutableIntStateOf(0) }
    LaunchedEffect(round) {
        for (pass in 0 until WEATHER_PASSES) {
            val next = CoreHeat.read(context).json
            failed = next == null
            read = next ?: break
            if (!CorePastWeather.fetch(context, next.optJSONObject("page")?.optJSONArray("needs"))) break
        }
    }
    ForgePlainPage(MoreDest.Heat.pageTitle(), onBack) {
        read?.let { h ->
            val page = h.optJSONObject("page") ?: JSONObject()
            h.str("adviceText")?.let { HeatAdvice(it, strong = h.str("advice") == "against") }
            ForgePagePhoto(wearerPhoto(com.noop.R.drawable.msg_heat_fountain, com.noop.R.drawable.msg_heat_shade, com.noop.R.drawable.msg_heat_fountain), height = 150.dp)
            HeatState(h, page)
            h.str("missingText")?.let { missing ->
                ForgeCard(Modifier.fillMaxWidth()) {
                    ForgeQuietText(missing)
                    if (h.optBoolean("askWeather") && !refused) ForgeTextAction(StudioText.t("Add the weather")) { asksWeather = true }
                }
            }
            val questions = page.optJSONArray("questions").objects()
            if (questions.isNotEmpty()) HeatQuestions(h.optString("askText"), questions) { q, hot ->
                scope.launch {
                    CoreHeat.answer(context, CoreWorkoutKey(q.optString("deviceId"), q.optLong("startTs"), q.optString("sport")), hot)
                    round++
                }
            }
            h.optJSONArray("pulse").objects().forEach { p ->
                ForgeCard(Modifier.fillMaxWidth()) {
                    Text(p.optString("text"), style = Forge.type.body, color = Forge.colors.text)
                    p.str("reasonText")?.let { ForgeQuietText(it) }
                }
            }
        }
        if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { round++ }) }
        else if (read == null) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(5)) }
    }
    if (asksWeather) WaysWindow({ asksWeather = false }) { PastWeatherConsentPage { yes -> asksWeather = false; if (yes) round++ else refused = true } }
}

@Composable
private fun HeatAdvice(text: String, strong: Boolean) = ForgeCard(Modifier.fillMaxWidth()) {
    Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.Warning, contentDescription = null, tint = if (strong) ForgeTokens.Color.systemRed.resolve() else Forge.colors.text)
        Text(text, style = if (strong) Forge.type.body.copy(fontWeight = FontWeight.SemiBold) else Forge.type.body, color = Forge.colors.text)
    }
}

@Composable
private fun HeatState(h: JSONObject, page: JSONObject) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(h.optString("title"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
        h.str("line")?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
        if (h.heatPhase() != "none") {
            h.str("daysText")?.let { ForgeQuietText(it) }
            val curve = remember(h) {
                page.optJSONObject("state")?.optJSONArray("course").objects().map { d ->
                    val day = LocalDate.parse(d.optString("day"))
                    CoreTrainingReports.Point(day.toString(), day.atStartOfDay(ZoneId.systemDefault()).toEpochSecond(), d.optDouble("form"))
                }
            }
            if (curve.size > 1) ReportChart(curve, Forge.colors.trainingAccent, MoreDest.Heat.pageTitle(), null, heading = false) { NumberFormat.getPercentInstance().format(it) }
        }
        h.str("safetyText")?.let { ForgeQuietText(it) }
        h.str("methodText")?.let { ReportNote(it) }
        h.str("sunText")?.let { ReportNote(it) }
    }
}

@Composable
private fun HeatQuestions(ask: String, list: List<JSONObject>, onAnswer: (JSONObject, Boolean) -> Unit) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
        Text(ask, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
        list.forEach { q ->
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(listOf(WorkoutEditing.displaySport(q.optString("sport")), shortDate(q.optString("day"))).joinToString(", "), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold),
                     color = Forge.colors.text)
                ForgeCardButtons(StudioText.t("Yes"), StudioText.t("No"), onSecond = { onAnswer(q, false) }) { onAnswer(q, true) }
            }
        }
    }
}
