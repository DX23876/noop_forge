package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.forge.studio.studioSymbol
import org.json.JSONObject

// The parts the pages of today's session, the run with walking breaks, moving a day and the pause share.
//
// Analysis migration required: no.

/** The one solid action of a page, as iOS's `StudioFirstButton`. */
@Composable
internal fun PlanSolidButton(title: String, symbol: String? = null, busy: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val ink = Forge.colors.onTrainingAccent
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).alpha(if (enabled) 1f else 0.5f).clip(CircleShape).background(Forge.colors.trainingAccent)
            .clickable(enabled = enabled && !busy, role = Role.Button, onClick = onClick).padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
        if (busy) CircularProgressIndicator(Modifier.size(20.dp), color = ink, strokeWidth = 2.dp)
        else symbol?.let { Icon(studioSymbol(it), null, tint = ink, modifier = Modifier.size(20.dp)) }
        Text(title, style = Forge.type.headline, color = ink, textAlign = TextAlign.Center)
    }
}

@Composable
internal fun PlanHeading(text: String) = Text(text, Modifier.semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)

/** One chip that is chosen or not. [name] is spoken in place of a short label. */
@Composable
internal fun PlanChip(label: String, on: Boolean, modifier: Modifier = Modifier, enabled: Boolean = true, dot: Boolean = false, name: String? = null, onClick: () -> Unit) {
    val ink = if (on) Forge.colors.onTrainingAccent else Forge.colors.text
    Column(modifier.heightIn(min = 48.dp).alpha(if (enabled) 1f else 0.4f).clip(CircleShape).background(if (on) Forge.colors.trainingAccent else Forge.colors.surface)
               .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
               .semantics { selected = on; name?.let { contentDescription = it } }.padding(horizontal = 12.dp, vertical = 8.dp),
           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Text(label, style = Forge.type.subhead.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal), color = ink, textAlign = TextAlign.Center)
        if (dot) Box(Modifier.padding(top = 2.dp).size(5.dp).background(ink, CircleShape))
    }
}

/** Chips in rows of [perRow], fewer at large text. */
@Composable
internal fun <T> PlanChipGrid(items: List<T>, perRow: Int, chip: @Composable (T, Modifier) -> Unit) {
    val scale = LocalDensity.current.fontScale
    val columns = if (scale >= 1.8f) 1.coerceAtLeast(perRow / 3) else if (scale >= 1.3f) (perRow + 1) / 2 else perRow
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        items.chunked(columns).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                row.forEach { chip(it, Modifier.weight(1f)) }
                repeat(columns - row.size) { Box(Modifier.weight(1f)) }
            }
        }
    }
}

/** One of several answers under each other, with a mark at the chosen one. */
@Composable
internal fun PlanChoiceRow(title: String, on: Boolean, divider: Boolean, note: String? = null, enabled: Boolean = true, onClick: () -> Unit) {
    if (divider) Box(Modifier.padding(start = 16.dp).fillMaxWidth().height(ForgeMetrics.hairline).background(Forge.colors.divider))
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(enabled = enabled, role = Role.RadioButton, onClick = onClick)
            .semantics(mergeDescendants = true) { selected = on }.padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.body, color = Forge.colors.text)
            note?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
        }
        Icon(studioSymbol(if (on) "checkmark.circle.fill" else "circle"), null, tint = if (on) Forge.colors.trainingAccent else Forge.colors.textTertiary)
    }
}

/**
 * "How was it?" after a run with walking breaks, with its three answers (iOS `RunWalkAnswers`). The next runs are written from the
 * answer, so nobody has to choose a level. [answers] come from the core with the one that is chosen.
 */
@Composable
internal fun RunWalkAnswers(title: String, answers: List<JSONObject>, chosen: String?, tint: Color = Forge.colors.trainingAccent,
                            ink: Color = Forge.colors.onTrainingAccent, busy: Boolean = false, onAnswer: (String) -> Unit) {
    val stacked = answers.sumOf { it.optString("text").length } * LocalDensity.current.fontScale > 34
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(title, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
        PlanChipGrid(answers, if (stacked) 1 else 3) { a, m ->
            val on = a.optString("key") == chosen
            Box(m.heightIn(min = 48.dp).clip(CircleShape).background(if (on) tint else Forge.colors.inset)
                    .clickable(enabled = !busy, role = Role.Button) { onAnswer(a.optString("key")) }.semantics { selected = on }
                    .padding(horizontal = 12.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
                Text(a.optString("text"), style = Forge.type.subhead.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                     color = if (on) ink else Forge.colors.text, textAlign = TextAlign.Center)
            }
        }
    }
}

/** A run of the programme that is done: what it was, the answers and what the one given means for the plan (iOS `RunWalkAskCard`). */
@Composable
internal fun RunWalkAskCard(ask: JSONObject, busy: Boolean, failed: Boolean, onAnswer: (String) -> Unit) {
    val answers = ask.optJSONArray("answers").objects()
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ask.str("run")?.let { Text(ask.optString("dayText") + ": " + it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
            RunWalkAnswers(ask.optString("text"), answers, answers.firstOrNull { it.optBoolean("chosen") }?.optString("key"), busy = busy, onAnswer = onAnswer)
            ask.str("outcomeText")?.let { ForgeQuietText(it) }
            if (failed) Text(StudioText.t("This could not be saved. Please try again."), style = Forge.type.caption, color = Forge.colors.text)
        }
    }
}
