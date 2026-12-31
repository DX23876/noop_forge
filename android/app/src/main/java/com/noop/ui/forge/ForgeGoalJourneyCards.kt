package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreGoalActions
import com.noop.core.StudioText
import java.text.NumberFormat

// The journey cards of a goal without a catalog page, and the planned sessions of every goal (iOS `JourneyView`). Every
// sentence and figure is the core's (`CoreGoalJourney`); what the wearer changes goes back through [JourneyChange].

/** What a journey card asks its page to do. */
internal sealed interface JourneyChange {
    data class Log(val text: String) : JourneyChange
    data class Move(val waypoint: String, val value: Double, val day: String) : JourneyChange
    data class Remove(val waypoint: String) : JourneyChange
    data object Reset : JourneyChange
}

@Composable
internal fun GoalJourneyCards(j: CoreGoalActions.Journey, onChange: (JourneyChange) -> Unit) {
    j.progress?.let { ProgressCard(it) { text -> onChange(JourneyChange.Log(text)) } }
    if (j.route.isNotEmpty()) RouteCard(j, onChange)
    j.trend?.let { trend ->
        JourneySection(StudioText.t("Trend towards the goal"), trend.title) {
            Text(trend.text, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            WorkedOut(j.trendExplanation)
        }
    }
    j.weeks?.let { WeeksCard(it) }
    j.next?.let { ReachedCard(j, it) }
    j.readiness?.let { r ->
        JourneySection(StudioText.t("Readiness"), r.title) {
            Text(r.text, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            WorkedOut(j.readinessExplanation)
        }
    }
    PlannedCard(j.planned)
}

@Composable
private fun JourneySection(title: String, trailing: String? = null, content: @Composable () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = Forge.type.headline, color = Forge.colors.text, modifier = Modifier.weight(1f))
                trailing?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
            }
            content()
        }
    }
}

/** "How is this worked out?", closed until asked for. */
@Composable
private fun WorkedOut(text: String) {
    if (text.isEmpty()) return
    var open by remember { mutableStateOf(false) }
    val colors = Forge.colors
    val spoken = StudioText.t(if (open) "Hide how this is worked out" else "Show how this is worked out")
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
            .clickable(role = Role.Button, onClickLabel = spoken) { open = !open },
        verticalAlignment = Alignment.CenterVertically) {
        Text(StudioText.t("How is this worked out?"), style = Forge.type.footnote, color = colors.accent)
        Icon(if (open) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, contentDescription = null,
             tint = colors.textTertiary, modifier = Modifier.size(18.dp))
    }
    if (open) Text(text, style = Forge.type.footnote, color = colors.textSecondary)
}

@Composable
private fun ProgressCard(p: CoreGoalActions.Progress, onLog: (String) -> Unit) {
    val colors = Forge.colors
    var logging by rememberSaveable { mutableStateOf(false) }
    var text by rememberSaveable { mutableStateOf("") }
    JourneySection(StudioText.t("Progress")) {
        p.fraction?.let { share ->
            val spoken = StudioText.t("Progress toward your goal") + ", " + NumberFormat.getPercentInstance().format(share)
            Box(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(50)).background(colors.inset)
                    .semantics { contentDescription = spoken }) {
                Box(Modifier.fillMaxWidth(share.coerceIn(0.0, 1.0).toFloat()).height(8.dp).clip(RoundedCornerShape(50))
                    .background(colors.accent))
            }
        }
        p.line?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
        Text(p.count, style = Forge.type.footnote, color = colors.textSecondary)
        WorkedOut(p.explanation)
        if (p.canLog) {
            if (!logging) TextButton(onClick = { logging = true }) { Text(StudioText.t("Log something for this goal")) }
            else {
                OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), singleLine = true,
                                  label = { Text(StudioText.t("What you did for this goal")) },
                                  placeholder = { Text(p.placeholder) }, colors = forgeFieldColors())
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    TextButton(onClick = { logging = false; text = "" }) {
                        Text(stringResource(R.string.forge_cancel), color = colors.textSecondary)
                    }
                    TextButton(enabled = text.isNotBlank(), onClick = { onLog(text.trim()); logging = false; text = "" }) {
                        Text(StudioText.t("Log it"))
                    }
                }
            }
        }
    }
}

@Composable
private fun RouteCard(j: CoreGoalActions.Journey, onChange: (JourneyChange) -> Unit) {
    val colors = Forge.colors
    var open by remember { mutableStateOf<CoreGoalActions.Waypoint?>(null) }
    JourneySection(StudioText.t("Your route")) {
        j.course?.let { Text(it, style = Forge.type.footnote, color = colors.text) }
        j.route.forEach { w ->
            val spoken = if (w.isReached) StudioText.t("Reached %@", w.text) else StudioText.t("Waypoint") + " " + w.text + ", " + w.date
            Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                    .clickable(role = Role.Button) { open = w }.semantics { contentDescription = spoken },
                verticalAlignment = Alignment.CenterVertically) {
                Icon(when { w.isReached -> Icons.Rounded.CheckCircle; w.isNext -> Icons.Rounded.TrackChanges
                            else -> Icons.Rounded.RadioButtonUnchecked },
                     contentDescription = null, modifier = Modifier.size(18.dp),
                     tint = if (w.isReached) forgePositive() else if (w.isNext) colors.accent else colors.textTertiary)
                Spacer(Modifier.width(ForgeMetrics.space3))
                Text(w.text, style = if (w.isNext) Forge.type.headline else Forge.type.body,
                     color = if (w.isReached) colors.textSecondary else colors.text, modifier = Modifier.clearAndSetSemantics { })
                if (w.isEdited) {
                    Spacer(Modifier.width(ForgeMetrics.space2))
                    Text(StudioText.t("edited"), style = Forge.type.caption, color = colors.textTertiary)
                }
                Spacer(Modifier.weight(1f))
                Text(w.date, style = Forge.type.footnote, color = colors.textSecondary, modifier = Modifier.clearAndSetSemantics { })
            }
        }
        Text(StudioText.t("Waypoints are a plan, not a score — tap one to move it."), style = Forge.type.caption,
             color = colors.textTertiary)
        TextButton(onClick = { onChange(JourneyChange.Reset) }) { Text(StudioText.t("Reset to suggestion")) }
    }
    open?.let { w -> WaypointDialog(w, onDismiss = { open = null }) { open = null; onChange(it) } }
}

/** Moves or removes one waypoint; a reached one is a record and only says so (iOS `MilestoneEditorSheet`). */
@Composable
private fun WaypointDialog(w: CoreGoalActions.Waypoint, onDismiss: () -> Unit, onChange: (JourneyChange) -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val format = remember { NumberFormat.getNumberInstance().apply { maximumFractionDigits = 1; isGroupingUsed = false } }
    var value by remember(w.id) { mutableStateOf(format.format(w.value)) }
    var day by remember(w.id) { mutableStateOf(w.day) }
    val typed = value.trim().replace(',', '.').toDoubleOrNull()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(StudioText.t("Waypoint")) },
        text = {
            val reached = w.reachedOn
            if (reached != null) {
                Text(StudioText.t("Reached on %@. Waypoints you've already passed stay as they are — they're a record, not a plan.", reached),
                     style = Forge.type.footnote, color = colors.textSecondary)
            } else Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                OutlinedTextField(value, { value = it }, Modifier.fillMaxWidth(), singleLine = true,
                                  label = { Text(StudioText.t("Value")) }, suffix = { Text(w.unit) },
                                  keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), colors = forgeFieldColors())
                ForgeLinkRow(StudioText.t("Expected"), shownDay(day)) { pickDay(context, day, fromToday = false) { day = it } }
                TextButton(onClick = { onChange(JourneyChange.Remove(w.id)) }) {
                    Text(StudioText.t("Remove this waypoint"), color = ForgeTokens.Color.systemRed.resolve())
                }
                Text(StudioText.t("Removing a waypoint doesn't change your goal or its date — only the route to it."),
                     style = Forge.type.caption, color = colors.textTertiary)
            }
        },
        confirmButton = {
            if (!w.isReached) TextButton(enabled = typed != null, onClick = { typed?.let { onChange(JourneyChange.Move(w.id, it, day)) } }) {
                Text(stringResource(R.string.forge_goals_save))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_cancel)) } },
    )
}

@Composable
private fun WeeksCard(w: CoreGoalActions.Weeks) {
    val colors = Forge.colors
    JourneySection(StudioText.t("Goal weeks"), StudioText.t("%lld in a row", w.streak)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(StudioText.t("Plan %lld/%lld", w.planDone, w.planTotal), style = Forge.type.footnote, color = colors.textSecondary)
            Text(StudioText.t("Daily actions %lld/%lld", w.actionsDone, w.actionsTotal), style = Forge.type.footnote,
                 color = colors.textSecondary, modifier = Modifier.weight(1f))
            Text(StudioText.t("Best %lld", w.best), style = Forge.type.footnote, color = colors.textSecondary)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            w.weeks.forEach { week ->
                val tint = weekTint(week.state)
                val shape = RoundedCornerShape(50)
                Column(Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = week.spoken },
                       horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.fillMaxWidth().height(8.dp)
                        .then(if (week.isCurrent) Modifier.border(1.5.dp, tint, shape) else Modifier.background(tint, shape)))
                    Text(week.label, style = Forge.type.caption, color = colors.textTertiary, maxLines = 1,
                         modifier = Modifier.clearAndSetSemantics { })
                }
            }
        }
        WorkedOut(w.explanation)
    }
}

@Composable
private fun weekTint(state: String): Color = when (state) {
    "kept" -> forgePositive()
    "missed" -> ForgeTokens.StrandPalette.statusWarning.resolve().copy(alpha = 0.6f)
    "protected" -> Forge.colors.accent.copy(alpha = 0.5f)
    "pending" -> Forge.colors.accent
    else -> Forge.colors.textTertiary.copy(alpha = 0.35f)
}

@Composable
private fun ReachedCard(j: CoreGoalActions.Journey, next: String) {
    val colors = Forge.colors
    JourneySection(StudioText.t("What you've reached")) {
        if (j.reached.isEmpty()) {
            Text(StudioText.t("Nothing yet — that's normal for a goal this new."), style = Forge.type.footnote, color = colors.textTertiary)
        }
        j.reached.forEach { item ->
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
                Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = forgePositive(), modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(ForgeMetrics.space2))
                Column {
                    Text(item.title, style = Forge.type.subhead, color = colors.text)
                    Text(item.text, style = Forge.type.caption, color = colors.textSecondary)
                }
            }
        }
        RowDivider()
        Text(next, style = Forge.type.footnote, color = colors.textSecondary)
        WorkedOut(j.reachedExplanation)
    }
}

/** The sessions planned for this goal, then what became of the past ones. A skip says its reason and nothing more. */
@Composable
private fun PlannedCard(planned: List<CoreGoalActions.Planned>) {
    val colors = Forge.colors
    JourneySection(StudioText.t("Planned vs actual")) {
        if (planned.isEmpty()) {
            Text(StudioText.t("Nothing planned yet."), style = Forge.type.footnote, color = colors.textTertiary)
        }
        planned.forEachIndexed { i, p ->
            if (i > 0 && planned[i - 1].isAhead && !p.isAhead) RowDivider()
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
                Column(Modifier.weight(1f)) {
                    Text(p.title, style = Forge.type.footnote, color = colors.text)
                    Text(planWord(p), style = Forge.type.caption, color = colors.textTertiary)
                }
                Text(shownDay(p.day), style = Forge.type.caption, color = colors.textTertiary)
            }
        }
    }
}

/** The core words what the wearer decided; the plain states have a word of their own here. */
@Composable
private fun planWord(p: CoreGoalActions.Planned): String = when (p.state) {
    "completed" -> StudioText.t("Done")
    "accepted", "modifiedByUser" -> StudioText.t("Planned")
    "paused" -> StudioText.t("Paused")
    else -> p.status
}
