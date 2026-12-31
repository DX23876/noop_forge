package com.noop.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.SportsScore
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import com.noop.core.CoreStudio.str
import com.noop.core.RecordAttempts
import com.noop.core.StudioText
import com.noop.ui.forge.ForgeHaptic
import com.noop.ui.forge.studio.StudioMeterBar
import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The record attempt on the page of the running workout (iOS `LiveRecordCard`): warm up, start it with one tap, then ahead or behind
 * an even pace. It guides only; the best time is read from the recorded route once the workout is saved.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun LiveRecordCard(workout: AppViewModel.ActiveWorkout) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    LaunchedEffect(Unit) { RecordAttempts.load(context) }
    val attempt = RecordAttempts.attempt ?: return
    val day = remember(workout.startMs) { Instant.ofEpochMilli(workout.startMs).atZone(ZoneId.systemDefault()).toLocalDate().toString() }
    if (attempt.str("day") != day || workout.sport.name != "Running") return
    val now by rememberUpdatedState(workout)
    var page by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(attempt) {
        var before: String? = null
        while (true) {
            RecordAttempts.reading(context, attempt, now.distanceM, moving(now))?.let {
                page = it
                val phase = it.str("phase")
                if (phase == "finished" && before == "running") ForgeHaptic.SUCCESS.play(view)
                before = phase
            }
            delay(1000)
        }
    }
    val p = page ?: return
    val phase = p.str("phase")
    Column(Modifier.fillMaxWidth().background(Palette.surfaceRaised, RoundedCornerShape(Metrics.cardRadius)).padding(16.dp),
           verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Rounded.SportsScore, null, tint = Palette.textSecondary, modifier = Modifier.size(20.dp))
            Text(p.optString("goal"), style = NoopType.subhead, color = Palette.textSecondary)
        }
        Text(p.optString("head"), style = if (phase == "running") NoopType.title2 else NoopType.headline,
             color = if (p.str("tone") == "ahead") Palette.statusPositive else Palette.textPrimary)
        p.str("line")?.let { Text(it, style = NoopType.subhead, color = Palette.textSecondary) }
        if (phase == "running" || phase == "gone") {
            StudioMeterBar(p.optDouble("share"), Palette.effortColor, height = 6.dp)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(p.str("spent").orEmpty(), style = NoopType.footnote, color = Palette.textSecondary)
                p.str("left")?.let { Text(StudioText.t("%@ to go", it), style = NoopType.footnote, color = Palette.textSecondary) }
            }
        }
        if (!workout.gpsEnabled) Text(StudioText.t("A record needs your route. Allow the location, or your time cannot be measured."), style = NoopType.footnote, color = Palette.statusWarningForeground)
        if (phase == "warmUp") Button(
            onClick = { scope.launch { RecordAttempts.begin(context, attempt, now.distanceM, moving(now)) } },
            enabled = workout.gpsEnabled && workout.track.isNotEmpty() && workout.pausedAtMs == null,
            colors = solidButtonColors(Palette.trainingTint),
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text(p.optString("button"), style = NoopType.headline) }
        // Why it cannot be tapped yet: the card with the signal stands further down the page.
        if (phase == "warmUp" && workout.gpsEnabled && workout.track.isEmpty()) Text(StudioText.t("Finding GPS"), style = NoopType.footnote, color = Palette.textSecondary)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            if (phase == "running" || phase == "gone") TextButton(onClick = { RecordAttempts.again(context, attempt) }) { Text(p.optString("button"), color = Palette.textPrimary) }
            if (phase != "finished") TextButton(onClick = { RecordAttempts.set(context, null) }) { Text(p.optString("stop"), color = Palette.textPrimary) }
        }
    }
}

private fun moving(w: AppViewModel.ActiveWorkout): Double =
    ActiveWorkoutClock.activeElapsedSeconds(startMs = w.startMs, pausedAtMs = w.pausedAtMs, pausedDurationMs = w.pausedDurationMs,
                                            nowMs = System.currentTimeMillis()).toDouble()
