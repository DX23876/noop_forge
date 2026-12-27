package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ThumbDown
import androidx.compose.material.icons.outlined.ThumbUp
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.ThumbDown
import androidx.compose.material.icons.rounded.ThumbUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreTimeline
import com.noop.core.StudioText
import com.noop.ui.parseInline
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What can be done with a coach note on Today. */
internal class CoachNoteActions(val onWhy: () -> Unit, val onRead: () -> Unit, val onChat: () -> Unit, val onReply: (String) -> Unit,
                                val onRate: (Int) -> Unit, val onRewrite: () -> Unit, val onLessOften: (Boolean) -> Unit)

/** Up to here a note shows whole: about four lines (iOS `shortNoteLength`). */
private const val SHORT_NOTE = 180

/**
 * The coach's note on Today's rail, as iOS's `coachCard`: its kind, the headline, the [figures] first and then the words
 * about them, what the wearer asked after it with the answers, and the replies it offers, answered under the note.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CoachNoteCard(note: CoreTimeline.Entry, coachOn: Boolean, asking: Boolean, opened: Boolean, askLessOften: Boolean,
                           suggestion: Boolean, figures: @Composable () -> Unit, actions: CoachNoteActions) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.MonitorHeart, contentDescription = null, tint = colors.accent, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(6.dp))
            Text(stringResource(coachOriginLabel(note.origin)), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.accent, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            // A 48 dp touch area around the same small symbol (Forge round 2026-12-17, item 7).
            Icon(Icons.Rounded.Info, stringResource(R.string.forge_cn_why), tint = colors.textTertiary,
                 modifier = Modifier.clickable(role = Role.Button, onClick = actions.onWhy).minimumInteractiveComponentSize().size(20.dp))
        }
        Text(note.title, style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.text)
        if (note.outdated) OutdatedLine(rewrite = actions.onRewrite.takeIf { note.origin == "brief" && coachOn && !asking })
        if (askLessOften && note.noteKind != null) FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                                                           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(StudioText.t("Hear notes like this less often?"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                 modifier = Modifier.align(Alignment.CenterVertically))
            ForgeCapsuleChip(StudioText.t("Yes"), prominent = true) { actions.onLessOften(true) }
            ForgeCapsuleChip(StudioText.t("No")) { actions.onLessOften(false) }
        }
        figures()
        if (note.memory) Row(Modifier.heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button) { ForgeHelpRequest.open("coachSettings") },
                             verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Psychology, contentDescription = null, tint = colors.textSecondary, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(6.dp))
            Text(StudioText.t("From your memory"), style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium), color = colors.textSecondary)
        }
        if (note.detail.isNotEmpty()) {
            val whole = opened || note.detail.length <= SHORT_NOTE
            Text(noteText(note.detail), style = Forge.type.body, color = colors.textSecondary, maxLines = if (whole) Int.MAX_VALUE else 4,
                 overflow = TextOverflow.Ellipsis)
            if (!whole) Text(stringResource(R.string.forge_cn_more), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                             color = colors.accent, modifier = Modifier.clickable(role = Role.Button, onClick = actions.onRead).padding(vertical = 12.dp))
        }
        if (note.followUps.isNotEmpty() || asking) Column(
            Modifier.fillMaxWidth().background(colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            note.followUps.forEach { (question, answer) ->
                Text(question, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                Text(noteText(answer), style = Forge.type.body, color = colors.textSecondary)
            }
            if (asking) Waiting()
            else Text(StudioText.t("More in the chat"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.accent,
                      modifier = Modifier.clickable(role = Role.Button, onClick = actions.onChat).padding(vertical = ForgeMetrics.space2))
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            if (suggestion) ForgeCapsuleChip(StudioText.t("See the suggestion"), Icons.Rounded.CalendarMonth, prominent = true) { ForgeHelpRequest.open("plan") }
            // Only what the coach offered with this note: a note that asks nothing offers nothing.
            if (coachOn) note.replies.forEach { reply ->
                Box(Modifier.heightIn(min = 36.dp).background(colors.inset, CircleShape).clickable(enabled = !asking, role = Role.Button) { actions.onReply(reply) }
                        .padding(horizontal = 14.dp, vertical = ForgeMetrics.space2), contentAlignment = Alignment.CenterStart) {
                    Text(reply, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text)
                }
            }
            ForgeCapsuleChip(StudioText.t("Reply"), Icons.Rounded.Edit, prominent = true, onClick = actions.onChat)
            Row {
                Thumb(if (note.rating > 0) Icons.Rounded.ThumbUp else Icons.Outlined.ThumbUp, StudioText.t("Helpful"), note.rating > 0) { actions.onRate(1) }
                Thumb(if (note.rating < 0) Icons.Rounded.ThumbDown else Icons.Outlined.ThumbDown, StudioText.t("Not helpful"), note.rating < 0) { actions.onRate(-1) }
            }
        }
    }
}

@Composable
private fun Thumb(icon: ImageVector, label: String, chosen: Boolean, onClick: () -> Unit) =
    Icon(icon, label, tint = if (chosen) Forge.colors.accent else Forge.colors.textTertiary,
         modifier = Modifier.clickable(role = Role.Button, onClick = onClick).minimumInteractiveComponentSize().size(20.dp))

/** The night or Charge moved after the note was written: the figures under it are current, the words may not be. The
 *  morning note can be written again on request, never by itself. */
@Composable
private fun OutdatedLine(rewrite: (() -> Unit)?) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.Sync, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(15.dp))
        Spacer(Modifier.width(6.dp))
        Text(StudioText.t("Figures updated since this note"), style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium),
             color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        rewrite?.let {
            Text(StudioText.t("Write again"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent,
                 modifier = Modifier.clickable(role = Role.Button, onClick = it).padding(vertical = 12.dp))
        }
    }
}

/** The coach's emphasis rendered, never raw asterisks; a list item's leading dash becomes a bullet (iOS `markdown`). */
@Composable
internal fun noteText(text: String): AnnotatedString {
    val color = Forge.colors.textSecondary
    return remember(text, color) { parseInline(bulleted(text), color) }
}

internal fun bulleted(text: String): String = text.split("\n").joinToString("\n") { line ->
    val trimmed = line.trimStart(' ')
    if (trimmed.startsWith("- ") || trimmed.startsWith("* ")) "• " + trimmed.drop(2) else line
}

/** "Why am I seeing this?" for one coach note, as iOS's `ForgeCoachWhySheet`: why now, what the coach read, where the
 *  figures come from, and the switch of that kind of note. */
@Composable
internal fun CoachWhySheet(note: CoreTimeline.Entry, onDismiss: () -> Unit) {
    val colors = Forge.colors
    val scope = rememberCoroutineScope()
    androidx.compose.ui.window.Dialog(onDismissRequest = onDismiss) {
        Column(Modifier.background(colors.surface, RoundedCornerShape(ForgeMetrics.sheetRadius)).padding(20.dp).verticalScroll(rememberScrollState()),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(stringResource(R.string.forge_cn_why), style = Forge.type.headline, color = colors.text)
            Text(stringResource(R.string.forge_cn_why_now), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(stringResource(coachOriginWhy(note.origin)), style = Forge.type.body, color = colors.textSecondary)
            if (note.read.isNotEmpty()) {
                Text(stringResource(R.string.forge_cn_read), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                Text(note.read.joinToString(" · "), style = Forge.type.footnote, color = colors.text)
            }
            Text(stringResource(R.string.forge_cn_where), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(stringResource(R.string.forge_cn_where_text), style = Forge.type.body, color = colors.textSecondary)
            note.noteKind?.let { kind ->
                var changed by remember(kind) { mutableStateOf<Boolean?>(null) }
                val stored by produceState<Boolean?>(null, kind) { value = withContext(Dispatchers.IO) { CoreTimeline.noteKind(kind) } }
                val name = when (kind) {
                    "morning" -> StudioText.t("Morning note")
                    "afterWorkout" -> StudioText.t("Notes after workouts")
                    else -> StudioText.t("Evening recap")
                }
                (changed ?: stored)?.let { on ->
                    ForgeToggleRow(name, null, checked = on) { next ->
                        changed = next
                        scope.launch(Dispatchers.IO) { CoreTimeline.noteKind(kind, next) }
                    }
                }
            }
            Text(StudioText.t("Coach settings, memory and usage"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.accent,
                 modifier = Modifier.clickable(role = Role.Button) { onDismiss(); ForgeHelpRequest.open("coachSettings") }.padding(vertical = 12.dp))
            Text(stringResource(R.string.forge_hv_done), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.accent,
                 modifier = Modifier.align(Alignment.End).clickable(role = Role.Button, onClick = onDismiss).padding(8.dp))
        }
    }
}

/** What kind of note it is, whatever first line the stored text carries. */
private fun coachOriginLabel(origin: String?): Int = when (origin) {
    "brief" -> R.string.forge_cn_morning; "checkIn" -> R.string.forge_cn_checkin; "weeklyReview" -> R.string.forge_cn_weekly
    "afterWorkout" -> R.string.forge_cn_workout; "evening" -> R.string.forge_cn_evening; else -> R.string.forge_cn_coach
}

/** Why the coach wrote now, by the note's origin, for the "Why now" sheet. */
private fun coachOriginWhy(origin: String?): Int = when (origin) {
    "brief" -> R.string.forge_cn_t_brief; "checkIn" -> R.string.forge_cn_t_checkin; "weeklyReview" -> R.string.forge_cn_t_weekly
    "afterWorkout" -> R.string.forge_cn_t_workout; "evening" -> R.string.forge_cn_t_evening; else -> R.string.forge_cn_t_nudge
}
