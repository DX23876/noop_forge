package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.CoreMedications
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.notif.MedicationReminder
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The doses due now, to tick right in the plus, as on the iPhone (`DueDoses.swift`). Draws nothing while the medication plan is off,
 * while its page is locked and not opened, or while nothing is due. With the names hidden (the switch on the medication page) every
 * time of day is one row that says how many.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun DueDoses() {
    val context = LocalContext.current
    // Shown to nobody who could not open the page.
    if (!pageReady("medication") || !ForgeExtras.isOn(context, ForgeExtras.MEDICATION) || !PrivateLock.isOpen(context, PrivateArea.medication)) return
    // Counts as a private page while it is on screen: the overview of recent apps shows none of it.
    if (PrivateLock.isLocked(context, PrivateArea.medication)) PrivateOnScreen()
    val scope = rememberCoroutineScope()
    var today by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    // What was due as the plus opened stays with its tick until it closes, so a wrong tap can be taken back.
    var asked by remember { mutableStateOf<Set<String>?>(null) }
    var late by remember { mutableStateOf<String?>(null) }
    var turn by remember { mutableIntStateOf(0) }
    var problem by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    LaunchedEffect(turn) {
        CoreMedications.state(context).json?.let { today = it.optJSONArray("doses").jsonItems(); late = it.str("lateText") }
        if (asked == null) asked = today.filter { it.optBoolean("isDue") }.map(::doseId).toSet()
    }
    val doses = today.filter { it.optBoolean("isDue") || doseId(it) in asked.orEmpty() }
    if (doses.isEmpty()) return
    val answer: (List<JSONObject>, CoreMedications.Answer) -> Unit = { some, word ->
        busy = true
        scope.launch {
            val said = CoreMedications.answer(context, some.map(::doseOf), word)
            problem = said.problem()
            busy = false
            if (said.ok) { MedicationReminder.refreshSoon(context); turn++ }
        }
    }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(StudioText.t("To take now"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            Column {
                if (MedicationPrefs.hidesNames(context)) {
                    val times = doses.groupBy { it.getInt("minute") }.toSortedMap().toList()
                    times.forEachIndexed { i, (minute, together) ->
                        if (i > 0) HubDivider(54.dp)
                        val open = together.filter { it.getString("state") == "open" }
                        MedicationDoseRow(StudioText.t("%lld to take", together.size), PrivateFormat.time(context, minute),
                                          if (open.isEmpty()) together[0].getString("state") else "open", busy) { answer(open.ifEmpty { together }, it) }
                    }
                } else doses.forEachIndexed { i, dose ->
                    if (i > 0) HubDivider(54.dp)
                    MedicationDoseRow(dose.getString("name"), doseLine(context, dose), dose.getString("state"), busy) { answer(listOf(dose), it) }
                }
            }
        }
        MedicationLateLine(late)
        problem?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
    }
}
