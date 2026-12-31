package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import com.noop.ui.legibleText
import kotlinx.coroutines.delay

/** An exercise just taken out of the session, with the core's answer that brings it back (iOS `WorkoutRemoval`). */
internal data class WorkoutRemoval(val title: String, val skipped: Boolean, val undo: String)

/** Every set is ticked and nothing runs: the logger offers the way out (iOS `isReadyToFinish`). */
internal fun readyToFinish(draft: CoreTraining.Draft, circuitRuns: Boolean): Boolean =
    draft.exercises.isNotEmpty() && draft.timedSetId == null && !circuitRuns &&
        draft.exercises.any { e -> e.sets.any { it.done } } && draft.exercises.all { e -> e.sets.all { it.done } }

/** The way back after an exercise was removed or cut short; it leaves by itself. */
@Composable
internal fun WorkoutUndoBar(removal: WorkoutRemoval, onUndo: () -> Unit, onGone: () -> Unit, modifier: Modifier = Modifier) {
    LaunchedEffect(removal) { delay(8_000); onGone() }
    BottomBar(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(removal.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text,
                     maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(if (removal.skipped) StudioText.t("Skipped") else StudioText.t("Removed"), style = Forge.type.caption,
                     color = Forge.colors.textSecondary)
            }
            TextButton(onClick = onUndo) {
                Text(StudioText.t("Undo"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = strengthAccent().legibleText())
            }
        }
    }
}

/** "That was the last set." with Finish under the thumb, instead of a button at the end of a long list. */
@Composable
internal fun WorkoutFinishBar(onFinish: () -> Unit, modifier: Modifier = Modifier) = BottomBar(modifier) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(StudioText.t("That was the last set."), style = Forge.type.subhead, color = Forge.colors.textSecondary)
        StrengthButton(StudioText.t("Finish workout"), Modifier.fillMaxWidth(), onClick = onFinish)
    }
}

@Composable
private fun BottomBar(modifier: Modifier, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(ForgeMetrics.sheetRadius)
    Column(modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space2)
               .background(Forge.colors.surfaceTop, shape).border(1.dp, Forge.colors.border, shape).padding(ForgeMetrics.space3)) { content() }
}
