package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.ui.AppViewModel
import com.noop.core.CoreGoals
import com.noop.core.CoreIllness
import com.noop.core.CoreJournal
import com.noop.core.CoreRead
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * What an illness hint is about, on the Charge page (iOS `ForgeIllnessBlock`): Today says it as one message and opens that
 * page, which holds the signals and that it is no diagnosis. Shown while the early warning is raised, also after its message
 * was put away on Today. The words are the core's (`IllnessHintText`).
 */
@Composable
internal fun ForgeIllnessBlock(viewModel: AppViewModel) {
    val context = LocalContext.current
    val colors = Forge.colors
    val alert by viewModel.healthAlert.collectAsState()
    val hint by produceState<CoreIllness.Hint?>(null, alert) {
        value = if (alert == null) null else withContext(Dispatchers.IO) { CoreIllness.hint(context) }
    }
    val h = hint ?: return
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Warning, contentDescription = null, tint = ForgeTokens.StrandPalette.statusWarningForeground.resolve(),
                     modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(ForgeMetrics.space2))
                Text(h.title, style = Forge.type.headline, color = colors.text)
            }
            h.signals.forEach { Text(it, style = Forge.type.subhead, color = colors.text) }
            Text(h.note, style = Forge.type.subhead, color = colors.textSecondary)
            Text(h.notDiagnosis, style = Forge.type.caption, color = colors.textSecondary)
            ForgeCauseChips(viewModel)
        }
    }
}

/**
 * What may explain raised signals or a low morning, one tap each (iOS `ForgeCauseChips`): the journal entry for today
 * the warning reads, so it calms down when the cause is known. The core words the question and the chips.
 */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun ForgeCauseChips(viewModel: AppViewModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val causes by produceState<CoreJournal.Causes?>(null) {
        value = withContext(Dispatchers.IO) { CoreRead.open(context); CoreJournal.causes(context) }
    }
    val c = causes ?: return
    Column(Modifier.padding(top = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(c.question, style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium), color = Forge.colors.textSecondary)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            c.chips.forEach { cause ->
                ForgeCapsuleChip(cause.title) {
                    scope.launch {
                        val stored = withContext(Dispatchers.IO) { CoreJournal.logCause(context, cause.id) }
                        if (!stored) return@launch
                        ActivityStatusRevision.bump()
                        viewModel.reevaluateIllness()
                    }
                }
            }
        }
    }
}

/**
 * Today's one quiet goals line (decision 2 of 2026-12-17), as iOS's `goalsLine`: the goal that needs a look first and
 * how far it got, or today's daily goals, in the core's words (`GoalTodayLine`, `CoreGoals.Output.todayLine`). A tap
 * opens Goals.
 */
@Composable
internal fun ForgeTodayGoalsLine(onOpen: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val line by produceState<String?>(null, revision) {
        value = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreGoals.snapshot(context, dismissedTrainingWorkouts(context))?.todayLine
        }
    }
    val text = line ?: return
    val opens = stringResource(R.string.forge_a_opens_goals)
    // On a card like everything else that can be opened; it floated on the picture before (iOS `goalsLine`).
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = opens, onClick = onOpen)
                  .semantics(mergeDescendants = true) { contentDescription = text }, contentPadding = 0.dp) {
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
            .padding(horizontal = ForgeMetrics.themeCardPadding, vertical = ForgeMetrics.space1),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.Flag, contentDescription = null, tint = colors.textSecondary, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(ForgeMetrics.space2))
        Text(text, style = Forge.type.subhead, color = colors.text,
             modifier = Modifier.weight(1f).padding(vertical = ForgeMetrics.space2).clearAndSetSemantics {})
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(16.dp))
    }
    }
}
