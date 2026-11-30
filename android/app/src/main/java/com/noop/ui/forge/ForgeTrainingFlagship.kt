package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Healing
import androidx.compose.material.icons.rounded.LocalHospital
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.PauseCircle
import androidx.compose.material.icons.rounded.WavingHand
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTrainingFlagship
import com.noop.core.CoreTrainingGuidance
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle

/**
 * Fork (DX23876), Training Load plan §9.7: the flagship training parts on the Training tab, as iOS's
 * `ForgeTrainingFlagship`: the safety notes, the way back after a break, today's moments, the walking and running
 * plans and "Not feeling well?" always in reach. Every rule and every word comes from the core
 * (`CoreTrainingFlagship`, the guidance snapshot); this only lays it out.
 */
@Composable
internal fun ForgeTrainingFlagship(guidance: CoreTrainingGuidance.Snapshot?, onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var reload by remember { mutableIntStateOf(0) }
    val texts by produceState<CoreTrainingFlagship.Texts?>(null) {
        value = withContext(Dispatchers.IO) { CoreTrainingFlagship.texts() }
    }
    val hold = guidance?.safety?.noProgression ?: false
    val plans by produceState(emptyList<CoreTrainingFlagship.Plan>(), reload, guidance?.today, hold) {
        value = withContext(Dispatchers.IO) {
            listOfNotNull(CoreTrainingFlagship.plan(context, "walk", hold), CoreTrainingFlagship.plan(context, "run", hold))
        }
    }
    var unwell by remember { mutableStateOf(false) }
    var caring by remember { mutableStateOf(false) }
    var setup by remember { mutableStateOf<String?>(null) }
    val t = texts ?: return
    fun changed() { reload++; onChanged() }

    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        guidance?.let { g ->
            // The one offer of Detailed after about four weeks (§9.3), never a switch the wearer did not make.
            if (g.offerDetailedMode) ForgeCard(modifier = Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Text(t.offerDetailed, style = Forge.type.body, color = Forge.colors.text)
                    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        ForgeCapsuleChip(t.showDetailed, prominent = true) { CoreTrainingFlagship.setMode(context, "detailed", true); changed() }
                        ForgeCapsuleChip(t.keepSimple) { CoreTrainingFlagship.setMode(context, "simple", true); changed() }
                    }
                }
            }
            SafetyNotes(g.safety, t) { args ->
                scope.launch {
                    withContext(Dispatchers.IO) { CoreTrainingFlagship.updateSafety(context, args) }
                    changed()
                }
            }
            g.comebackText?.let { line ->
                ForgeCard(modifier = Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(if (g.away) Icons.Rounded.PauseCircle else Icons.Rounded.WavingHand, contentDescription = null,
                             tint = Forge.colors.accent, modifier = Modifier.size(22.dp))
                        Spacer(Modifier.width(ForgeMetrics.space3))
                        Text(line, style = Forge.type.body, color = Forge.colors.text)
                    }
                }
            }
            if (g.momentTexts.isNotEmpty()) {
                ForgeCard(modifier = Modifier.fillMaxWidth(), wash = Forge.colors.charge) {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        g.momentTexts.forEach { m ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = Forge.colors.charge,
                                     modifier = Modifier.size(22.dp))
                                Spacer(Modifier.width(ForgeMetrics.space3))
                                Text(m, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                            }
                        }
                    }
                }
            }
        }
        // "Go easy on…" (Q73): the spared parts, the note after repeated pain, and the way to add one.
        guidance?.painCheckText?.let { Note(Icons.Rounded.LocalHospital, Forge.colors.textSecondary, it, null) {} }
        guidance?.bodyCare?.forEach { (part, text) ->
            ForgeCard(modifier = Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Healing, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(20.dp))
                    Spacer(Modifier.width(ForgeMetrics.space3))
                    Text(text, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    TextButton(onClick = {
                        scope.launch {
                            withContext(Dispatchers.IO) { CoreTrainingFlagship.setBodyCare(context, part, null, remove = true) }
                            changed()
                        }
                    }) { Text(t.remove) }
                }
            }
        }
        ForgeCapsuleChip(t.goEasyOn, Icons.Rounded.Healing) { caring = true }
        plans.forEach { p ->
            PlanCard(p, t, onAnswer = { id, answer ->
                scope.launch {
                    withContext(Dispatchers.IO) { CoreTrainingFlagship.answer(id, answer) }
                    changed()
                }
            }, onEnd = {
                scope.launch {
                    withContext(Dispatchers.IO) { CoreTrainingFlagship.end(context, p.kind) }
                    changed()
                }
            })
        }
        val kinds = plans.map { it.kind }.toSet()
        if ("walk" !in kinds || "run" !in kinds) {
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                if ("walk" !in kinds) ForgeCapsuleChip(t.startWalkPlan, Icons.Rounded.DirectionsWalk) { setup = "walk" }
                if ("run" !in kinds) ForgeCapsuleChip(t.startRunPlan, Icons.Rounded.DirectionsRun) { setup = "run" }
            }
        }
        Row(Modifier.heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button) { unwell = true }
                .padding(horizontal = ForgeMetrics.space1),
            verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Healing, contentDescription = null, tint = Forge.colors.textSecondary,
                 modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(t.unwellTitle, style = Forge.type.subhead, color = Forge.colors.textSecondary)
        }
    }

    if (caring) BodyCareDialog(t, onDismiss = { caring = false }) { part, days ->
        caring = false
        scope.launch {
            withContext(Dispatchers.IO) { CoreTrainingFlagship.setBodyCare(context, part, days, remove = false) }
            changed()
        }
    }
    if (unwell) UnwellDialog(t, onDismiss = { unwell = false }) { signs ->
        unwell = false
        scope.launch {
            withContext(Dispatchers.IO) {
                CoreTrainingFlagship.updateSafety(context, JSONObject().put("action", "report").put("signs", JSONArray(signs)))
            }
            changed()
        }
    }
    setup?.let { kind ->
        PlanSetupDialog(kind, t, onDismiss = { setup = null }) { tier, days, start ->
            setup = null
            scope.launch {
                withContext(Dispatchers.IO) { CoreTrainingFlagship.start(context, kind, tier, days, start) }
                changed()
            }
        }
    }
}

@Composable
private fun SafetyNotes(s: CoreTrainingGuidance.Safety, t: CoreTrainingFlagship.Texts, onUpdate: (JSONObject) -> Unit) {
    val critical = ForgeTokens.StrandPalette.statusCritical.resolve()
    val warning = ForgeTokens.StrandPalette.statusWarningForeground.resolve()
    if (s.doctorNote) Note(Icons.Rounded.LocalHospital, critical, t.doctorNoteTitle, t.doctorNoteBody) {
        TextButton(onClick = { onUpdate(JSONObject().put("action", "clear")) }) { Text(t.clearWarnings) }
    }
    if (s.showWarningSigns) {
        val body = listOfNotNull(t.pregnancyWarningSigns, t.pregnancyHolds, t.postpartumClearance.takeIf { s.postpartum })
            .joinToString(" ")
        Note(Icons.Rounded.MonitorHeart, warning, if (s.postpartum) t.postpartumTitle else t.pregnancyTitle, body) {}
    } else if (s.clearanceNote) {
        Note(Icons.Rounded.LocalHospital, Forge.colors.textSecondary, t.clearanceNote, null) {}
    }
    if (s.professionalNote) Note(Icons.Rounded.Healing, warning, t.professionalNoteTitle, t.professionalNoteBody) {}
    if (s.askPulseMedication) Note(Icons.Rounded.MonitorHeart, Forge.colors.textSecondary, t.pulseQuestionTitle,
                                   t.pulseQuestionBody) {
        Row {
            TextButton(onClick = { onUpdate(JSONObject().put("action", "pulseMedication").put("value", true)) }) { Text(t.yes) }
            TextButton(onClick = { onUpdate(JSONObject().put("action", "pulseMedication").put("value", false)) }) { Text(t.no) }
        }
    }
}

@Composable
private fun Note(icon: ImageVector, tint: Color, title: String, body: String?, actions: @Composable () -> Unit) {
    ForgeCard(modifier = Modifier.fillMaxWidth(), wash = tint) {
        Row(verticalAlignment = Alignment.Top) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
            Spacer(Modifier.width(ForgeMetrics.space3))
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                body?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
                actions()
            }
        }
    }
}

@Composable
private fun PlanCard(p: CoreTrainingFlagship.Plan, t: CoreTrainingFlagship.Texts, onAnswer: (String, String) -> Unit,
                     onEnd: () -> Unit) {
    val colors = Forge.colors
    val today = LocalDate.now().toString()
    ForgeCard(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(if (p.kind == "walk") Icons.Rounded.DirectionsWalk else Icons.Rounded.DirectionsRun,
                     contentDescription = null, tint = colors.accent, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(ForgeMetrics.space2))
                Text(p.name, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.accent,
                     modifier = Modifier.weight(1f))
                Text(p.stepText, style = Forge.type.footnote, color = colors.textSecondary)
            }
            LinearProgressIndicator(progress = { (p.step + 1f) / p.stepCount.coerceAtLeast(1) },
                                    modifier = Modifier.fillMaxWidth(), color = colors.accent, trackColor = colors.inset)
            p.days.firstOrNull { it.day == today }?.let { d ->
                Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1),
                       verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    Text(t.today, style = Forge.type.footnote, color = colors.textSecondary)
                    Text(d.text, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                    if (d.status == "planned" || d.status == "moved") {
                        Row(Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                            ForgeCapsuleChip(t.markDone, Icons.Rounded.Check, prominent = true) { onAnswer(d.id, "done") }
                            ForgeCapsuleChip(t.markPainful) { onAnswer(d.id, "painful") }
                            ForgeCapsuleChip(t.markSkipped) { onAnswer(d.id, "skipped") }
                        }
                    } else {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(if (d.status == "done") t.markDone else t.markSkipped, style = Forge.type.body,
                                 color = colors.textSecondary, modifier = Modifier.weight(1f))
                            TextButton(onClick = { onAnswer(d.id, "undo") }) { Text(t.undo) }
                        }
                    }
                }
            }
            p.days.filter { it.day > today }.take(2).forEach { d ->
                Column {
                    Text(dayName(d.day), style = Forge.type.footnote, color = colors.textSecondary)
                    Text(d.text, style = Forge.type.body, color = colors.text)
                }
            }
            TextButton(onClick = onEnd) { Text(t.endPlan, color = colors.textSecondary) }
        }
    }
}

private fun dayName(day: String): String = runCatching {
    LocalDate.parse(day).dayOfWeek.getDisplayName(TextStyle.FULL, java.util.Locale.getDefault())
}.getOrDefault(day)

@Composable
private fun UnwellDialog(t: CoreTrainingFlagship.Texts, onDismiss: () -> Unit, onSave: (List<String>) -> Unit) {
    var picked by remember { mutableStateOf(setOf<String>()) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(t.unwellTitle) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                Text(t.unwellPrompt, style = Forge.type.body, color = Forge.colors.text)
                t.signs.forEach { (key, label) ->
                    ToggleRow(label, null, key in picked) { on -> picked = if (on) picked + key else picked - key }
                }
                Text(t.doctorNoteBody, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        },
        confirmButton = { TextButton(enabled = picked.isNotEmpty(), onClick = { onSave(picked.toList()) }) { Text(t.save) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(t.cancel) } },
    )
}

@Composable
private fun PlanSetupDialog(kind: String, t: CoreTrainingFlagship.Texts, onDismiss: () -> Unit,
                            onStart: (tier: String, days: List<Int>, start: Int) -> Unit) {
    var tier by remember { mutableStateOf("beginner") }
    var days by remember { mutableStateOf(setOf(1, 3, 6)) }
    var start by remember { mutableIntStateOf(0) }
    val steps by produceState(emptyList<String>(), tier) {
        value = withContext(Dispatchers.IO) { CoreTrainingFlagship.preview(kind, tier) }
    }
    LaunchedEffect(tier) { start = 0 }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (kind == "walk") t.walkPlanName else t.runPlanName) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                if (kind == "run") {
                    ChoiceCheckRow(t.tierBeginner, tier == "beginner") { tier = "beginner" }
                    ChoiceCheckRow(t.tierLeisure, tier == "leisure") { tier = "leisure" }
                }
                Text(t.days, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                DayOfWeek.entries.forEach { d ->
                    val n = d.value   // 1 Monday … 7 Sunday, the core's `TrainingWeekday`
                    ToggleRow(d.getDisplayName(TextStyle.FULL, java.util.Locale.getDefault()), null, n in days) { on ->
                        days = if (on) days + n else days - n
                    }
                }
                Text(t.startAt, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.material3.IconButton(enabled = start > 0, onClick = { start-- }) {
                        Icon(Icons.Rounded.Remove, contentDescription = t.startAt)
                    }
                    androidx.compose.material3.IconButton(enabled = start < steps.size - 1, onClick = { start++ }) {
                        Icon(Icons.Rounded.Add, contentDescription = t.startAt)
                    }
                }
                steps.getOrNull(start)?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
                Text(t.painNote, style = Forge.type.footnote, color = Forge.colors.textTertiary)
            }
        },
        confirmButton = {
            TextButton(enabled = days.isNotEmpty(), onClick = { onStart(tier, days.sorted(), start) }) { Text(t.startPlan) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(t.cancel) } },
    )
}

/**
 * "Health and safety" (Q67, Q68), as iOS's `TrainingSafetySettings`: pregnancy or the time after a birth, the health
 * check and the pulse question. Each answer goes through the core (`safety.update`).
 */
@Composable
internal fun ForgeSafetySettings(onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var revision by remember { mutableIntStateOf(0) }
    val t by produceState<CoreTrainingFlagship.Texts?>(null) {
        value = withContext(Dispatchers.IO) { CoreTrainingFlagship.texts() }
    }
    val answers = remember(revision) { CoreTrainingFlagship.safetyAnswers(context) }
    val texts = t ?: return
    fun update(args: JSONObject) {
        scope.launch {
            withContext(Dispatchers.IO) { CoreTrainingFlagship.updateSafety(context, args) }
            revision++; onChanged()
        }
    }
    ForgeCard(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(texts.healthAndSafety, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(texts.pregnancy, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            listOf("none" to texts.notPregnant, "pregnant" to texts.pregnant, "postpartum" to texts.afterBirth).forEach { (raw, label) ->
                ChoiceCheckRow(label, answers.lifeState == raw) {
                    update(JSONObject().put("action", "lifeState").put("state", raw))
                }
            }
            Answer(texts.knownCondition, texts.knownConditionCaption, answers.knownCondition, texts) { v ->
                update(JSONObject().put("action", "knownCondition").apply { if (v != null) put("value", v) })
            }
            Answer(texts.pulseQuestionTitle, texts.pulseCaption, answers.pulseMedication, texts) { v ->
                update(JSONObject().put("action", "pulseMedication").apply { if (v != null) put("value", v) })
            }
        }
    }
}

@Composable
private fun Answer(title: String, caption: String, value: Boolean?, t: CoreTrainingFlagship.Texts, onSet: (Boolean?) -> Unit) {
    Column(Modifier.padding(top = ForgeMetrics.space2)) {
        Text(title, style = Forge.type.body, color = Forge.colors.text)
        Text(caption, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        ChoiceCheckRow(t.notAnswered, value == null) { onSet(null) }
        ChoiceCheckRow(t.yes, value == true) { onSet(true) }
        ChoiceCheckRow(t.no, value == false) { onSet(false) }
    }
}

/** Simple or Detailed (§9.3), as iOS's `TrainingModeSettings`: the wearer's choice, never switched for them. */
@Composable
internal fun ForgeModeSettings(current: String, onChanged: () -> Unit) {
    val context = LocalContext.current
    val t by produceState<CoreTrainingFlagship.Texts?>(null) {
        value = withContext(Dispatchers.IO) { CoreTrainingFlagship.texts() }
    }
    val texts = t ?: return
    ForgeCard(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(texts.modeTitle, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            texts.modes.forEach { (raw, label) ->
                ChoiceCheckRow(label, current == raw) { CoreTrainingFlagship.setMode(context, raw, false); onChanged() }
            }
            Text(texts.modeCaption, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
    }
}

@Composable
private fun BodyCareDialog(t: CoreTrainingFlagship.Texts, onDismiss: () -> Unit, onSave: (String, Int?) -> Unit) {
    var part by remember { mutableStateOf("knee") }
    var days by remember { mutableStateOf<Int?>(7) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(t.goEasyOn) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                t.parts.forEach { (key, label) -> ChoiceCheckRow(label, part == key) { part = key } }
                Spacer(Modifier.width(ForgeMetrics.space2))
                listOf<Pair<Int?, String>>(7 to t.oneWeek, 14 to t.twoWeeks, null to t.untilRemoved).forEach { (d, label) ->
                    ChoiceCheckRow(label, days == d) { days = d }
                }
                Text(t.goEasyCaption, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        },
        confirmButton = { TextButton(onClick = { onSave(part, days) }) { Text(t.save) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(t.cancel) } },
    )
}
