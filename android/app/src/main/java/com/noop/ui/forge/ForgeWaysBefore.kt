package com.noop.ui.forge

import android.text.format.DateFormat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWayPlan
import org.json.JSONObject

/*
 * What waits on a way when it is started at a time of day. The iPhone's `WayBeforeCard`; the core works it out and writes every line
 * (`wayplan.before`). Only lines something is known about, nothing is asked online for it.
 * Analysis migration required: no.
 */

@Composable
internal fun WayBeforeCard(way: ShownWay) {
    val context = LocalContext.current
    // Null until a time was chosen: the core names the next quarter of an hour.
    var chosen by rememberSaveable(way.ref) { mutableStateOf<Int?>(null) }
    var answer by remember(way.ref) { mutableStateOf<JSONObject?>(null) }
    var picks by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(way, chosen) { answer = CoreWayPlan.before(context, way.ref, way.family, chosen) }
    val shown = answer ?: return
    ForgeCard(Modifier.fillMaxWidth()) {
        Column {
            Text(shown.optString("titleText"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            Line(shown.optString("startText"), shown.optString("startValue"), shown.str("tomorrowText"), Modifier.clickable(role = Role.Button) { picks = true }, action = true)
            shown.optJSONArray("lines").objects().forEach { line ->
                HubDivider(0.dp)
                Line(line.optString("title"), line.optString("value"), line.str("detail"))
            }
            shown.str("sourceText")?.let { Text(it, Modifier.padding(top = ForgeMetrics.space1), style = Forge.type.caption, color = Forge.colors.textSecondary) }
        }
    }
    if (picks) StartTimeDialog(shown.optInt("startMinute"), { picks = false }) { chosen = it; picks = false }
}

/** The answer goes under what it is about where both do not fit beside each other. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Line(title: String, value: String, detail: String?, modifier: Modifier = Modifier, action: Boolean = false) {
    Column(modifier.fillMaxWidth().heightIn(min = 48.dp).semantics(mergeDescendants = true) {}.padding(vertical = ForgeMetrics.space2),
        verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically)) {
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(title, style = Forge.type.subhead, color = Forge.colors.textSecondary)
            Text(value, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = if (action) Forge.colors.trainingAccent else Forge.colors.text)
        }
        detail?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun StartTimeDialog(minute: Int, onDismiss: () -> Unit, onPick: (Int) -> Unit) {
    val state = rememberTimePickerState(initialHour = minute / 60, initialMinute = minute % 60, is24Hour = DateFormat.is24HourFormat(LocalContext.current))
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = { onPick(state.hour * 60 + state.minute) }) { Text(stringResource(R.string.forge_lay_save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_lay_cancel)) } },
        text = { TimePicker(state = state) },
    )
}
