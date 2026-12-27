package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreQuests
import com.noop.core.StudioText
import com.noop.ui.legibleText
import kotlinx.coroutines.launch

/**
 * One suggestion for the week on My goals (iOS `WeekSuggestionCard`): a little more than this wearer's usual week, taken or left.
 * Leaving it costs nothing and is not mentioned again; the line to take that back stands only until the page is left. Package W7.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun WeekSuggestionCard() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var card by remember { mutableStateOf<CoreQuests.Card?>(null) }
    // The suggestion just left, for "Undo".
    var left by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(rememberDataKey("workouts", "strength")) {
        val answer = CoreQuests.read(context)
        if (answer.ok) card = CoreQuests.card(answer)
    }
    val answer: (CoreQuests.Choice, String) -> Unit = { choice, kind ->
        busy = true
        scope.launch {
            val done = CoreQuests.choose(context, kind, choice)
            // No longer offered (the week has turned): the board read anew shows what is.
            val next = if (done.refusal == "notOffered") CoreQuests.read(context) else done
            failed = !next.ok
            if (next.ok) { card = CoreQuests.card(next); left = kind.takeIf { choice == CoreQuests.Choice.dismissed } }
            busy = false
        }
    }
    val shown = card
    if (shown == null) {
        left?.let { kind ->
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(StudioText.t("No suggestion this week"), Modifier.weight(1f), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
                ForgeTextAction(StudioText.t("Undo")) { if (!busy) answer(CoreQuests.Choice.open, kind) }
            }
        }
        return
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius))) {
            val offer = shown.state == "offer"
            if (offer) YearPhoto(shown.photo, Modifier.fillMaxWidth()) {
                Column(Modifier.heightIn(min = 130.dp).padding(20.dp).overPhoto(200.dp).align(Alignment.BottomStart), verticalArrangement = Arrangement.Bottom) {
                    Text(shown.title, Modifier.semantics { heading() }, style = Forge.type.title2, color = Forge.colors.onDark)
                }
            }
            Column(Modifier.fillMaxWidth().padding(ForgeMetrics.cardPadding), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (!offer) Text(shown.title, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
                shown.quests.forEach { quest -> QuestLines(quest, shown.state == "taken") { if (!busy) answer(CoreQuests.Choice.dismissed, quest.id) } }
                if (shown.state == "learning" && shown.text != null) ForgeStateLine(ForgeShown.TooLittle(shown.text, shown.have, shown.need))
                else shown.text?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
                shown.quests.firstOrNull()?.takeIf { offer }?.let { quest ->
                    ForgeCardButtons(StudioText.t("Take it"), StudioText.t("Not this week"), busy = busy,
                                     onSecond = { answer(CoreQuests.Choice.dismissed, quest.id) }) { answer(CoreQuests.Choice.accepted, quest.id) }
                }
                if (failed) Text(StudioText.t("That could not be saved. Nothing was changed."), style = Forge.type.footnote, color = Forge.colors.text)
            }
        }
    }
}

@Composable
private fun QuestLines(quest: CoreQuests.Quest, taken: Boolean, onLeave: () -> Unit) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(quest.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            ForgeFigureText(quest.value, forgeFigureStyle(26f), Forge.colors.text)
            Text(quest.usual, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            quest.soFar?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
        }
        if (!taken) return@Column
        ForgeShareBar(quest.share, Forge.colors.trainingAccent, 4.dp)
        if (quest.done) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            val ink = Forge.colors.trainingAccent.legibleText()
            Icon(Icons.Rounded.Check, contentDescription = null, tint = ink, modifier = Modifier.size(18.dp))
            Text(StudioText.t("Done"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = ink)
        } else ForgeTextAction(StudioText.t("Not this week"), onClick = onLeave)
    }
}
